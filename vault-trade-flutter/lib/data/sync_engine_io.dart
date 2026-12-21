// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../logic/sync_crypto.dart';
import '../logic/sync_protocol.dart';
import '../logic/sync_uri.dart';
import '../models/models.dart';
import 'sync_engine.dart';
import 'sync_mqtt.dart';
import 'sync_types.dart';

SyncEngine createSyncEngine({
  required DeviceInfo device,
  required SyncContext context,
  String? relayUrl,
}) =>
    IoSyncEngine(device: device, context: context, relayUrl: relayUrl);

const int _discoveryPort = 47823;
const int _beaconIntervalMs = 1000;
const int _peerTtlMs = 7000;
const int _requestTimeoutMs = 15000;
/// How long a QR guest listens for the host's UDP probe reply on the LAN.
const int _qrProbeTimeoutMs = 2500;
/// How long one relay may take to answer the token-encrypted join.
const int _brokerJoinTimeoutMs = 6000;
/// How often the guest re-sends the join while a relay has not answered yet.
const int _brokerResendMs = 1800;
/// Total time the guest keeps trying relays before it gives up.
const int _brokerTotalMs = 24000;

class _PeerCreds {
  _PeerCreds({
    required this.device,
    required this.address,
    required this.port,
    required this.sessionId,
    required this.token,
    required this.pub,
  });
  final DeviceInfo device;
  final String address;
  final int port;
  final String sessionId;
  final String token;
  final String pub;
}

class IoSyncEngine extends SyncEngine {
  IoSyncEngine({required this.device, required this.context, this.relayUrl});

  final DeviceInfo device;
  final SyncContext context;
  final String? relayUrl;

  SyncState _state = const SyncState();
  @override
  SyncState get state => _state;

  HttpServer? _server;
  int _serverPort = 0;
  RawDatagramSocket? _udp;
  /// UDP responder that tells QR guests this host's LAN address and port.
  RawDatagramSocket? _qrUdp;
  Timer? _beaconTimer;
  Timer? _pruneTimer;
  Timer? _tickTimer;

  String? _mode;
  String? _role;
  String? _sid;
  String? _sessionSid;
  String? _token;
  String? _pairingToken;
  String? _transcript;
  SyncKeyPair? _keyPair;
  EnvelopeCipher? _tokenCipher;
  EnvelopeCipher? _sessionCipher;
  SyncResponder? _responder;
  SyncApplied? _responderApplied;
  SyncChannel? _guestChannel;
  final List<MqttHostLink> _mqttLinks = [];
  String? _selectedId;
  final Set<String> _incomingWants = {};
  final Map<String, SyncPeerInfo> _peers = {};
  _PeerCreds? _peerCreds;
  bool _peerSelectedUs = false;
  bool _pairing = false;
  int? _expiresAtMs;
  bool _guestJoined = false;
  String? _guestStatus;
  Map<String, dynamic>? _guestConfirm;
  bool _disposed = false;
  bool _relayActive = false;
  String? _relayAuth;
  int _requestCount = 0;
  int _selectCount = 0;
  Completer<Map<String, String>>? _conflictCompleter;

  // ------------------------------------------------------------- lifecycle

