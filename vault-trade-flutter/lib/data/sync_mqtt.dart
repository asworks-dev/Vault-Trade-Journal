// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../logic/sync_protocol.dart';

/// Built-in MQTT-over-TLS relays for QR sync across networks.
///
/// The public brokers only see a random session topic and end-to-end encrypted
/// envelopes. Every payload still goes through [EnvelopeCipher].
class MqttBroker {
  const MqttBroker(this.key, this.host, this.port);
  final String key;
  final String host;
  final int port;
}

const List<MqttBroker> kMqttBrokers = [
  MqttBroker('emqx', 'broker.emqx.io', 8883),
  MqttBroker('hivemq', 'broker.hivemq.com', 8883),
];

MqttBroker? findMqttBroker(String key) {
  for (final broker in kMqttBrokers) {
    if (broker.key == key) return broker;
  }
  return null;
}

const String _topicPrefix = 'vaulttrade/sync/v1';
const int _maxPacketBytes = 2 * 1024 * 1024;
const Duration _pingInterval = Duration(seconds: 25);
const Duration _connectTimeout = Duration(seconds: 6);
const Duration _requestTimeout = Duration(seconds: 18);

List<int> _encodeVarint(int value) {
  final out = <int>[];
  var rest = value;
  do {
    var byte = rest % 128;
    rest ~/= 128;
    if (rest > 0) byte |= 128;
    out.add(byte);
  } while (rest > 0);
  return out;
}

List<int> _encodeString(String value) {
  final data = utf8.encode(value);
  return [data.length >> 8, data.length & 0xff, ...data];
}

Uint8List _packet(int type, int flags, List<int> body) =>
    Uint8List.fromList([(type << 4) | flags, ..._encodeVarint(body.length), ...body]);

Uint8List _connectPacket(String clientId) => _packet(1, 0, [
      ..._encodeString('MQTT'),
      4, 2, 0, 60,
      ..._encodeString(clientId),
    ]);

Uint8List _subscribePacket(int packetId, String topic) => _packet(8, 2, [
      (packetId >> 8) & 0xff,
      packetId & 0xff,
      ..._encodeString(topic),
      0,
    ]);

Uint8List _publishPacket(String topic, List<int> payload) =>
    _packet(3, 0, [..._encodeString(topic), ...payload]);

/// Minimal MQTT 3.1.1 client over TLS (QoS 0, clean session).
class MqttConnection {
  MqttConnection._(this._socket, this._onMessage, this._onClose, this._deadline) {
    _subscription = _socket.listen(
      _onData,
      onDone: _handleClosed,
      onError: (_) => _handleClosed(),
      cancelOnError: false,
    );
  }

  final Socket _socket;
  final void Function(String topic, Uint8List payload) _onMessage;
  final void Function()? _onClose;
  /// One hard deadline covers TCP, TLS, CONNACK and SUBACK together.
  final DateTime _deadline;
  late final StreamSubscription<Uint8List> _subscription;
  final Map<int, Completer<void>> _subWaiters = {};
  Completer<void>? _connack;
  Timer? _pingTimer;
  Uint8List _buffer = Uint8List(0);
  int _offset = 0;
  int _nextPacketId = 1;
  bool _closed = false;
  bool _closeNotified = false;

