// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart' as cg;

import '../models/models.dart';

const String kSyncUriPrefix = 'vaulttrade://pair';
const int kInviteTtlMs = 300000;
const int kChunkBytes = 64 * 1024;

final Random _secure = Random.secure();

String toBase64Url(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
String bytesToHex(List<int> bytes) => [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();
String utf8Text(List<int> bytes) => utf8.decode(bytes);
List<int> utf8Bytes(String text) => utf8.encode(text);

Uint8List randomBytes(int count) => Uint8List.fromList(List<int>.generate(count, (_) => _secure.nextInt(256)));
String randomToken([int bytes = 32]) => toBase64Url(randomBytes(bytes));
String randomId() => randomToken(16);

Uint8List? fromBase64Url(String text) {
  if (text.isEmpty || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(text)) return null;
  try {
    final padded = text.replaceAll('-', '+').replaceAll('_', '/') + '=' * ((4 - text.length % 4) % 4);
    return base64Decode(padded);
  } catch (_) {
    return null;
  }
}

bool isBase64Url(Object? text, [int minLength = 16, int maxLength = 128]) =>
    text is String && text.length >= minLength && text.length <= maxLength && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(text);

String sha256Hex(List<int> data) => bytesToHex(c.sha256.convert(data).bytes);
String sha256HexText(String text) => sha256Hex(utf8Bytes(text));

bool timingSafeHex(String a, String b) {
  if (a.length != b.length || a.isEmpty) return false;
  if (!RegExp(r'^[a-f0-9]+$', caseSensitive: false).hasMatch(a)) return false;
  if (!RegExp(r'^[a-f0-9]+$', caseSensitive: false).hasMatch(b)) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

String hmacHex(List<int> key, String message) =>
    bytesToHex(c.Hmac(c.sha256, key).convert(utf8Bytes(message)).bytes);

/// RFC 5869 HKDF-SHA256 with the desktop app's salt + info layout.
List<int> hkdfSha256({required List<int> material, required String salt, required String info, int length = 32}) {
  final prk = c.Hmac(c.sha256, utf8Bytes(salt)).convert(material).bytes;
  final out = <int>[];
  var previous = <int>[];
  var counter = 1;
  while (out.length < length) {
    final input = [...previous, ...utf8Bytes(info), counter];
    previous = c.Hmac(c.sha256, prk).convert(input).bytes;
    out.addAll(previous);
    counter++;
  }
  return out.sublist(0, length);
}

String tokenProofHex(String token, String transcript) => hmacHex(utf8Bytes(token), transcript);

bool verifyTokenProofHex(String token, String transcript, Object? proof) {
  if (proof is! String) return false;
  return timingSafeHex(tokenProofHex(token, transcript), proof);
}

// P-256 (secp256r1) ECDH in pure Dart. It produces the same uncompressed
// 65-byte public keys and 32-byte shared secrets as Node's
// crypto.createECDH('prime256v1'), so the phone interoperates with desktop.
final BigInt _p256P = BigInt.parse('ffffffff00000001000000000000000000000000ffffffffffffffffffffffff', radix: 16);
final BigInt _p256N = BigInt.parse('ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551', radix: 16);
final BigInt _p256B = BigInt.parse('5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b', radix: 16);
final BigInt _p256Gx = BigInt.parse('6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296', radix: 16);
final BigInt _p256Gy = BigInt.parse('4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5', radix: 16);

class _P256Point {
  const _P256Point(this.x, this.y, {this.infinity = false});
  final BigInt x;
  final BigInt y;
  final bool infinity;
}

final _P256Point _p256Infinity = _P256Point(BigInt.zero, BigInt.zero, infinity: true);

BigInt _p256Mod(BigInt value) {
  final r = value % _p256P;
  return r.isNegative ? r + _p256P : r;
}

_P256Point _p256Double(_P256Point p) {
  if (p.infinity || p.y == BigInt.zero) return _p256Infinity;
  final m = _p256Mod((BigInt.from(3) * p.x * p.x - BigInt.from(3)) * (BigInt.from(2) * p.y).modInverse(_p256P));
  final x = _p256Mod(m * m - BigInt.from(2) * p.x);
  final y = _p256Mod(m * (p.x - x) - p.y);
  return _P256Point(x, y);
}

_P256Point _p256Add(_P256Point a, _P256Point b) {
  if (a.infinity) return b;
  if (b.infinity) return a;
  if (a.x == b.x) {
    if ((a.y + b.y) % _p256P == BigInt.zero) return _p256Infinity;
    return _p256Double(a);
  }
  final m = _p256Mod((b.y - a.y) * (b.x - a.x).modInverse(_p256P));
  final x = _p256Mod(m * m - a.x - b.x);
  final y = _p256Mod(m * (a.x - x) - a.y);
  return _P256Point(x, y);
}

_P256Point _p256Multiply(BigInt scalar, _P256Point base) {
  var k = scalar;
  var result = _p256Infinity;
  var addend = base;
  while (k > BigInt.zero) {
    if (k.isOdd) result = _p256Add(result, addend);
    addend = _p256Double(addend);
    k = k >> 1;
  }
  return result;
}

Uint8List _p256Bytes32(BigInt value) {
  final out = Uint8List(32);
  var v = value;
  for (var i = 31; i >= 0; i--) {
    out[i] = (v & BigInt.from(0xff)).toInt();
    v = v >> 8;
  }
  return out;
}

BigInt _p256FromBytes(List<int> bytes) {
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  return value;
}

_P256Point? _p256Decode(String encoded) {
  final raw = fromBase64Url(encoded);
  if (raw == null || raw.length != 65 || raw[0] != 4) return null;
  final x = _p256FromBytes(raw.sublist(1, 33));
  final y = _p256FromBytes(raw.sublist(33, 65));
  if (x >= _p256P || y >= _p256P) return null;
  // y^2 = x^3 - 3x + b (mod p)
  final left = _p256Mod(y * y);
  final right = _p256Mod(x * x * x - BigInt.from(3) * x + _p256B);
  if (left != right) return null;
  return _P256Point(x, y);
}

class SyncKeyPair {
  const SyncKeyPair({required this.publicKey, required this.privateScalar});
  final String publicKey; // base64url of 65-byte uncompressed P-256 point
  final BigInt privateScalar;
}

Future<SyncKeyPair> generateKeyPair() async {
  final raw = _p256FromBytes(randomBytes(32));
  final d = (raw % (_p256N - BigInt.one)) + BigInt.one;
  final pub = _p256Multiply(d, _P256Point(_p256Gx, _p256Gy));
  final bytes = Uint8List(65)
    ..[0] = 4
    ..setRange(1, 33, _p256Bytes32(pub.x))
    ..setRange(33, 65, _p256Bytes32(pub.y));
  return SyncKeyPair(publicKey: toBase64Url(bytes), privateScalar: d);
}

bool isPublicKey(Object? value) {
  if (!isBase64Url(value, 80, 100)) return false;
  return _p256Decode(value as String) != null;
}

Future<List<int>> deriveSharedBits(SyncKeyPair ownKeyPair, String peerPublicKey) async {
  final remote = _p256Decode(peerPublicKey);
  if (remote == null) throw StateError('The other device sent an invalid key.');
  final shared = _p256Multiply(ownKeyPair.privateScalar, remote);
  if (shared.infinity) throw StateError('The other device sent an invalid key.');
  return _p256Bytes32(shared.x);
}

/// One session/transport key bundle (32 raw bytes used with AES-256-GCM).
class SyncKey {
  const SyncKey(this.bytes);
  final List<int> bytes;
  cg.SecretKey get secretKey => cg.SecretKey(bytes);
}

Future<SyncKey> deriveSessionKey(List<int> sharedBits, String sid, String transcript) async =>
    SyncKey(hkdfSha256(material: sharedBits, salt: sid, info: 'vaulttrade-sync-session-v1|$transcript'));

Future<SyncKey> deriveTokenKey(String token, String sid, String purpose) async =>
    SyncKey(hkdfSha256(material: utf8Bytes(token), salt: sid, info: 'vaulttrade-sync-$purpose-v1'));

final cg.AesGcm _aes = cg.AesGcm.with256bits();

class SealedBox {
  const SealedBox({required this.iv, required this.ct});
  final String iv;
  final String ct;
}

Future<SealedBox> sealJson(SyncKey key, Object? value, String aad) async {
  final iv = randomBytes(12);
  final box = await _aes.encrypt(utf8Bytes(jsonEncode(value)), secretKey: key.secretKey, nonce: iv, aad: utf8Bytes(aad));
  final combined = [...box.cipherText, ...box.mac.bytes];
  return SealedBox(iv: toBase64Url(iv), ct: toBase64Url(combined));
}

Future<dynamic> openJson(SyncKey key, SealedBox box, String aad) async {
  final iv = fromBase64Url(box.iv);
  final ct = fromBase64Url(box.ct);
  if (iv == null || iv.length != 12 || ct == null || ct.length < 16) {
    throw StateError('Malformed encrypted message.');
  }
  final cipher = ct.sublist(0, ct.length - 16);
  final mac = ct.sublist(ct.length - 16);
  final clear = await _aes.decrypt(
    cg.SecretBox(cipher, nonce: iv, mac: cg.Mac(mac)),
    secretKey: key.secretKey,
    aad: utf8Bytes(aad),
  );
  return jsonDecode(utf8Text(clear));
}

Future<String> safetyCode(String transcript) async {
  final digest = c.sha256.convert(utf8Bytes(transcript)).bytes;
  final value = ((digest[0] << 24) | (digest[1] << 16) | (digest[2] << 8) | digest[3]) & 0xffffffff;
  return (value % 1000000).toString().padLeft(6, '0');
}

String buildTranscript({
  required String sid,
  required DeviceInfo deviceA,
  required DeviceInfo deviceB,
  required String pubA,
  required String pubB,
  required int exp,
}) {
  final devices = [deviceA, deviceB]..sort((a, b) => a.id.compareTo(b.id));
  final pubs = [pubA, pubB]..sort();
  return [
    'vaulttrade-sync-v1',
    sid,
    '${devices[0].id}:${devices[1].id}',
    '${pubs[0]}:${pubs[1]}',
    '$exp',
  ].join('|');
}