  void _emit(SyncState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  void _abortConflictPrompt() {
    final pending = _conflictCompleter;
    _conflictCompleter = null;
    if (pending != null && !pending.isCompleted) pending.complete(const {'abort': '1'});
  }

  Future<void> _teardown({bool keepState = true}) async {
    _abortConflictPrompt();
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _tickTimer?.cancel();
    _tickTimer = null;
    final udp = _udp;
    _udp = null;
    try {
      udp?.close();
    } catch (_) {}
    final qrUdp = _qrUdp;
    _qrUdp = null;
    try {
      qrUdp?.close();
    } catch (_) {}
    final server = _server;
    _server = null;
    _serverPort = 0;
    try {
      await server?.close(force: true);
    } catch (_) {}
    _serverPort = 0;
    _mode = null;
    _role = null;
    _sid = null;
    _sessionSid = null;
    _token = null;
    _pairingToken = null;
    _transcript = null;
    _keyPair = null;
    _tokenCipher = null;
    _sessionCipher = null;
    _responder = null;
    _responderApplied = null;
    for (final link in _mqttLinks) {
      try {
        link.close();
      } catch (_) {}
    }
    _mqttLinks.clear();
    final guestChannel = _guestChannel;
    if (guestChannel is MqttGuestChannel) {
      try {
        guestChannel.close();
      } catch (_) {}
    }
    _guestChannel = null;
    _selectedId = null;
    _incomingWants.clear();
    _peers.clear();
    _peerCreds = null;
    _peerSelectedUs = false;
    _pairing = false;
    _expiresAtMs = null;
    _guestJoined = false;
    _guestStatus = null;
    _guestConfirm = null;
    _relayActive = false;
    _relayAuth = null;
    _requestCount = 0;
    _selectCount = 0;
    if (keepState) {
      _emit(_state.copyWith(
        qrPayload: null,
        expiresAtMs: null,
        isTransferring: false,
        held: false,
        peers: const [],
        selectedPeerId: null,
        conflicts: const [],
      ));
    }
  }

  void _fail(String message) {
    _emit(_state.copyWith(
      phase: 'error',
      error: message,
      message: null,
      safetyCode: null,
      progress: null,
      isTransferring: false,
      held: false,
      conflicts: const [],
    ));
    unawaited(_teardown());
  }

  @override
  Future<void> reset() async {
    await _teardown();
    _emit(const SyncState());
  }

  @override
  Future<void> disposeEngine() async {
    _disposed = true;
    await _teardown(keepState: false);
    super.dispose();
  }

  // --------------------------------------------------------------- LAN mode

  @override
  Future<void> startLan({required bool syncSettings}) async {
    if (_disposed) return;
    await _teardown();
    _emit(SyncState(mode: 'lan', role: 'peer', phase: 'discovering', syncSettings: syncSettings, message: 'Looking for Vault Trade devices on this network…', nowMs: _now(), expiresAtMs: 0));
    _mode = 'lan';
    _role = 'peer';
    _sid = randomId();
    _sessionSid = _sid;
    _token = randomToken(32);
    _keyPair = await generateKeyPair();
    try {
      await _startServer();
      _emit(_state.copyWith(expiresAtMs: null, nowMs: _now()));
      await _startDiscovery();
    } catch (error) {
      _fail('Could not start sync: ${_messageOf(error)}');
    }
  }

  Future<void> _startServer() async {
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _server = server;
    _serverPort = server.port;
    server.listen((req) {
      unawaited(_handleHttp(req));
    });
  }

  Future<void> _handleHttp(HttpRequest req) async {
    Future<void> reply(int status, Map<String, dynamic> body) async {
      try {
        req.response.statusCode = status;
        req.response.headers.contentType = ContentType.json;
        req.response.headers.set('Cache-Control', 'no-store');
        req.response.headers.set('X-Content-Type-Options', 'nosniff');
        req.response.write(jsonEncode(body));
        await req.response.close();
      } catch (_) {}
    }

    try {
      if (req.method != 'POST') {
        await reply(405, {'ok': false, 'error': 'Method not allowed.'});
        return;
      }
      if (req.headers.value('origin') != null) {
        await reply(403, {'ok': false, 'error': 'Cross-origin requests are not allowed.'});
        return;
      }
      final contentType = (req.headers.contentType?.mimeType ?? '').toLowerCase();
      if (contentType != 'application/json') {
        await reply(415, {'ok': false, 'error': 'Send application/json.'});
        return;
      }
      final text = await utf8.decoder.bind(req).join();
      if (text.length > kSyncEnvelopeBytes * 2) {
        await reply(400, {'ok': false, 'error': 'This sync message is too large.'});
        return;
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map) throw SyncRpcError('Invalid request.');
      final body = Map<String, dynamic>.from(decoded);
      final path = req.uri.path;
      if (path == '/v1/select') {
        final result = await _handleSelect(body, req.connectionInfo?.remoteAddress);
        await reply(200, result);
        return;
      }
      if (path == '/v1/msg') {
        if (body['sid'] != _sessionSid || _sessionSid == null) throw SyncRpcError('Invalid sync session.');
        _requestCount++;
        if (_requestCount > 20000) throw SyncRpcError('Too many sync requests.');
        final handled = await _handleEnvelope(body['envelope']);
        await reply(200, {'ok': true, 'envelope': handled.toJson()});
        return;
      }
      await reply(404, {'ok': false, 'error': 'Not found.'});
    } catch (error) {
      await reply(400, {'ok': false, 'error': _messageOf(error)});
    }
  }

  Future<SyncEnvelope> _handleEnvelope(Object? raw) async {
    final env = SyncEnvelope.fromJson(raw);
    if (env == null || env.sid != _sessionSid) throw SyncRpcError('Invalid sync message.');
    if (env.kind == 't') {
      final cipher = _tokenCipher;
      if (cipher == null) throw SyncRpcError('No sync invite is active.');
      Map<String, dynamic> payload;
      try {
        payload = await cipher.open(raw, 't');
      } catch (_) {
        throw SyncRpcError('The invite token is not valid.');
      }
      Map<String, dynamic> result;
      try {
        result = await _handleTokenMessage(payload);
      } catch (error) {
        result = {'ok': false, 'error': _messageOf(error)};
      }
      return cipher.seal('t', result);
    }
    final cipher = _sessionCipher;
    final responder = _responder;
    if (cipher == null || responder == null) throw SyncRpcError('No sync session is active.');
    final payload = await cipher.open(raw, 's');
    Map<String, dynamic> result;
    try {
      final handled = await responder.handle(payload);
      result = {'ok': true, ...handled};
    } catch (error) {
      result = {'ok': false, 'error': _messageOf(error)};
    }
    return cipher.seal('s', result);
  }

  Future<Map<String, dynamic>> _handleTokenMessage(Map<String, dynamic> payload) async {
    final type = payload['type'];
    if (type == 'join') return _handleJoin(payload);
    if (type == 'join-status') return _handleJoinStatus();
    if (type == 'cancel') {
      _emit(_state.copyWith(phase: 'cancelled', message: 'The other device stopped the sync.', isTransferring: false));
      Timer(const Duration(milliseconds: 300), () => unawaited(_teardown()));
      return {'ok': true};
    }
    throw SyncRpcError('Unknown sync request.');
  }

  Future<void> _startDiscovery() async {
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, _discoveryPort, reuseAddress: true);
    } catch (_) {
      try {
        socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
      } catch (_) {
        socket = null;
      }
    }
    if (_mode != 'lan') {
      socket?.close();
      return;
    }
    if (socket == null) {
      _emit(_state.copyWith(message: 'Network discovery could not start on this device.'));
      return;
    }
    _udp = socket;
    try {
      socket.broadcastEnabled = true;
    } catch (_) {}
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? d;
      while ((d = socket!.receive()) != null) {
        _onBeacon(d!.data, d.address);
      }
    });
    _sendBeacon();
    _beaconTimer = Timer.periodic(const Duration(milliseconds: _beaconIntervalMs), (_) => _sendBeacon());
    _pruneTimer = Timer.periodic(const Duration(seconds: 2), (_) => _prunePeers());
  }

  Future<void> _sendBeacon() async {
    final socket = _udp;
    if (socket == null || _sid == null || _serverPort == 0 || _mode != 'lan') return;
    final beacon = utf8.encode(jsonEncode({
      'vt': 'vaulttrade-sync',
      'v': 1,
      'deviceId': device.id,
      'deviceName': device.name,
      'platform': device.platform,
      'sessionId': _sid,
      'port': _serverPort,
      'ts': _now(),
    }));
    final targets = <String>{'127.0.0.1', '255.255.255.255'};
    try {
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final parts = addr.address.split('.');
          if (parts.length == 4) targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
        }
      }
    } catch (_) {}
    for (final target in targets) {
      try {
        socket.send(beacon, InternetAddress(target), _discoveryPort);
      } catch (_) {}
    }
  }

  void _onBeacon(Uint8List data, InternetAddress remote) {
    if (_mode != 'lan') return;
    if (!['discovering', 'waiting-peer', 'peer-wants'].contains(_state.phase)) return;
    if (data.length > 1024) return;
    try {
      final parsed = jsonDecode(utf8.decode(data));
      if (parsed is! Map) return;
      if (parsed['vt'] != 'vaulttrade-sync' || parsed['v'] != 1) return;
      final peerDevice = sanitizeDevice({
        'id': parsed['deviceId'],
        'name': parsed['deviceName'],
        'platform': parsed['platform'],
      });
      if (peerDevice == null || peerDevice.id == device.id) return;
      final sessionId = parsed['sessionId'];
      final port = parsed['port'];
      final ts = parsed['ts'];
      if (!isBase64Url(sessionId, 16, 64) || port is! int || port < 1 || port > 65535) return;
      if (ts is! int || (_now() - ts).abs() > 30000) return;
      if (!_peers.containsKey(peerDevice.id) && _peers.length >= 32) return;
      final existing = _peers[peerDevice.id];
      final sameMachine = existing != null && existing.address == remote.address;
      _peers[peerDevice.id] = SyncPeerInfo(
        deviceId: peerDevice.id,
        deviceName: peerDevice.name,
        platform: peerDevice.platform,
        address: sameMachine ? existing.address : remote.address,
        port: port,
        sessionId: sessionId as String,
        lastSeenMs: _now(),
        selected: _selectedId == peerDevice.id,
        wantsSync: _incomingWants.contains(peerDevice.id),
      );
      _emit(_state.copyWith(peers: _sortedPeers()));
    } catch (_) {}
  }

  List<SyncPeerInfo> _sortedPeers() => _peers.values.toList()..sort((a, b) => a.deviceName.compareTo(b.deviceName));

  void _prunePeers() {
    if (_mode != 'lan' || _pairing) return;
    final now = _now();
    var changed = false;
    var clearedSelection = false;
    for (final id in _peers.keys.toList()) {
      if (now - _peers[id]!.lastSeenMs > _peerTtlMs) {
        _peers.remove(id);
        _incomingWants.remove(id);
        changed = true;
        if (_selectedId == id) {
          _selectedId = null;
          _peerCreds = null;
          _peerSelectedUs = false;
          clearedSelection = true;
        }
      }
    }
    if (!changed) return;
    final stalePeer = clearedSelection && _state.phase == 'waiting-peer';
    if (_peers.isEmpty && (_state.phase == 'waiting-peer' || _state.phase == 'peer-wants')) {
      _emit(_state.copyWith(
        phase: 'discovering',
        peerName: null,
        selectedPeerId: null,
        peers: const [],
        message: 'Looking for Vault Trade devices on this network…',
      ));
    } else {
      _emit(_state.copyWith(
        peers: _sortedPeers(),
        selectedPeerId: clearedSelection ? null : _state.selectedPeerId,
        phase: stalePeer ? 'discovering' : _state.phase,
        peerName: stalePeer ? null : _state.peerName,
        message: stalePeer ? 'Looking for Vault Trade devices on this network…' : _state.message,
      ));
    }
  }

  Future<Map<String, dynamic>> _handleSelect(Map<String, dynamic> record, InternetAddress? remote) async {
    if (_mode != 'lan' || _sid == null || _keyPair == null) throw SyncRpcError('This device is not in sync mode.');
    if (['transferring', 'done', 'error'].contains(_state.phase)) throw SyncRpcError('This device is busy syncing.');
    _selectCount++;
    if (_selectCount > 50) throw SyncRpcError('Too many pairing attempts.');
    if (record['targetSid'] != _sid) throw SyncRpcError('This pairing request is for another session.');
    if (!isBase64Url(record['sid'], 16, 64) || !isBase64Url(record['token'], 32, 128)) {
      throw SyncRpcError('Invalid pairing request.');
    }
    if (!isPublicKey(record['pub'])) throw SyncRpcError('Invalid pairing key.');
    final peerDevice = sanitizeDevice(record['device']);
    if (peerDevice == null || peerDevice.id == device.id) throw SyncRpcError('Invalid pairing device.');
    final port = record['port'];
    if (port is! int || port < 1 || port > 65535) throw SyncRpcError('Invalid pairing address.');
    if (remote == null || remote.isLoopback && remote.type != InternetAddressType.IPv4) {
      throw SyncRpcError('Invalid pairing address.');
    }
    final address = remote.address;
    final creds = _PeerCreds(
      device: peerDevice,
      address: address,
      port: port,
      sessionId: record['sid'] as String,
      token: record['token'] as String,
      pub: record['pub'] as String,
    );
    _peers[peerDevice.id] = SyncPeerInfo(
      deviceId: peerDevice.id,
      deviceName: peerDevice.name,
      platform: peerDevice.platform,
      address: address,
      port: port,
      sessionId: creds.sessionId,
      lastSeenMs: _now(),
      selected: _selectedId == peerDevice.id,
      wantsSync: true,
    );
    final weSelected = _selectedId == peerDevice.id;
    if (weSelected) {
      _peerSelectedUs = true;
      _peerCreds = creds;
      Timer(const Duration(milliseconds: 100), () => unawaited(_beginMutual()));
    } else {
      _incomingWants.add(peerDevice.id);
      if (['discovering', 'peer-wants'].contains(_state.phase)) {
        _emit(_state.copyWith(
          phase: 'peer-wants',
          peerName: peerDevice.name,
          peers: _sortedPeers(),
          message: '${peerDevice.name} selected you. Select it to start the sync.',
        ));
      } else {
        _emit(_state.copyWith(peers: _sortedPeers()));
      }
    }
    return {
      'ok': true,
      'sid': _sid,
      'device': device.toJson(),
      'token': _token,
      'pub': _keyPair!.publicKey,
      'selected': weSelected,
    };
  }

  @override
  Future<void> selectPeer(String deviceId) async {
    if (_mode != 'lan' || _pairing) return;
    final peer = _peers[deviceId];
    if (peer == null || _keyPair == null || _sid == null) {
      _fail('That device is no longer available.');
      return;
    }
    try {
      _selectedId = deviceId;
      _emit(_state.copyWith(
        phase: 'waiting-peer',
        peerName: peer.deviceName,
        selectedPeerId: deviceId,
        peers: _sortedPeers(),
        message: 'Selected ${peer.deviceName}. Waiting for it to select you too…',
      ));
      final reply = await _postJson('http://${_formatHost(peer.address)}:${peer.port}/v1/select', {
        'sid': _sid,
        'targetSid': peer.sessionId,
        'device': device.toJson(),
        'token': _token,
        'pub': _keyPair!.publicKey,
        'port': _serverPort,
      });
      if (!isBase64Url(reply['sid'], 16, 64) || !isBase64Url(reply['token'], 32, 128)) {
        throw SyncRpcError('The other device sent an invalid pairing reply.');
      }
      if (!isPublicKey(reply['pub'])) throw SyncRpcError('The other device sent an invalid pairing key.');
      final replyDevice = sanitizeDevice(reply['device']);
      if (replyDevice == null) throw SyncRpcError('The other device sent invalid device details.');
      _peerCreds = _PeerCreds(
        device: replyDevice,
        address: peer.address,
        port: peer.port,
        sessionId: reply['sid'] as String,
        token: reply['token'] as String,
        pub: reply['pub'] as String,
      );
      if (reply['selected'] == true) {
        _peerSelectedUs = true;
        Timer(const Duration(milliseconds: 80), () => unawaited(_beginMutual()));
      }
    } catch (error) {
      _fail(_messageOf(error));
    }
  }

  Future<void> _beginMutual() async {
    final creds = _peerCreds;
    if (_pairing || creds == null || _selectedId != creds.device.id || !_peerSelectedUs || _keyPair == null || _sid == null) return;
    _pairing = true;
    try {
      final initiator = device.id.compareTo(creds.device.id) < 0;
      final sessionSid = initiator ? _sid! : creds.sessionId;
      final combinedToken = ([_token!, creds.token]..sort()).join('|');
      final transcript = buildTranscript(
        sid: sessionSid,
        deviceA: device,
        deviceB: creds.device,
        pubA: _keyPair!.publicKey,
        pubB: creds.pub,
        exp: 0,
      );
      final shared = await deriveSharedBits(_keyPair!, creds.pub);
      final key = await deriveSessionKey(shared, sessionSid, transcript);
      final cipher = EnvelopeCipher(sessionSid, key);
      final code = await safetyCode(transcript);
      _sessionSid = sessionSid;
      _sessionCipher = cipher;
      _pairingToken = combinedToken;
      _transcript = transcript;
      final peerName = creds.device.name;
      if (!initiator) {
        _responder = _createResponder(combinedToken, transcript);
      }
      _emit(_state.copyWith(
        phase: 'transferring',
        peerName: peerName,
        safetyCode: code,
        isTransferring: true,
        held: false,
        error: null,
        progress: const SyncProgress(label: 'Handshake', done: 0, total: 0, bytesDone: 0, bytesTotal: 0),
        message: 'Paired with $peerName. Starting the transfer…',
      ));
      if (initiator) {
        final baseUrl = 'http://${_formatHost(creds.address)}:${creds.port}';
        final syncSettings = _state.syncSettings;
        Timer(const Duration(milliseconds: 350), () {
          if (!_pairing || _sessionCipher == null) return;
          final channel = _HttpSyncChannel(
            engine: this,
            baseUrl: baseUrl,
            sid: sessionSid,
            tokenCipher: null,
            sessionCipher: () => _sessionCipher,
            retryManifest: true,
          );
          unawaited(_runInitiatorFlow(channel, peerName, syncSettings, 'push'));
        });
      }
    } catch (error) {
      _fail('Pairing failed: ${_messageOf(error)}');
    }
  }

  // --------------------------------------------------------------- QR host

  @override
  Future<void> startQrHost({required bool syncSettings}) async {
    if (_disposed) return;
    await _teardown();
    _mode = 'qr';
    _role = 'host';
    _emit(SyncState(mode: 'qr', role: 'host', phase: 'waiting', syncSettings: syncSettings));
    _sid = randomId();
    _sessionSid = _sid;
    _token = randomToken(32);
    _keyPair = await generateKeyPair();
    _expiresAtMs = _now() + kInviteTtlMs;
    try {
      final tokenKey = await deriveTokenKey(_token!, _sid!, 'join');
      _tokenCipher = EnvelopeCipher(_sid!, tokenKey);
      await _startServer();
      final fp = await keyFingerprint(_keyPair!.publicKey);
      String? relayForQr;
      if (relayUrl != null && relayUrl!.trim().isNotEmpty) {
        final base = relayUrl!.trim().replaceFirst(RegExp(r'/+$'), '');
        final auth = sha256HexText(_token!);
        try {
          await _postJson('$base/relay/register', {'sid': _sid, 'auth': auth, 'exp': _expiresAtMs}, timeoutMs: 6000);
          relayForQr = base;
          _relayAuth = auth;
          _relayActive = true;
          unawaited(_relayHostLoop(base, _sid!, auth));
        } catch (_) {
          relayForQr = null;
        }
      }
      final hostSid = _sid!;
      // The QR carries this phone's LAN addresses so a desktop on the same
      // Wi-Fi joins directly, and the built-in relays cover other networks.
      // Broker links connect in the background, so a slow or blocked broker
      // never delays the QR.
      final lanHosts = await _localLanHosts(_serverPort);
      final qrPayload = buildPairUri(PairInvite(
        sid: _sid!,
        token: _token!,
        exp: _expiresAtMs!,
        hosts: lanHosts,
        fp: fp,
        relay: relayForQr,
      ));
      _emit(_state.copyWith(
        phase: 'waiting',
        qrPayload: qrPayload,
        expiresAtMs: _expiresAtMs,
        nowMs: _now(),
        syncSettings: syncSettings,
        message: 'Waiting for a device to scan the QR…',
      ));
      _startTick();
      _startQrResponder(hostSid);
      unawaited(_startQrBrokers(hostSid));
    } catch (error) {
      _fail('Could not start the QR invite: ${_messageOf(error)}');
    }
  }

  /// Answers QR LAN probes on UDP 47823 so a guest learns this host's address.
  void _startQrResponder(String hostSid) {
    unawaited(() async {
      RawDatagramSocket? socket;
      try {
        socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, _discoveryPort, reuseAddress: true);
      } catch (_) {
        return;
      }
      if (_mode != 'qr' || _role != 'host' || _sid != hostSid) {
        socket.close();
        return;
      }
      _qrUdp = socket;
      try {
        socket.broadcastEnabled = true;
      } catch (_) {}
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        Datagram? datagram;
        while ((datagram = socket!.receive()) != null) {
          _handleQrProbe(socket, datagram!);
        }
      });
    }());
  }

  void _handleQrProbe(RawDatagramSocket socket, Datagram datagram) {
    if (datagram.data.length > 512 || _mode != 'qr' || _role != 'host' || _sid == null || _serverPort == 0) return;
    try {
      final parsed = jsonDecode(utf8.decode(datagram.data));
      if (parsed is! Map || parsed['vt'] != 'vaulttrade-sync' || parsed['v'] != 1 || parsed['kind'] != 'qr-probe' || parsed['sid'] != _sid) {
        return;
      }
      final reply = utf8.encode(jsonEncode({
        'vt': 'vaulttrade-sync',
        'v': 1,
        'kind': 'qr-host',
        'sid': _sid,
        'port': _serverPort,
        'ts': _now(),
      }));
      socket.send(reply, datagram.address, datagram.port);
    } catch (_) {}
  }

  Future<void> _startQrBrokers(String hostSid) async {
    await Future.wait(kMqttBrokers.map((broker) async {
      final link = await MqttHostLink.start(broker, hostSid, (envelope) async {
        if (_mode != 'qr' || _sid != hostSid) return null;
        try {
          return await _handleEnvelope(envelope);
        } catch (_) {
          return null;
        }
      });
      if (_mode != 'qr' || _sid != hostSid) {
        link.close();
        return;
      }
      _mqttLinks.add(link);
    }));
  }

  /// Sends QR probes on the local network until the host with this sid answers.
  Future<String?> _probeQrHost(String sid, {int timeoutMs = _qrProbeTimeoutMs}) async {
    final completer = Completer<String?>();
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? subscription;
    Timer? timer;
    Timer? resend;
    void finish(String? host) {
      if (completer.isCompleted) return;
      timer?.cancel();
      resend?.cancel();
      try {
        subscription?.cancel();
      } catch (_) {}
      try {
        socket?.close();
      } catch (_) {}
      socket = null;
      completer.complete(host);
    }

    try {
      final active = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket = active;
      try {
        active.broadcastEnabled = true;
      } catch (_) {}
      final probe = utf8.encode(jsonEncode({'vt': 'vaulttrade-sync', 'v': 1, 'kind': 'qr-probe', 'sid': sid}));
      Future<void> sendProbe() async {
        if (completer.isCompleted) return;
        final targets = <String>{'127.0.0.1', '255.255.255.255'};
        try {
          final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
          for (final iface in interfaces) {
            for (final addr in iface.addresses) {
              final parts = addr.address.split('.');
              if (parts.length == 4) targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
            }
          }
        } catch (_) {}
        for (final target in targets) {
          if (completer.isCompleted) return;
          try {
            active.send(probe, InternetAddress(target), _discoveryPort);
          } catch (_) {}
        }
      }

      subscription = active.listen((event) {
        if (event != RawSocketEvent.read) return;
        Datagram? datagram;
        while ((datagram = active.receive()) != null) {
          final d = datagram!;
          if (d.data.length > 512) continue;
          try {
            final parsed = jsonDecode(utf8.decode(d.data));
            if (parsed is! Map || parsed['vt'] != 'vaulttrade-sync' || parsed['v'] != 1 || parsed['kind'] != 'qr-host' || parsed['sid'] != sid) {
              continue;
            }
            final port = parsed['port'];
            if (port is! int || port < 1 || port > 65535) continue;
            final host = d.address.type == InternetAddressType.IPv6 ? '[${d.address.address}]:$port' : '${d.address.address}:$port';
            finish(host);
            return;
          } catch (_) {}
        }
      });
      timer = Timer(Duration(milliseconds: timeoutMs), () => finish(null));
      unawaited(sendProbe());
      resend = Timer.periodic(const Duration(milliseconds: 250), (_) => unawaited(sendProbe()));
    } catch (_) {
      finish(null);
    }
    return completer.future;
  }

  void _startTick() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_mode != 'qr') return;
      final now = _now();
      if (_expiresAtMs == null) return;
      if (_state.isTransferring) {
        final held = now >= _expiresAtMs!;
        if (held != _state.held) _emit(_state.copyWith(nowMs: now, held: held));
        return;
      }
      if (now >= _expiresAtMs! && ['waiting', 'confirming', 'connecting', 'awaiting-host'].contains(_state.phase)) {
        final guest = _role == 'guest';
        _emit(_state.copyWith(
          phase: 'expired',
          nowMs: now,
          qrPayload: null,
          expiresAtMs: null,
          message: guest
              ? 'This invite has expired. Ask the other device for a new QR.'
              : 'The invite expired. Start a new one to try again.',
        ));
        unawaited(_teardown());
        return;
      }
      _emit(_state.copyWith(nowMs: now));
    });
  }

  Future<Map<String, dynamic>> _handleJoin(Map<String, dynamic> payload) async {
    if (_mode != 'qr' || _role != 'host' || _expiresAtMs == null) throw SyncRpcError('No invite is waiting.');
    if (_now() >= _expiresAtMs!) throw SyncRpcError('This invite has expired.');
    if (payload['exp'] != _expiresAtMs) throw SyncRpcError('This invite does not belong to this session.');
    final peerDevice = sanitizeDevice(payload['device']);
    if (peerDevice == null || peerDevice.id == device.id) throw SyncRpcError('Invalid device details.');
    final pub = payload['pub'];
    if (!isPublicKey(pub)) throw SyncRpcError('Invalid pairing key.');
    // A repeated join from the same guest (for example, the first join reached
    // us but its reply was lost on a public relay) is answered as pending again.
    final existing = _guestJoined ? _peerCreds : null;
    if (existing != null && existing.device.id == peerDevice.id && existing.pub == pub) {
      return _handleJoinStatus();
    }
    if (_state.phase != 'waiting') {
      throw SyncRpcError(_guestJoined ? 'This invite was already used.' : 'This invite is no longer waiting.');
    }
    _guestJoined = true;
    _guestStatus = 'pending';
    _peerCreds = _PeerCreds(
      device: peerDevice,
      address: '',
      port: 0,
      sessionId: _sid!,
      token: '',
      pub: pub as String,
    );
    _emit(_state.copyWith(
      phase: 'confirming',
      peerName: peerDevice.name,
      message: '${peerDevice.name} wants to sync with this vault.',
    ));
    return {'ok': true, 'status': 'pending'};
  }

  Future<Map<String, dynamic>> _handleJoinStatus() async {
    if (!_guestJoined) throw SyncRpcError('No device joined this invite.');
    if (_guestStatus == 'confirmed' && _guestConfirm != null) {
      return {'ok': true, 'status': 'confirmed', 'confirm': _guestConfirm};
    }
    if (_guestStatus == 'rejected') return {'ok': true, 'status': 'rejected'};
    if (_guestStatus == 'cancelled') return {'ok': true, 'status': 'cancelled'};
    if (_expiresAtMs != null && _now() >= _expiresAtMs! && !_state.isTransferring) {
      return {'ok': true, 'status': 'expired'};
    }
    return {'ok': true, 'status': 'pending'};
  }

  @override
  Future<void> confirmGuest(bool accept) async {
    final guest = _peerCreds;
    if (_state.phase != 'confirming' || !_guestJoined || guest == null || _keyPair == null || _expiresAtMs == null) return;
    if (!accept) {
      _guestStatus = 'rejected';
      _emit(_state.copyWith(phase: 'cancelled', message: 'You rejected the sync request.', qrPayload: null, expiresAtMs: null));
      Timer(const Duration(milliseconds: 1400), () => unawaited(_teardown()));
      return;
    }
    if (_now() >= _expiresAtMs!) {
      _emit(_state.copyWith(phase: 'expired', message: 'The invite expired. Start a new one to try again.', qrPayload: null, expiresAtMs: null));
      await _teardown();
      return;
    }
    try {
      final transcript = buildTranscript(
        sid: _sid!,
        deviceA: device,
        deviceB: guest.device,
        pubA: _keyPair!.publicKey,
        pubB: guest.pub,
        exp: _expiresAtMs!,
      );
      final shared = await deriveSharedBits(_keyPair!, guest.pub);
      final key = await deriveSessionKey(shared, _sid!, transcript);
      final cipher = EnvelopeCipher(_sid!, key);
      final proof = tokenProofHex(_token!, transcript);
      final code = await safetyCode(transcript);
      _sessionCipher = cipher;
      _pairingToken = _token;
      _transcript = transcript;
      _guestStatus = 'confirmed';
      _guestConfirm = {
        'device': device.toJson(),
        'pub': _keyPair!.publicKey,
        'exp': _expiresAtMs,
        'proof': proof,
        'syncSettings': _state.syncSettings,
      };
      _responder = _createResponder(_token!, transcript);
      _pairing = true;
      _emit(_state.copyWith(
        phase: 'transferring',
        peerName: guest.device.name,
        safetyCode: code,
        isTransferring: true,
        held: false,
        qrPayload: null,
        progress: const SyncProgress(label: 'Handshake', done: 0, total: 0, bytesDone: 0, bytesTotal: 0),
        message: 'Transfer in progress…',
      ));
      if (_relayActive) unawaited(_extendRelay());
    } catch (error) {
      _fail('Pairing failed: ${_messageOf(error)}');
    }
  }

  // -------------------------------------------------------------- QR guest

  @override
  Future<void> scanQr(String payload) async {
    final parsed = parsePairUri(payload);
    if (parsed.error != null) {
      _fail(parsed.error!);
      return;
    }
    final invite = parsed.invite!;
    final expired = validatePairInvite(invite, _now());
    if (expired != null) {
      _fail(expired);
      return;
    }
    if (invite.hosts.isNotEmpty && invite.hosts.every((h) => h == 'preview')) {
      _fail('This invite belongs to the browser preview. Use the installed app to sync.');
      return;
    }
    await _teardown();
    _mode = 'qr';
    _role = 'guest';
    _sid = invite.sid;
    _sessionSid = invite.sid;
    _token = invite.token;
    _expiresAtMs = invite.exp;
    _pairingToken = invite.token;
    _keyPair = await generateKeyPair();
    final tokenKey = await deriveTokenKey(invite.token, invite.sid, 'join');
    _tokenCipher = EnvelopeCipher(invite.sid, tokenKey);
    _emit(SyncState(
      mode: 'qr',
      role: 'guest',
      phase: 'connecting',
      peerName: 'the host device',
      expiresAtMs: invite.exp,
      nowMs: _now(),
      message: 'Connecting to the host device…',
    ));
    _startTick();
    unawaited(_continueGuest(invite));
  }

  Future<void> _continueGuest(PairInvite invite) async {
    try {
      SyncChannel? channel;
      var joined = false;
      if (invite.relay != null && invite.relay!.isNotEmpty) {
        try {
          final auth = sha256HexText(invite.token);
          await _postJson('${invite.relay}/relay/join', {'sid': invite.sid, 'auth': auth}, timeoutMs: 6000);
          channel = _RelayGuestChannel(
            engine: this,
            relay: invite.relay!,
            sid: invite.sid,
            auth: auth,
            tokenCipher: _tokenCipher,
            sessionCipher: () => _sessionCipher,
          );
        } catch (_) {
          channel = null;
        }
      }
      if (channel == null) {
        // A new QR carries the host's LAN addresses. Older invites relied on
        // the UDP probe, so probe only when the invite has no addresses.
        var directHosts = invite.hosts.where((h) => h != 'preview').toList();
        if (directHosts.isEmpty) {
          final probed = await _probeQrHost(invite.sid);
          if (probed != null) directHosts = [probed];
        }
        if (directHosts.isNotEmpty) {
          channel = await _joinDirect(invite, directHosts);
          joined = channel != null;
        }
      }
      if (channel == null) {
        final deadline = DateTime.now().add(const Duration(milliseconds: _brokerTotalMs));
        var relayError = '';
        bool stillConnecting() => _role == 'guest' && ['connecting', 'awaiting-host'].contains(_state.phase);
        while (channel == null && DateTime.now().isBefore(deadline) && _now() < invite.exp && stillConnecting()) {
          final left = deadline.difference(DateTime.now()).inMilliseconds;
          final budget = left < _brokerJoinTimeoutMs ? left : _brokerJoinTimeoutMs;
          if (budget < 1000) break;
          final result = await _raceBrokerJoins(invite, budget, stillConnecting);
          if (result.channel != null) {
            channel = result.channel;
            joined = true;
            break;
          }
          if (result.error.isNotEmpty) relayError = result.error;
          if (DateTime.now().isBefore(deadline) && _now() < invite.exp && stillConnecting()) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
          }
        }
        if (channel == null) {
          final detail = relayError.isEmpty ? '' : ' Relay error: $relayError';
          throw SyncRpcError(
            'Could not reach the other device. Keep Vault Trade open on both devices, check that both have internet, then start a new QR invite.$detail',
          );
        }
      }
      if (_role != 'guest' || !['connecting', 'awaiting-host'].contains(_state.phase)) {
        if (channel is MqttGuestChannel) channel.close();
        return;
      }
      _guestChannel = channel;
      if (!joined) {
        await channel.call('t', 'join', {'device': device.toJson(), 'pub': _keyPair!.publicKey, 'exp': invite.exp});
      }
      if (!identical(_guestChannel, channel)) return;
      if (_state.phase == 'connecting') {
        _emit(_state.copyWith(phase: 'awaiting-host', message: 'Waiting for the host device to confirm…'));
      }
      var failures = 0;
      for (;;) {
        if (_role != 'guest' || !['awaiting-host', 'connecting'].contains(_state.phase)) return;
        if (_now() >= invite.exp) {
          _emit(_state.copyWith(phase: 'expired', message: 'This invite has expired. Ask the other device for a new QR.', qrPayload: null, expiresAtMs: null));
          await _teardown();
          return;
        }
        Map<String, dynamic> reply;
        try {
          reply = await channel.call('t', 'join-status', {});
          failures = 0;
        } catch (error) {
          failures++;
          if (failures >= 4) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 400));
          continue;
        }
        final status = reply['status'];
        if (status == 'pending') {
          await Future<void>.delayed(const Duration(milliseconds: 350));
          continue;
        }
        if (status == 'rejected') {
          _emit(_state.copyWith(phase: 'cancelled', message: 'The other device rejected the sync request.', expiresAtMs: null));
          await _teardown();
          return;
        }
        if (status == 'cancelled') {
          _emit(_state.copyWith(phase: 'cancelled', message: 'The other device stopped the invite.', expiresAtMs: null));
          await _teardown();
          return;
        }
        if (status == 'expired') {
          _emit(_state.copyWith(phase: 'expired', message: 'This invite has expired. Ask the other device for a new QR.', expiresAtMs: null));
          await _teardown();
          return;
        }
        if (status == 'confirmed') {
          await _acceptConfirm(reply['confirm'], invite, channel);
          return;
        }
        throw SyncRpcError('The host sent an unexpected reply.');
      }
    } catch (error) {
      _fail(_describeSyncError(error));
    }
  }

  /// Tries every built-in relay at once and resolves with the first channel
  /// that receives a reply to the join. Losing channels are closed at once.
  Future<({MqttGuestChannel? channel, String error})> _raceBrokerJoins(
    PairInvite invite,
    int budgetMs,
    bool Function() stillConnecting,
  ) async {
    final keyPair = _keyPair;
    final tokenCipher = _tokenCipher;
    if (keyPair == null || tokenCipher == null) {
      return (channel: null, error: 'The sync key is missing.');
    }
    final completer = Completer<({MqttGuestChannel? channel, String error})>();
    final active = <MqttGuestChannel>[];
    final failures = <String>[];
    var pending = kMqttBrokers.length;
    var settled = false;
    Timer? timer;

    void finish(MqttGuestChannel? winner, String error) {
      if (settled) return;
      settled = true;
      timer?.cancel();
      for (final candidate in active) {
        if (identical(candidate, winner)) continue;
        try {
          candidate.close();
        } catch (_) {
          // Already closed.
        }
      }
      active.clear();
      completer.complete((channel: winner, error: error));
    }

    timer = Timer(Duration(milliseconds: budgetMs + 250), () => finish(null, _summarizeRelayFailures(failures)));
    for (final broker in kMqttBrokers) {
      unawaited(() async {
        final started = DateTime.now();
        MqttGuestChannel? candidate;
        try {
          candidate = await MqttGuestChannel.connect(broker, invite.sid, tokenCipher, () => _sessionCipher);
          if (settled) {
            candidate.close();
            return;
          }
          active.add(candidate);
          final elapsed = DateTime.now().difference(started).inMilliseconds;
          final left = budgetMs - elapsed;
          await candidate
              .call(
                't',
                'join',
                {'device': device.toJson(), 'pub': keyPair.publicKey, 'exp': invite.exp},
                const {'resendMs': _brokerResendMs},
              )
              .timeout(Duration(milliseconds: left < 500 ? 500 : left));
          if (settled) {
            candidate.close();
            return;
          }
          if (!stillConnecting()) {
            candidate.close();
            finish(null, 'The sync was cancelled.');
            return;
          }
          active.remove(candidate);
          finish(candidate, '');
        } catch (error) {
          if (candidate != null) {
            try {
              candidate.close();
            } catch (_) {
              // Already closed.
            }
            active.remove(candidate);
          }
          if (settled) return;
          failures.add(_relayFailure(error));
          pending--;
          if (pending <= 0) finish(null, _summarizeRelayFailures(failures));
        }
      }());
    }
    return completer.future;
  }

  /// Tries every direct LAN address in parallel with a short timeout.
  Future<SyncChannel?> _joinDirect(PairInvite invite, List<String> directHosts) {
    final keyPair = _keyPair;
    if (keyPair == null) return Future.value(null);
    final completer = Completer<SyncChannel?>();
    var pending = directHosts.length;
    var settled = false;
    void finish(SyncChannel? channel) {
      if (settled) return;
      settled = true;
      completer.complete(channel);
    }

    for (final host in directHosts) {
      final candidate = _HttpSyncChannel(
        engine: this,
        baseUrl: 'http://$host',
        sid: invite.sid,
        tokenCipher: _tokenCipher,
        sessionCipher: () => _sessionCipher,
        retryManifest: false,
      );
      final attempt = candidate.call('t', 'join', {'device': device.toJson(), 'pub': keyPair.publicKey, 'exp': invite.exp});
      final timer = Timer(const Duration(milliseconds: 4000), () {
        if (settled) return;
        pending--;
        if (pending <= 0) finish(null);
      });
      attempt.then((_) {
        timer.cancel();
        finish(candidate);
      }, onError: (_) {
        timer.cancel();
        if (settled) return;
        pending--;
        if (pending <= 0) finish(null);
      });
    }
    return completer.future;
  }

  Future<void> _acceptConfirm(Object? rawConfirm, PairInvite invite, SyncChannel channel) async {
    if (_keyPair == null) throw SyncRpcError('The sync key is missing.');
    if (_now() >= invite.exp) {
      _emit(_state.copyWith(phase: 'expired', message: 'This invite has expired. Ask the other device for a new QR.', expiresAtMs: null));
      await _teardown();
      return;
    }
    if (rawConfirm is! Map) throw SyncRpcError('The host sent an unexpected reply.');
    final confirm = Map<String, dynamic>.from(rawConfirm);
    final hostDevice = sanitizeDevice(confirm['device']);
    if (hostDevice == null || hostDevice.id == device.id) throw SyncRpcError('The host sent invalid device details.');
    if (!isPublicKey(confirm['pub'])) throw SyncRpcError('The host sent an invalid key.');
    if (confirm['exp'] != invite.exp) throw SyncRpcError('The invite expiry does not match.');
    if (await keyFingerprint(confirm['pub'] as String) != invite.fp) {
      throw SyncRpcError('The invite key does not match the QR code.');
    }
    final transcript = buildTranscript(
      sid: invite.sid,
      deviceA: device,
      deviceB: hostDevice,
      pubA: _keyPair!.publicKey,
      pubB: confirm['pub'] as String,
      exp: invite.exp,
    );
    if (!verifyTokenProofHex(invite.token, transcript, confirm['proof'])) {
      throw SyncRpcError('The host could not prove it holds the invite token.');
    }
          final shared = await deriveSharedBits(_keyPair!, confirm['pub'] as String);
    final key = await deriveSessionKey(shared, invite.sid, transcript);
    _sessionCipher = EnvelopeCipher(invite.sid, key);
    _pairingToken = invite.token;
    _transcript = transcript;
    _peerCreds = _PeerCreds(device: hostDevice, address: '', port: 0, sessionId: invite.sid, token: '', pub: confirm['pub'] as String);
    _pairing = true;
    final code = await safetyCode(transcript);
    final syncSettings = confirm['syncSettings'] == true;
    _emit(_state.copyWith(
      phase: 'transferring',
      peerName: hostDevice.name,
      safetyCode: code,
      isTransferring: true,
      qrPayload: null,
      error: null,
      progress: const SyncProgress(label: 'Handshake', done: 0, total: 0, bytesDone: 0, bytesTotal: 0),
      message: 'Transfer in progress…',
    ));
    await _runInitiatorFlow(channel, hostDevice.name, syncSettings, 'pull');
  }

  // -------------------------------------------------------- responder & flow

  SyncResponder _createResponder(String token, String transcript) {
    return SyncResponder(
      device: device,
      token: token,
      transcript: transcript,
      buildLocal: (syncSettings) => context.buildLocal(syncSettings),
      commit: ({required docs, required media, required remoteManifest, required syncSettings, Map<String, String> choices = const {}}) async {
        final applied = await context.applyIncoming(SyncApplyInput(docs: docs, media: media, remoteManifest: remoteManifest, choices: choices));
        _responderApplied = applied;
        return applied;
      },
      onProgress: (progress) => _emit(_state.copyWith(progress: progress, nowMs: _now())),
      onFinalize: ({required trades, required strategies, required watchlist, required screenshots}) {
        _finishResponder(trades: trades, strategies: strategies, watchlist: watchlist, screenshots: screenshots);
      },
      onAbort: () {
        if (_state.phase == 'transferring') {
          _emit(_state.copyWith(phase: 'cancelled', message: 'The other device stopped the sync.'));
        }
        unawaited(_teardown());
      },
    );
  }

  void _finishResponder({required int trades, required int strategies, required int watchlist, required int screenshots}) {
    final applied = _responderApplied ?? const SyncApplied();
    final summary = SyncResultSummary(
      peerName: _peerCreds?.device.name ?? _state.peerName ?? 'the other device',
      receivedTrades: applied.trades,
      receivedStrategies: applied.strategies,
      receivedWatchlist: applied.watchlist,
      receivedScreenshots: applied.screenshots,
      sentTrades: trades,
      sentStrategies: strategies,
      sentWatchlist: watchlist,
      sentScreenshots: screenshots,
      settingsApplied: applied.settingsApplied,
    );
    _emit(_state.copyWith(
      phase: 'done',
      result: summary,
      message: 'Sync complete.',
      safetyCode: null,
      progress: null,
      isTransferring: false,
      held: false,
      qrPayload: null,
      expiresAtMs: null,
      conflicts: const [],
    ));
    // Keep the transport open briefly so the finalize reply can reach the
    // guest over the relay; without this the MQTT link closes before the reply
    // is published and the guest waits for its 18 s request timeout.
    _tickTimer?.cancel();
    _tickTimer = null;
    final doneSid = _sid;
    Timer(const Duration(milliseconds: 800), () {
      if (_sid == doneSid && _state.phase == 'done') unawaited(_teardown());
    });
  }

  /// Shows the per-section conflict prompt and waits for [resolveConflicts].
  Future<Map<String, String>> _askConflicts(List<SyncConflict> conflicts, String peerName) async {
    _abortConflictPrompt();
    final completer = Completer<Map<String, String>>();
    _conflictCompleter = completer;
    _emit(_state.copyWith(
      phase: 'conflict',
      conflicts: conflicts,
      progress: null,
      message: 'Choose what to keep in each section for $peerName.',
      nowMs: _now(),
    ));
    final choices = await completer.future;
    if (_state.phase == 'conflict') {
      _emit(_state.copyWith(phase: 'transferring', conflicts: const [], message: 'Transfer in progress…'));
    }
    return choices;
  }

  @override
  Future<void> resolveConflicts(Map<String, String> choices) async {
    final pending = _conflictCompleter;
    if (pending == null || pending.isCompleted) return;
    _conflictCompleter = null;
    pending.complete(Map<String, String>.from(choices));
  }

  Future<void> _runInitiatorFlow(SyncChannel channel, String peerName, bool syncSettings, String settingsMode) async {
    try {
      final summary = await runInitiator(
        channel: channel,
        token: _pairingToken!,
        transcript: _transcript!,
        device: device,
        peerName: peerName,
        syncSettings: syncSettings,
        settingsMode: settingsMode,
        buildLocal: () => context.buildLocal(syncSettings),
        applyIncoming: context.applyIncoming,
        onProgress: (progress) => _emit(_state.copyWith(progress: progress, nowMs: _now())),
        resolveConflicts: _askConflicts,
      );
      if (_state.phase == 'cancelled') {
        await _teardown();
        return;
      }
      _emit(_state.copyWith(
        phase: 'done',
        result: summary,
        message: 'Sync complete.',
        safetyCode: null,
        progress: null,
        isTransferring: false,
        held: false,
        qrPayload: null,
        expiresAtMs: null,
        conflicts: const [],
      ));
      await _teardown();
    } catch (error) {
      if (_state.phase == 'cancelled') {
        await _teardown();
        return;
      }
      try {
        await channel.call('s', 'abort', {}).timeout(const Duration(milliseconds: 600));
      } catch (_) {}
      _fail(_messageOf(error));
    }
  }

  // ------------------------------------------------------------- relay

  Future<void> _relayHostLoop(String base, String sid, String auth) async {
    var after = 0;
    while (_relayActive) {
      Map<String, dynamic> poll;
      try {
        poll = await _getJson('$base/relay/poll?sid=${Uri.encodeQueryComponent(sid)}&role=host&auth=${Uri.encodeQueryComponent(auth)}&after=$after&wait=10000', timeoutMs: 16000);
      } catch (_) {
        if (!_relayActive) return;
        await Future<void>.delayed(const Duration(milliseconds: 600));
        continue;
      }
      after = (poll['next'] as num?)?.toInt() ?? after;
      final messages = poll['messages'];
      if (messages is! List) continue;
      for (final message in messages) {
        if (!_relayActive) return;
        try {
          final env = message is Map ? message['envelope'] : null;
          final handled = await _handleEnvelope(env);
          await _postJson('$base/relay/send', {'sid': sid, 'role': 'host', 'auth': auth, 'envelope': handled.toJson()}, timeoutMs: 6000);
        } catch (_) {}
      }
    }
  }

  Future<void> _extendRelay() async {
    final base = relayUrl?.trim().replaceFirst(RegExp(r'/+$'), '');
    if (!_relayActive || base == null || base.isEmpty || _relayAuth == null || _sid == null) return;
    try {
      await _postJson('$base/relay/extend', {'sid': _sid, 'auth': _relayAuth, 'exp': _now() + 600000}, timeoutMs: 6000);
    } catch (_) {}
  }

  // ------------------------------------------------------------- cancel

  @override
  Future<void> cancel() async {
    final phase = _state.phase;
    _abortConflictPrompt();
    if (!['idle', 'done', 'expired', 'error', 'cancelled'].contains(phase)) {
      if (_mode == 'lan' && _sessionCipher != null && _pairing && device.id.compareTo(_peerCreds?.device.id ?? '') < 0) {
        final creds = _peerCreds;
        final cipher = _sessionCipher;
        if (creds != null && cipher != null) {
          unawaited(() async {
            try {
              final env = await cipher.seal('s', {'type': 'abort'});
              await _postJson('http://${_formatHost(creds.address)}:${creds.port}/v1/msg', {'sid': _sessionSid, 'envelope': env.toJson()}, timeoutMs: 2000);
            } catch (_) {}
          }());
        }
      }
      if (_mode == 'qr' && _role == 'host' && _guestJoined && _tokenCipher != null && !_state.isTransferring) {
        _guestStatus = 'cancelled';
        _emit(_state.copyWith(phase: 'cancelled', message: 'Sync stopped.', qrPayload: null, expiresAtMs: null));
        await Future<void>.delayed(const Duration(milliseconds: 900));
        await _teardown();
        return;
      }
      if (_mode == 'qr' && _role == 'guest' && _guestChannel != null) {
        final channel = _guestChannel!;
        unawaited(() async {
          try {
            await channel.call('t', 'cancel', {}).timeout(const Duration(milliseconds: 600));
          } catch (_) {}
        }());
      }
    }
    _emit(_state.copyWith(
      phase: 'cancelled',
      message: 'Sync stopped.',
      qrPayload: null,
      expiresAtMs: null,
      safetyCode: null,
      progress: null,
      isTransferring: false,
      held: false,
      conflicts: const [],
    ));
    await _teardown();
  }

  // ------------------------------------------------------------- HTTP helpers

  Future<Map<String, dynamic>> _postJson(String url, Map<String, dynamic> body, {int timeoutMs = _requestTimeoutMs}) async {
    final res = await http
        .post(Uri.parse(url), headers: const {'Content-Type': 'application/json'}, body: jsonEncode(body))
        .timeout(Duration(milliseconds: timeoutMs));
    Map<String, dynamic> decoded;
    try {
      final parsed = jsonDecode(res.body);
      decoded = parsed is Map ? Map<String, dynamic>.from(parsed) : <String, dynamic>{};
    } catch (_) {
      throw SyncRpcError('The other device sent an invalid reply.');
    }
    if (res.statusCode != 200 || decoded['ok'] == false) {
      throw SyncRpcError('${decoded['error'] ?? 'The other device could not complete the request.'}');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> _getJson(String url, {int timeoutMs = _requestTimeoutMs}) async {
    final res = await http.get(Uri.parse(url)).timeout(Duration(milliseconds: timeoutMs));
    final parsed = jsonDecode(res.body);
    if (res.statusCode != 200 || parsed is! Map) throw SyncRpcError('The relay is not reachable.');
    return Map<String, dynamic>.from(parsed);
  }
}

class _HttpSyncChannel implements SyncChannel {
  _HttpSyncChannel({
    required this.engine,
    required this.baseUrl,
    required this.sid,
    required this.tokenCipher,
    required this.sessionCipher,
    this.retryManifest = false,
  });
  final IoSyncEngine engine;
  final String baseUrl;
  final String sid;
  final EnvelopeCipher? tokenCipher;
  final EnvelopeCipher? Function() sessionCipher;
  final bool retryManifest;

  @override
  Future<Map<String, dynamic>> call(String kind, String type, [Map<String, dynamic> payload = const {}]) async {
    for (var attempt = 0;; attempt++) {
      try {
        final cipher = kind == 't' ? tokenCipher : sessionCipher();
        if (cipher == null) throw SyncRpcError('No sync session is active.');
        final env = await cipher.seal(kind, {'type': type, ...payload});
        final reply = await engine._postJson('$baseUrl/v1/msg', {'sid': sid, 'envelope': env.toJson()});
        final inbox = reply['envelope'];
        if (inbox == null) throw SyncRpcError('The other device sent an invalid reply.');
        final opened = await cipher.open(inbox, kind);
        if (opened['ok'] == false) throw SyncRpcError('${opened['error'] ?? 'The sync request failed.'}');
        return opened;
      } catch (error) {
        final message = _messageOf(error);
        if (retryManifest &&
            type == 'manifest' &&
            attempt < 20 &&
            RegExp(r'No sync session|refused|closed|reset|socket|timed out|Connection', caseSensitive: false).hasMatch(message)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        rethrow;
      }
    }
  }
}

class _RelayGuestChannel implements SyncChannel {
  _RelayGuestChannel({
    required this.engine,
    required this.relay,
    required this.sid,
    required this.auth,
    required this.tokenCipher,
    required this.sessionCipher,
  });
  final IoSyncEngine engine;
  final String relay;
  final String sid;
  final String auth;
  final EnvelopeCipher? tokenCipher;
  final EnvelopeCipher? Function() sessionCipher;
  int _after = 0;

  Future<Map<String, dynamic>> _poll() async {
    final res = await engine._getJson(
      '$relay/relay/poll?sid=${Uri.encodeQueryComponent(sid)}&role=guest&auth=${Uri.encodeQueryComponent(auth)}&after=$_after&wait=10000',
      timeoutMs: 16000,
    );
    _after = (res['next'] as num?)?.toInt() ?? _after;
    final messages = res['messages'];
    if (messages is List && messages.isNotEmpty) {
      final first = messages.first;
      if (first is Map && first['envelope'] is Map) return Map<String, dynamic>.from(first['envelope'] as Map);
    }
    throw SyncRpcError('The relay did not return a reply.');
  }

  @override
  Future<Map<String, dynamic>> call(String kind, String type, [Map<String, dynamic> payload = const {}]) async {
    final cipher = kind == 't' ? tokenCipher : sessionCipher();
    if (cipher == null) throw SyncRpcError('No sync session is active.');
    final env = await cipher.seal(kind, {'type': type, ...payload});
    await engine._postJson('$relay/relay/send', {'sid': sid, 'role': 'guest', 'auth': auth, 'envelope': env.toJson()}, timeoutMs: 6000);
    final deadline = DateTime.now().add(const Duration(seconds: 18));
    while (DateTime.now().isBefore(deadline)) {
      Map<String, dynamic> inbox;
      try {
        inbox = await _poll();
      } catch (_) {
        continue;
      }
      try {
        final opened = await cipher.open(inbox, kind);
        if (opened['ok'] == false) throw SyncRpcError('${opened['error'] ?? 'The sync request failed.'}');
        return opened;
      } catch (_) {
        // A reply to an earlier envelope or a malformed message: keep waiting.
      }
    }
    throw SyncRpcError('The relay did not reply in time.');
  }
}

int _now() => DateTime.now().millisecondsSinceEpoch;

String _formatHost(String host) => host.contains(':') && !host.startsWith('[') ? '[$host]' : host;

/// LAN IPv4 addresses this phone offers in a QR invite so a desktop on the same Wi-Fi joins directly.
Future<List<String>> _localLanHosts(int port) async {
  final hosts = <String>[];
  try {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    for (final iface in interfaces) {
      for (final address in iface.addresses) {
        // 169.254.x.x is a link-local address with no route from another device.
        if (address.address.startsWith('169.254.')) continue;
        final host = '${address.address}:$port';
        if (!hosts.contains(host)) hosts.add(host);
      }
    }
  } catch (_) {
    // No LAN interface: the relays still work.
  }
  return hosts.take(4).toList();
}

String _relayFailure(Object error) {
  if (error is TimeoutException) return 'The relay did not answer in time.';
  final text = _messageOf(error);
  if (text.contains('Future not completed') || text.contains('TimeoutException')) {
    return 'The relay did not answer in time.';
  }
  return text;
}

/// Picks the clearest relay failure from the parallel broker attempts.
String _summarizeRelayFailures(List<String> failures) {
  if (failures.isEmpty) return 'The relay did not answer in time.';
  if (failures.any((failure) => failure.toLowerCase().contains('did not answer in time'))) {
    return 'The relay did not answer in time.';
  }
  final counts = <String, int>{};
  for (final failure in failures) {
    counts[failure] = (counts[failure] ?? 0) + 1;
  }
  var best = failures.first;
  var bestCount = 0;
  counts.forEach((message, count) {
    if (count > bestCount) {
      best = message;
      bestCount = count;
    }
  });
  return best;
}

String _messageOf(Object error) {
  final text = error is SyncRpcError ? error.message : error.toString();
  return text.replaceFirst(RegExp(r'^Exception: '), '').replaceFirst(RegExp(r'^Bad state: '), '');
}

final RegExp _networkErrorRe = RegExp(
  r'ECONNREFUSED|ECONNRESET|EHOSTUNREACH|ENETUNREACH|ETIMEDOUT|ENOTFOUND|EAI_AGAIN|SocketException|ClientException|HandshakeException|timed out|timeout|did not answer|TLS|certificate|reachable|relay connection',
  caseSensitive: false,
);

/// Maps raw socket and relay failures to a message a trader can act on.
String _describeSyncError(Object error) {
  if (error is SyncRpcError) return error.message;
  final message = _messageOf(error);
  if (_networkErrorRe.hasMatch(message)) {
    return 'Could not reach the other device. Keep Vault Trade open on both devices, check that both have internet, then start a new QR invite.';
  }
  return message;
}