  static Duration _remaining(DateTime deadline) {
    final left = deadline.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  static Future<MqttConnection> connect(
    String host,
    int port,
    void Function(String topic, Uint8List payload) onMessage, {
    void Function()? onClose,
    Duration timeout = _connectTimeout,
  }) async {
    final deadline = DateTime.now().add(timeout);
    Socket? plain;
    SecureSocket socket;
    try {
      // The public relays are IPv4-only in practice (HiveMQ publishes AAAA
      // records that do not accept MQTT), so connect to each IPv4 address
      // directly and keep the host name for TLS SNI and certificate checks.
      final addresses = await InternetAddress.lookup(host, type: InternetAddressType.IPv4).timeout(_remaining(deadline));
      Object? lastError;
      for (final address in addresses) {
        final left = _remaining(deadline);
        if (left <= Duration.zero) break;
        try {
          plain = await Socket.connect(address, port, timeout: left);
          break;
        } catch (error) {
          lastError = error;
        }
      }
      if (plain == null) throw lastError ?? StateError('No IPv4 address for $host.');
      final pending = plain;
      // The timeout covers the TLS handshake too; a stalled handshake must not
      // hang QR pairing.
      socket = await SecureSocket.secure(pending, host: host).timeout(_remaining(deadline), onTimeout: () {
        pending.destroy();
        throw SyncRpcError('The relay did not answer in time.');
      });
    } on SyncRpcError {
      plain?.destroy();
      rethrow;
    } catch (_) {
      plain?.destroy();
      throw SyncRpcError('The relay is not reachable.');
    }
    final conn = MqttConnection._(socket, onMessage, onClose, deadline);
    try {
      await conn._handshake();
    } catch (_) {
      conn.close();
      rethrow;
    }
    return conn;
  }

  Future<void> _handshake() async {
    final completer = Completer<void>();
    _connack = completer;
    final id = 'vt-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-${identityHashCode(this)}';
    _write(_connectPacket(id));
    await completer.future.timeout(_remaining(_deadline), onTimeout: () {
      throw SyncRpcError('The relay did not answer in time.');
    });
    _pingTimer = Timer.periodic(_pingInterval, (_) {
      try {
        _write(Uint8List.fromList([0xc0, 0x00]));
      } catch (_) {
        // The close handler reconnects the host link.
      }
    });
  }

  void _write(List<int> data) {
    if (_closed) throw SyncRpcError('The relay connection is closed.');
    _socket.add(data);
  }

  Future<void> subscribe(String topic) async {
    final packetId = _nextPacketId;
    _nextPacketId = _nextPacketId >= 65535 ? 1 : _nextPacketId + 1;
    final completer = Completer<void>();
    _subWaiters[packetId] = completer;
    try {
      _write(_subscribePacket(packetId, topic));
      // SUBACK has its own window; the connect deadline may already be spent on
      // a slow TLS handshake and must not starve the subscription.
      await completer.future.timeout(_connectTimeout, onTimeout: () {
        throw SyncRpcError('The relay did not confirm the subscription.');
      });
    } finally {
      _subWaiters.remove(packetId);
    }
  }

  void publish(String topic, List<int> payload) {
    if (payload.length > kSyncEnvelopeBytes) {
      throw SyncRpcError('This sync message is too large for the relay.');
    }
    _write(_publishPacket(topic, payload));
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _pingTimer?.cancel();
    _pingTimer = null;
    _failWaiters(SyncRpcError('The relay connection was closed.'));
    try {
      _socket.add(const [0xe0, 0x00]);
    } catch (_) {}
    try {
      _socket.destroy();
    } catch (_) {}
    unawaited(_subscription.cancel());
    _notifyClosed();
  }

  void _failWaiters(SyncRpcError error) {
    final connack = _connack;
    _connack = null;
    if (connack != null && !connack.isCompleted) connack.completeError(error);
    final waiters = _subWaiters.values.toList();
    _subWaiters.clear();
    for (final waiter in waiters) {
      if (!waiter.isCompleted) waiter.completeError(error);
    }
  }

  void _handleClosed() {
    if (_closed) {
      _notifyClosed();
      return;
    }
    _closed = true;
    _pingTimer?.cancel();
    _pingTimer = null;
    _failWaiters(SyncRpcError('The relay connection was closed.'));
    _notifyClosed();
  }

  void _notifyClosed() {
    if (_closeNotified) return;
    _closeNotified = true;
    final callback = _onClose;
    if (callback != null) {
      try {
        callback();
      } catch (_) {}
    }
  }

  void _onData(Uint8List chunk) {
    if (_closed) return;
    final remaining = _buffer.length - _offset;
    final merged = Uint8List(remaining + chunk.length);
    merged.setRange(0, remaining, _buffer, _offset);
    merged.setRange(remaining, merged.length, chunk);
    _buffer = merged;
    _offset = 0;
    for (;;) {
      if (_offset >= _buffer.length) return;
      final header = _buffer[_offset];
      var multiplier = 1;
      var length = 0;
      var pos = _offset + 1;
      var digits = 0;
      int digit;
      do {
        if (pos >= _buffer.length) return;
        digit = _buffer[pos];
        pos += 1;
        length += (digit & 127) * multiplier;
        multiplier *= 128;
        digits += 1;
        if (digits > 4) {
          _handleClosed();
          return;
        }
      } while ((digit & 128) != 0);
      if (length > _maxPacketBytes) {
        _handleClosed();
        return;
      }
      if (_buffer.length < pos + length) return;
      final body = Uint8List.sublistView(_buffer, pos, pos + length);
      _offset = pos + length;
      try {
        _handlePacket(header >> 4, header & 0x0f, body);
      } catch (_) {
        _handleClosed();
        return;
      }
      if (_closed) return;
    }
  }

  void _handlePacket(int type, int flags, Uint8List body) {
    if (type == 2) {
      if (body.length < 2) throw StateError('Invalid relay reply.');
      if (body[1] != 0) throw StateError('The relay refused the connection.');
      final connack = _connack;
      _connack = null;
      if (connack != null && !connack.isCompleted) connack.complete();
      return;
    }
    if (type == 3) {
      if (body.length < 2) return;
      final topicLength = (body[0] << 8) | body[1];
      if (body.length < 2 + topicLength) return;
      final topic = utf8.decode(Uint8List.sublistView(body, 2, 2 + topicLength), allowMalformed: true);
      final qos = (flags >> 1) & 3;
      final start = 2 + topicLength + (qos > 0 ? 2 : 0);
      if (start > body.length) return;
      _onMessage(topic, Uint8List.fromList(Uint8List.sublistView(body, start)));
      return;
    }
    if (type == 9) {
      if (body.length < 2) return;
      final packetId = (body[0] << 8) | body[1];
      final waiter = _subWaiters[packetId];
      if (waiter == null || waiter.isCompleted) return;
      if (body.length >= 3 && body[2] == 0x80) {
        waiter.completeError(SyncRpcError('The relay refused the subscription.'));
      } else {
        waiter.complete();
      }
    }
  }
}

Object? _parsePayload(Uint8List payload) {
  try {
    return jsonDecode(utf8.decode(payload));
  } catch (_) {
    return null;
  }
}

/// Host side: listens on the broker and answers encrypted envelopes.
class MqttHostLink {
  MqttHostLink._(this.broker, this.sid, this._handle);

