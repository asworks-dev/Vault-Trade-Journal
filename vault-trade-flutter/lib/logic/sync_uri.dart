// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'sync_crypto.dart';

/// Public MQTT relays built into the apps for QR sync across networks.
const List<String> kSyncBrokerKeys = ['emqx', 'hivemq'];

class PairInvite {
  const PairInvite({
    required this.sid,
    required this.token,
    required this.exp,
    required this.hosts,
    required this.fp,
    this.relay,
    this.brokers = const [],
  });
  final String sid;
  final String token;
  final int exp;
  final List<String> hosts;
  final String fp;
  final String? relay;
  final List<String> brokers;
}

String buildPairUri(PairInvite invite) {
  final params = <String, String>{
    'sid': invite.sid,
    'tok': invite.token,
    'exp': '${invite.exp}',
    'h': invite.hosts.join(','),
    'fp': invite.fp,
    if (invite.relay != null && invite.relay!.isNotEmpty) 'r': invite.relay!,
    if (invite.brokers.isNotEmpty) 'm': invite.brokers.join(','),
  };
  final query = params.entries
      .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
      .join('&');
  return '$kSyncUriPrefix?$query';
}

final RegExp _hostPortRe = RegExp(
  r'^(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}|[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*|\[[0-9a-fA-F:]+\]):(\d{1,5})$',
);

bool _validHostEntry(String host) {
  if (host == 'preview') return true;
  final m = _hostPortRe.firstMatch(host);
  if (m == null) return false;
  final port = int.tryParse(m.group(1)!) ?? 0;
  return port > 0 && port <= 65535;
}

({PairInvite? invite, String? error}) parsePairUri(String raw) {
  const bad = 'That is not a Vault Trade invite.';
  final text = raw.trim();
  if (text.isEmpty || text.length > 2048) return (invite: null, error: 'That QR code is not a Vault Trade invite.');
  final uri = Uri.tryParse(text);
  if (uri == null) return (invite: null, error: bad);
  if (uri.scheme != 'vaulttrade' || uri.host != 'pair' || uri.userInfo.isNotEmpty || uri.port != 0 || uri.hasFragment) {
    return (invite: null, error: bad);
  }
  final allowed = {'sid', 'tok', 'exp', 'h', 'fp', 'r', 'm'};
  for (final key in uri.queryParametersAll.keys) {
    if (!allowed.contains(key)) return (invite: null, error: 'That invite has unknown fields.');
    if (uri.queryParametersAll[key]!.length != 1) return (invite: null, error: 'That invite has duplicate fields.');
  }
  final sid = uri.queryParameters['sid'] ?? '';
  final token = uri.queryParameters['tok'] ?? '';
  final expText = uri.queryParameters['exp'] ?? '';
  final hostText = uri.queryParameters['h'] ?? '';
  final fp = (uri.queryParameters['fp'] ?? '').toLowerCase();
  final relay = uri.queryParameters['r'];
  final brokerText = uri.queryParameters['m'];
  if (!isBase64Url(sid, 16, 64) || !isBase64Url(token, 32, 128)) {
    return (invite: null, error: 'That invite is missing its session or token.');
  }
  if (!RegExp(r'^\d{13,16}$').hasMatch(expText)) return (invite: null, error: 'That invite has an invalid expiry.');
  final exp = int.tryParse(expText);
  if (exp == null) return (invite: null, error: 'That invite has an invalid expiry.');
  final hosts = hostText.split(',').where((h) => h.isNotEmpty).toList();
  if (hosts.length > 8 || !hosts.every(_validHostEntry)) {
    return (invite: null, error: 'That invite has an invalid address.');
  }
  final brokers = <String>[];
  if (brokerText != null) {
    for (final key in brokerText.split(',').where((k) => k.isNotEmpty)) {
      if (!kSyncBrokerKeys.contains(key) || brokers.contains(key)) {
        return (invite: null, error: 'That invite has an invalid relay.');
      }
      brokers.add(key);
    }
    if (brokers.isEmpty) return (invite: null, error: 'That invite has an invalid relay.');
  }
  if (!RegExp(r'^[a-f0-9]{16,64}$').hasMatch(fp)) {
    return (invite: null, error: 'That invite has an invalid key fingerprint.');
  }
  if (relay != null) {
    final r = Uri.tryParse(relay);
    if (r == null || (r.scheme != 'http' && r.scheme != 'https') || r.userInfo.isNotEmpty || relay.length > 300) {
      return (invite: null, error: 'That invite has an invalid relay address.');
    }
  }
  if (hosts.isEmpty && brokers.isEmpty && relay == null) {
    return (invite: null, error: 'That invite has an invalid address.');
  }
  return (
    invite: PairInvite(
      sid: sid,
      token: token,
      exp: exp,
      hosts: hosts,
      fp: fp,
      relay: relay?.replaceFirst(RegExp(r'/+$'), ''),
      brokers: brokers,
    ),
    error: null,
  );
}

String? validatePairInvite(PairInvite invite, int nowMs) {
  if (nowMs >= invite.exp) return 'This invite has expired. Start a new one on the other device.';
  if (invite.exp - nowMs > kInviteTtlMs + 5000) return 'This invite has an invalid expiry.';
  return null;
}

Future<String> keyFingerprint(String publicKey) async => sha256HexText(publicKey).substring(0, 32);