  final MqttBroker broker;
  final String sid;
  final Future<SyncEnvelope?> Function(Object? envelope) _handle;
  MqttConnection? _conn;
  bool _stopped = false;
  Future<void> _chain = Future<void>.value();

  static Future<MqttHostLink> start(
    MqttBroker broker,
    String sid,
    Future<SyncEnvelope?> Function(Object? envelope) handle,
  ) async {
    final link = MqttHostLink._(broker, sid, handle);
    try {
      await link._open();
      return link;
    } catch (_) {
      // A slow or busy broker must not leave this invite without a relay:
      // keep retrying in the background until the invite is torn down.
      link._conn?.close();
      link._conn = null;
      Timer(const Duration(milliseconds: 1200), () => unawaited(link._reconnect()));
      return link;
    }
  }

  Future<void> _open() async {
    MqttConnection? conn;
    conn = await MqttConnection.connect(
      broker.host,
      broker.port,
      (_, payload) {
        _chain = _chain.then((_) => _onPayload(payload)).catchError((_) {});
      },
      onClose: () {
        if (_conn == conn) {
          _conn = null;
          if (!_stopped) Timer(const Duration(milliseconds: 800), () => unawaited(_reconnect()));
        }
      },
    );
    try {
      await conn.subscribe('$_topicPrefix/$sid/host');
    } catch (_) {
      conn.close();
      rethrow;
    }
    if (_stopped) {
      conn.close();
      throw SyncRpcError('The relay link was stopped.');
    }
    _conn = conn;
  }

  Future<void> _reconnect() async {
    while (!_stopped) {
      try {
        await _open();
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 1000));
      }
    }
  }

  Future<void> _onPayload(Uint8List payload) async {
    if (_conn == null) return;
    final envelope = _parsePayload(payload);
    if (envelope == null) return;
    SyncEnvelope? reply;
    try {
      reply = await _handle(envelope);
    } catch (_) {
      reply = null;
    }
    final conn = _conn;
    if (reply != null && conn != null) {
      conn.publish('$_topicPrefix/$sid/guest', utf8.encode(jsonEncode(reply.toJson())));
    }
  }

  void close() {
    _stopped = true;
    final conn = _conn;
    _conn = null;
    conn?.close();
  }
}

/// Guest side: publishes to the host topic and waits for the encrypted reply.
class MqttGuestChannel implements SyncChannel {
  MqttGuestChannel._(this._conn, this.sid, this._tokenCipher, this._sessionCipher);

  final MqttConnection _conn;
  final String sid;
  final EnvelopeCipher? _tokenCipher;
  final EnvelopeCipher? Function() _sessionCipher;
  final List<Uint8List> _inbox = [];
  SyncRpcError? _closedError;
  Completer<Uint8List>? _waiter;

  static Future<MqttGuestChannel> connect(
    MqttBroker broker,
    String sid,
    EnvelopeCipher? tokenCipher,
    EnvelopeCipher? Function() sessionCipher,
  ) async {
    MqttGuestChannel? channel;
    final conn = await MqttConnection.connect(
      broker.host,
      broker.port,
      (_, payload) => channel?._onMessage(payload),
      onClose: () => channel?._onClosed(),
    );
    channel = MqttGuestChannel._(conn, sid, tokenCipher, sessionCipher);
    try {
      await conn.subscribe('$_topicPrefix/$sid/guest');
    } catch (_) {
      conn.close();
      rethrow;
    }
    return channel;
  }

  void _onMessage(Uint8List payload) {
    final waiter = _waiter;
    if (waiter != null && !waiter.isCompleted) {
      _waiter = null;
      waiter.complete(payload);
    } else {
      _inbox.add(payload);
    }
  }

  void _onClosed() {
    _closedError = SyncRpcError('The relay connection dropped. Start a new QR invite and try again.');
    final waiter = _waiter;
    _waiter = null;
    if (waiter != null && !waiter.isCompleted) waiter.completeError(_closedError!);
  }

  Future<Uint8List> _nextMessage(Duration timeout) {
    if (_inbox.isNotEmpty) return Future.value(_inbox.removeAt(0));
    final closed = _closedError;
    if (closed != null) return Future.error(closed);
    final completer = Completer<Uint8List>();
    _waiter = completer;
    return completer.future.timeout(timeout, onTimeout: () {
      if (identical(_waiter, completer)) _waiter = null;
      throw SyncRpcError('The other device did not answer in time.');
    });
  }

  @override
  Future<Map<String, dynamic>> call(String kind, String type, [Map<String, dynamic> payload = const {}, Map<String, Object> options = const {}]) async {
    final cipher = kind == 't' ? _tokenCipher : _sessionCipher();
    if (cipher == null) throw SyncRpcError('No sync session is active.');
    final topic = '$_topicPrefix/$sid/host';
    final resendRaw = options['resendMs'];
    final resendMs = resendRaw is int && resendRaw > 0 ? resendRaw : 0;
    Future<void> publish() async {
      final env = await cipher.seal(kind, {'type': type, ...payload});
      _conn.publish(topic, utf8.encode(jsonEncode(env.toJson())));
    }

    await publish();
    final deadline = DateTime.now().add(_requestTimeout);
    while (DateTime.now().isBefore(deadline)) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) break;
      Uint8List raw;
      try {
        final wait = resendMs > 0 && remaining > Duration(milliseconds: resendMs)
            ? Duration(milliseconds: resendMs)
            : remaining;
        raw = await _nextMessage(wait);
      } catch (error) {
        // QoS 0 on a public broker can drop the request, or the host can still
        // be subscribing. Re-seal (new sequence number) and send it again.
        if (resendMs > 0 && _closedError == null && DateTime.now().isBefore(deadline)) {
          await publish();
          continue;
        }
        rethrow;
      }
      final inbox = _parsePayload(raw);
      Map<String, dynamic> opened;
      try {
        opened = await cipher.open(inbox, kind);
      } catch (_) {
        continue;
      }
      if (opened['ok'] == false) throw SyncRpcError('${opened['error'] ?? 'The other device refused the request.'}');
      return opened;
    }
    throw SyncRpcError('The other device did not answer in time.');
  }

  void close() {
    _conn.close();
  }
}
