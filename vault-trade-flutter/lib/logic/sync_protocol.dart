// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:convert';
import 'dart:typed_data';

import '../models/models.dart';
import 'defaults.dart';
import 'normalizers.dart';
import 'reminders.dart';
import 'sync_crypto.dart';

const String kSyncFormat = 'vault-trade.sync';
const int kSyncVersion = 1;
const List<String> kSyncDocs = ['journal', 'strategies', 'watchlist', 'settings'];
const Map<String, int> kSyncDocLimits = {
  'journal': 32 * 1024 * 1024,
  'strategies': 16 * 1024 * 1024,
  'watchlist': 16 * 1024 * 1024,
  'settings': 64 * 1024,
};
const int kSyncEnvelopeBytes = 1024 * 1024;
const int kSyncMediaCount = 5000;
const int kSyncMediaTotal = 512 * 1024 * 1024;

// ----------------------------------------------------------------- manifest

class SyncDocEntry {
  const SyncDocEntry({required this.sha256, required this.bytes});
  final String sha256;
  final int bytes;
  Map<String, dynamic> toJson() => {'sha256': sha256, 'bytes': bytes};
}

class SyncMediaEntry {
  const SyncMediaEntry({required this.name, required this.sha256, required this.bytes});
  final String name;
  final String sha256;
  final int bytes;
  Map<String, dynamic> toJson() => {'name': name, 'sha256': sha256, 'bytes': bytes};
}

class SyncManifest {
  const SyncManifest({
    required this.device,
    required this.generatedAt,
    required this.docs,
    required this.media,
  });
  final DeviceInfo device;
  final String generatedAt;
  final Map<String, SyncDocEntry> docs;
  final List<SyncMediaEntry> media;

  Map<String, dynamic> toJson() => {
        'format': kSyncFormat,
        'version': kSyncVersion,
        'device': device.toJson(),
        'generatedAt': generatedAt,
        'docs': {for (final e in docs.entries) e.key: e.value.toJson()},
        'media': [for (final m in media) m.toJson()],
      };
}

class SyncSnapshot {
  const SyncSnapshot({
    required this.docs,
    required this.media,
    required this.journalUpdatedAt,
    required this.settings,
  });
  final Map<String, Uint8List> docs;
  final Map<String, ({Uint8List bytes, String sha256})> media;
  final String journalUpdatedAt;
  final Settings settings;
}

final RegExp _mediaNameRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,119}\.(?:png|jpe?g|webp)$', caseSensitive: false);

bool isSafeSyncMediaName(Object? name) =>
    name is String && name.length <= 128 && _mediaNameRe.hasMatch(name) && !name.contains('..') && !name.contains('/') && !name.contains('\\');

DeviceInfo? sanitizeDevice(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final nameRaw = raw['name'];
  final platformRaw = raw['platform'];
  if (id is! String || !RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(id)) return null;
  if (nameRaw is! String) return null;
  final name = nameRaw.replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), '').trim();
  if (name.isEmpty) return null;
  final platform = platformRaw is String ? platformRaw.replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'), '').trim() : '';
  if (platform.isEmpty) return null;
  return DeviceInfo(id: id, name: name.length > 64 ? name.substring(0, 64) : name, platform: platform.length > 32 ? platform.substring(0, 32) : platform);
}

Uint8List _encodeJson(Object? value) => Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(value)));

/// Converts local URLs to relative `screenshots/<name>` paths and collects the
/// referenced media once. Mirrors the desktop buildSyncSnapshot.
Future<SyncSnapshot> buildSyncSnapshot({
  required JournalData journal,
  required Settings settings,
  required List<Strategy> strategies,
  required List<WatchItem> watchlist,
  required Future<Uint8List?> Function(String url) readScreenshot,
  required String Function(String ext) newName,
  DateTime? now,
}) async {
  final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
  final rawMedia = <String, Uint8List>{};
  final urlToRef = <String, String>{};

  Future<String?> relativeFor(String url) async {
    if (url.isEmpty) return null;
    final known = urlToRef[url];
    if (known != null) return known;
    String? name;
    if (url.startsWith('vt-media://screenshots/')) {
      name = url.substring('vt-media://screenshots/'.length);
    } else if (url.startsWith('screenshots/')) {
      name = url.substring('screenshots/'.length);
    } else if (url.startsWith('data:image/')) {
      final match = RegExp(r'^data:image/(png|jpeg|jpg|webp);base64,').firstMatch(url);
      if (match != null) {
        final ext = match.group(1) == 'jpeg' ? 'jpg' : match.group(1)!;
        name = newName(ext);
      }
    }
    if (name == null || !isSafeSyncMediaName(name)) return null;
    if (!rawMedia.containsKey(name) && rawMedia.length < kSyncMediaCount) {
      final bytes = await readScreenshot(url);
      if (bytes != null && bytes.isNotEmpty && bytes.length <= kMediaLimit) rawMedia[name] = bytes;
    }
    if (!rawMedia.containsKey(name)) return null;
    final ref = 'screenshots/$name';
    urlToRef[url] = ref;
    return ref;
  }

  final outTrades = <Trade>[];
  for (final trade in journal.trades) {
    final shots = <String>[];
    for (final url in trade.screenshots ?? const <String>[]) {
      final rel = await relativeFor(url);
      if (rel != null) shots.add(rel);
    }
    outTrades.add(trade.withScreenshots(shots));
  }
  final outStrategies = <Strategy>[];
  for (final s in strategies) {
    final shots = <StrategyScreenshot>[];
    for (final shot in s.screenshots) {
      if (shot.url.isEmpty) {
        shots.add(shot);
      } else {
        shots.add(StrategyScreenshot(url: await relativeFor(shot.url) ?? '', caption: shot.caption));
      }
    }
    outStrategies.add(Strategy(
      id: s.id,
      name: s.name,
      thesis: s.thesis,
      profile: s.profile,
      checklist: s.checklist,
      entry: s.entry,
      exit: s.exit,
      risk: s.risk,
      manage: s.manage,
      nogo: s.nogo,
      mind: s.mind,
      review: s.review,
      screenshots: shots,
    ));
  }
  final outWatch = <WatchItem>[];
  for (final item in watchlist) {
    final shots = <String>[];
    for (final url in item.screenshots) {
      final rel = await relativeFor(url);
      if (rel != null) shots.add(rel);
    }
    outWatch.add(item.copyWith(screenshots: shots));
  }

  final docs = <String, Uint8List>{
    'journal': _encodeJson({
      'format': kVaultJournalFormat,
      'version': 1,
      'exportedAt': iso,
      'updatedAt': journal.updatedAt,
      'trades': [for (final t in outTrades) t.toJson()],
    }),
    'strategies': _encodeJson([for (final s in outStrategies) s.toJson()]),
    'watchlist': _encodeJson([for (final w in outWatch) w.toJson()]),
    'settings': _encodeJson(settings.toJson()),
  };
  final media = <String, ({Uint8List bytes, String sha256})>{};
  var total = 0;
  final names = rawMedia.keys.toList()..sort();
  for (final name in names) {
    final bytes = rawMedia[name]!;
    total += bytes.length;
    if (total > kSyncMediaTotal) continue;
    media[name] = (bytes: bytes, sha256: sha256Hex(bytes));
  }
  return SyncSnapshot(docs: docs, media: media, journalUpdatedAt: journal.updatedAt, settings: settings);
}

const String kVaultJournalFormat = 'vault-trade.journal.folder';

SyncManifest buildManifest(SyncSnapshot snapshot, DeviceInfo device, {required bool syncSettings, DateTime? now}) {
  final docs = <String, SyncDocEntry>{};
  for (final name in kSyncDocs) {
    if (name == 'settings' && !syncSettings) continue;
    final bytes = snapshot.docs[name]!;
    docs[name] = SyncDocEntry(sha256: sha256Hex(bytes), bytes: bytes.length);
  }
  final media = [
    for (final e in snapshot.media.entries) SyncMediaEntry(name: e.key, sha256: e.value.sha256, bytes: e.value.bytes.length),
  ]..sort((a, b) => a.name.compareTo(b.name));
  return SyncManifest(
    device: device,
    generatedAt: (now ?? DateTime.now()).toUtc().toIso8601String(),
    docs: docs,
    media: media,
  );
}

final RegExp _shaRe = RegExp(r'^[a-f0-9]{64}$', caseSensitive: false);

({SyncManifest? manifest, String? error}) validateManifest(Object? raw) {
  if (raw is! Map) return (manifest: null, error: 'Invalid sync manifest.');
  if (raw['format'] != kSyncFormat) return (manifest: null, error: 'Not a Vault Trade sync manifest.');
  if (raw['version'] != kSyncVersion) return (manifest: null, error: 'This sync uses an unsupported version.');
  final device = sanitizeDevice(raw['device']);
  if (device == null) return (manifest: null, error: 'The other device sent invalid device details.');
  final docsRaw = raw['docs'];
  if (docsRaw is! Map) return (manifest: null, error: 'The sync manifest has no documents.');
  final docs = <String, SyncDocEntry>{};
  for (final name in kSyncDocs) {
    final entry = docsRaw[name];
    if (entry == null) continue;
    if (entry is! Map) return (manifest: null, error: 'The sync manifest has an invalid document entry.');
    final sha = entry['sha256'];
    final bytes = entry['bytes'];
    if (sha is! String || !_shaRe.hasMatch(sha)) return (manifest: null, error: 'The sync manifest has an invalid document hash.');
    if (bytes is! int || bytes < 0 || bytes > kSyncDocLimits[name]!) {
      return (manifest: null, error: 'The sync manifest has an invalid document size.');
    }
    docs[name] = SyncDocEntry(sha256: sha.toLowerCase(), bytes: bytes);
  }
  if (!docs.containsKey('journal') || !docs.containsKey('strategies') || !docs.containsKey('watchlist')) {
    return (manifest: null, error: 'The sync manifest is missing vault documents.');
  }
  final mediaRaw = raw['media'];
  if (mediaRaw is! List || mediaRaw.length > kSyncMediaCount) {
    return (manifest: null, error: 'The sync manifest has too many screenshots.');
  }
  final media = <SyncMediaEntry>[];
  final seen = <String>{};
  var total = 0;
  for (final item in mediaRaw) {
    if (item is! Map) return (manifest: null, error: 'The sync manifest has an invalid screenshot entry.');
    final name = item['name'];
    final sha = item['sha256'];
    final bytes = item['bytes'];
    if (!isSafeSyncMediaName(name)) return (manifest: null, error: 'The sync manifest has an unsafe screenshot name.');
    if (!seen.add(name as String)) return (manifest: null, error: 'The sync manifest lists a screenshot twice.');
    if (sha is! String || !_shaRe.hasMatch(sha)) return (manifest: null, error: 'The sync manifest has an invalid screenshot hash.');
    if (bytes is! int || bytes <= 0 || bytes > kMediaLimit) return (manifest: null, error: 'The sync manifest has an invalid screenshot size.');
    total += bytes;
    if (total > kSyncMediaTotal) return (manifest: null, error: 'The other device has too many screenshots to sync.');
    media.add(SyncMediaEntry(name: name, sha256: sha.toLowerCase(), bytes: bytes));
  }
  return (
    manifest: SyncManifest(
      device: device,
      generatedAt: raw['generatedAt'] is String ? raw['generatedAt'] as String : DateTime.now().toUtc().toIso8601String(),
      docs: docs,
      media: media,
    ),
    error: null,
  );
}

class SyncDiff {
  const SyncDiff({required this.docsToPull, required this.docsToPush, required this.mediaToPull, required this.mediaToPush});
  final List<String> docsToPull;
  final List<String> docsToPush;
  final List<SyncMediaEntry> mediaToPull;
  final List<SyncMediaEntry> mediaToPush;
}

SyncDiff diffManifests(SyncManifest local, SyncManifest remote, bool syncSettings, String settingsMode) {
  const shared = ['journal', 'strategies', 'watchlist'];
  final docsToPull = shared.where((n) => remote.docs[n] != null && local.docs[n]?.sha256 != remote.docs[n]?.sha256).toList();
  final docsToPush = shared.where((n) => local.docs[n] != null && remote.docs[n]?.sha256 != local.docs[n]?.sha256).toList();
  if (syncSettings && settingsMode == 'push') {
    if (local.docs['settings'] != null && remote.docs['settings']?.sha256 != local.docs['settings']!.sha256) docsToPush.add('settings');
  } else if (syncSettings && settingsMode == 'pull') {
    if (remote.docs['settings'] != null && local.docs['settings']?.sha256 != remote.docs['settings']!.sha256) docsToPull.add('settings');
  }
  final localMedia = {for (final m in local.media) m.name: m.sha256};
  final remoteMedia = {for (final m in remote.media) m.name: m.sha256};
  return SyncDiff(
    docsToPull: docsToPull,
    docsToPush: docsToPush,
    mediaToPull: remote.media.where((m) => localMedia[m.name] != m.sha256).toList(),
    mediaToPush: local.media.where((m) => remoteMedia[m.name] != m.sha256).toList(),
  );
}

int chunkCount(int bytes) => bytes <= 0 ? 0 : (bytes / kChunkBytes).ceil();

// ------------------------------------------------------------------ envelopes

class SyncEnvelope {
  const SyncEnvelope({required this.sid, required this.seq, required this.kind, required this.iv, required this.ct});
  final String sid;
  final int seq;
  final String kind; // t | s
  final String iv;
  final String ct;

  Map<String, dynamic> toJson() => {'v': 1, 'sid': sid, 'seq': seq, 'k': kind, 'iv': iv, 'ct': ct};

  static SyncEnvelope? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final sid = raw['sid'];
    final seq = raw['seq'];
    final k = raw['k'];
    final iv = raw['iv'];
    final ct = raw['ct'];
    if (raw['v'] != 1) return null;
    if (sid is! String || sid.length < 16 || sid.length > 64) return null;
    if (seq is! int || seq < 1) return null;
    if (k != 't' && k != 's') return null;
    if (iv is! String || iv.length < 16 || iv.length > 32 || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(iv)) return null;
    if (ct is! String || ct.length < 16 || ct.length > kSyncEnvelopeBytes || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(ct)) return null;
    return SyncEnvelope(sid: sid, seq: seq, kind: k, iv: iv, ct: ct);
  }
}

class EnvelopeCipher {
  EnvelopeCipher(this.sid, this.key);
  final String sid;
  final SyncKey key;
  int _seq = 0;
  int _lastPeerSeq = 0;

  Future<SyncEnvelope> seal(String kind, Object? payload) async {
    _seq++;
    final box = await sealJson(key, payload, '$sid|$_seq|$kind');
    return SyncEnvelope(sid: sid, seq: _seq, kind: kind, iv: box.iv, ct: box.ct);
  }

  Future<Map<String, dynamic>> open(Object? raw, String expectKind) async {
    final env = SyncEnvelope.fromJson(raw);
    if (env == null || env.sid != sid || env.kind != expectKind) {
      throw StateError('The sync message is not valid for this session.');
    }
    if (env.seq <= _lastPeerSeq) throw StateError('A repeated sync message was rejected.');
    if (env.seq > _lastPeerSeq + 100000) throw StateError('The sync message sequence is invalid.');
    final decoded = await openJson(key, SealedBox(iv: env.iv, ct: env.ct), '$sid|${env.seq}|${env.kind}');
    if (decoded is! Map) throw StateError('The sync message is not valid for this session.');
    _lastPeerSeq = env.seq;
    return Map<String, dynamic>.from(decoded);
  }
}

abstract class SyncChannel {
  Future<Map<String, dynamic>> call(String kind, String type, [Map<String, dynamic> payload = const {}]);
}

class SyncRpcError implements Exception {
  SyncRpcError(this.message);
  final String message;
  @override
  String toString() => message;
}

Map<String, dynamic> _asRecord(Object? raw, String fallback) {
  if (raw is! Map) throw SyncRpcError(fallback);
  return Map<String, dynamic>.from(raw);
}

Uint8List _base64Field(Object? raw, String label) {
  if (raw is! String) throw SyncRpcError('Invalid $label.');
  try {
    return Uint8List.fromList(base64Decode(raw));
  } catch (_) {
    throw SyncRpcError('Invalid $label.');
  }
}

// ------------------------------------------------------------- doc validation

({bool ok, String? error}) validateSyncDoc(String name, Uint8List bytes) {
  if (bytes.length > kSyncDocLimits[name]!) return (ok: false, error: '$name.json is too large.');
  try {
    final doc = jsonDecode(utf8.decode(bytes));
    switch (name) {
      case 'journal':
        if (doc is! Map || doc['trades'] is! List) return (ok: false, error: 'journal.json has no readable trades.');
      case 'strategies':
        if (doc is! List && !(doc is Map && doc['strategies'] is List)) return (ok: false, error: 'strategies.json is not readable.');
      case 'watchlist':
        if (doc is! List && !(doc is Map && (doc['items'] is List || doc['watchlist'] is List))) {
          return (ok: false, error: 'watchlist.json is not readable.');
        }
      case 'settings':
        if (safeSettings(doc) == null) return (ok: false, error: 'settings.json has invalid settings.');
    }
    return (ok: true, error: null);
  } catch (_) {
    return (ok: false, error: '$name.json is not readable JSON.');
  }
}

// ------------------------------------------------------------- initiator flow

class SyncApplied {
  const SyncApplied({this.trades = 0, this.strategies = 0, this.watchlist = 0, this.screenshots = 0, this.settingsApplied = false});
  final int trades;
  final int strategies;
  final int watchlist;
  final int screenshots;
  final bool settingsApplied;
  Map<String, dynamic> toJson() => {
        'trades': trades,
        'strategies': strategies,
        'watchlist': watchlist,
        'screenshots': screenshots,
        'settingsApplied': settingsApplied,
      };
}

class SyncResultSummary {
  const SyncResultSummary({
    required this.peerName,
    this.receivedTrades = 0,
    this.receivedStrategies = 0,
    this.receivedWatchlist = 0,
    this.receivedScreenshots = 0,
    this.sentTrades = 0,
    this.sentStrategies = 0,
    this.sentWatchlist = 0,
    this.sentScreenshots = 0,
    this.settingsApplied = false,
  });
  final String peerName;
  final int receivedTrades;
  final int receivedStrategies;
  final int receivedWatchlist;
  final int receivedScreenshots;
  final int sentTrades;
  final int sentStrategies;
  final int sentWatchlist;
  final int sentScreenshots;
  final bool settingsApplied;
}

class SyncProgress {
  const SyncProgress({required this.label, required this.done, required this.total, required this.bytesDone, required this.bytesTotal});
  final String label;
  final int done;
  final int total;
  final int bytesDone;
  final int bytesTotal;
  double get fraction => bytesTotal > 0 ? (bytesDone / bytesTotal).clamp(0.0, 1.0) : (total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0);
}

class SyncApplyInput {
  const SyncApplyInput({required this.docs, required this.media, required this.remoteManifest, this.choices = const {}});
  final Map<String, Uint8List> docs;
  final Map<String, Uint8List> media;
  final SyncManifest remoteManifest;

  /// Per-section conflict choice from the local device's point of view:
  /// `'local'` keeps this device's version, `'remote'` uses the incoming one.
  /// Sections left out keep the legacy merge rules.
  final Map<String, String> choices;
}

/// A section that has entries on both devices and different contents.
class SyncConflict {
  const SyncConflict({required this.section, required this.label, required this.localCount, required this.remoteCount});
  final String section; // journal | strategies | watchlist
  final String label;
  final int localCount;
  final int remoteCount;
}

/// Asks the user which side to keep for each conflicted section. Return
/// `'local'` or `'remote'` per section; `{'abort': '1'}` cancels the sync.
typedef SyncConflictResolver = Future<Map<String, String>> Function(List<SyncConflict> conflicts, String peerName);

/// Number of entries in a synced section document, used to tell a normal
/// transfer (one side empty) from a real conflict (both sides have data).
int countSyncDoc(String name, Uint8List? bytes) {
  if (bytes == null) return 0;
  try {
    final doc = jsonDecode(utf8.decode(bytes));
    if (name == 'journal') {
      if (doc is! Map || doc['trades'] is! List) return 0;
      return (doc['trades'] as List).length;
    }
    if (name == 'strategies') {
      if (doc is List) return doc.length;
      if (doc is Map && doc['strategies'] is List) return (doc['strategies'] as List).length;
      return 0;
    }
    if (name == 'watchlist') {
      if (doc is List) return doc.length;
      if (doc is Map) {
        if (doc['items'] is List) return (doc['items'] as List).length;
        if (doc['watchlist'] is List) return (doc['watchlist'] as List).length;
      }
      return 0;
    }
  } catch (_) {}
  return 0;
}

/// Canonical text for a section's rows with volatile metadata removed, so two
/// devices holding the same data do not get a conflict prompt just because
/// their journal updatedAt or exportedAt timestamps differ.
String syncSectionContentKey(String name, Uint8List? bytes) {
  if (bytes == null) return '';
  try {
    final doc = jsonDecode(utf8.decode(bytes));
    if (name == 'journal') {
      if (doc is! Map || doc['trades'] is! List) return '';
      final rows = <String>[];
      for (final entry in doc['trades'] as List) {
        final trade = normalizeTrade(entry);
        if (trade != null) rows.add(jsonEncode(trade.toJson()));
      }
      rows.sort();
      return rows.join('\n');
    }
    if (name == 'strategies') {
      final rows = [for (final s in normalizeStrategies(doc)) '${s.id}\u0000${jsonEncode(s.toJson())}']..sort();
      return rows.join('\n');
    }
    if (name == 'watchlist') {
      final rows = [for (final w in normalizeWatchlist(doc)) '${w.id}\u0000${jsonEncode(w.toJson())}']..sort();
      return rows.join('\n');
    }
  } catch (_) {}
  return '';
}

Future<SyncResultSummary> runInitiator({
  required SyncChannel channel,
  required String token,
  required String transcript,
  required DeviceInfo device,
  required String peerName,
  required bool syncSettings,
  required String settingsMode,
  required Future<({SyncSnapshot snapshot, SyncManifest manifest})> Function() buildLocal,
  required Future<SyncApplied> Function(SyncApplyInput input) applyIncoming,
  required void Function(SyncProgress) onProgress,
  SyncConflictResolver? resolveConflicts,
}) async {
  onProgress(const SyncProgress(label: 'Handshake', done: 0, total: 0, bytesDone: 0, bytesTotal: 0));
  final local = await buildLocal();
  final proof = tokenProofHex(token, transcript);
  final reply = _asRecord(
    await channel.call('s', 'manifest', {'manifest': local.manifest.toJson(), 'proof': proof, 'syncSettings': syncSettings}),
    'Pairing failed.',
  );
  if (reply['ok'] == false) throw SyncRpcError('${reply['error'] ?? 'Pairing failed.'}');
  if (!verifyTokenProofHex(token, transcript, reply['proof'])) {
    throw SyncRpcError('The other device could not prove it holds the pairing token.');
  }
  final validRemote = validateManifest(reply['manifest']);
  if (validRemote.manifest == null) throw SyncRpcError(validRemote.error ?? 'Invalid sync manifest.');
  final remote = validRemote.manifest!;
  if (remote.device.id == device.id) throw SyncRpcError('The other device has the same identity as this one.');

  final diff = diffManifests(local.manifest, remote, syncSettings, settingsMode);
  var bytesTotal = 0;
  for (final n in diff.docsToPull) {
    bytesTotal += remote.docs[n]?.bytes ?? 0;
  }
  for (final n in diff.docsToPush) {
    bytesTotal += local.snapshot.docs[n]?.length ?? 0;
  }
  for (final m in diff.mediaToPull) {
    bytesTotal += m.bytes;
  }
  for (final m in diff.mediaToPush) {
    bytesTotal += m.bytes;
  }
  final totalSteps = diff.docsToPull.length + diff.mediaToPull.length + diff.docsToPush.length + diff.mediaToPush.length;
  var done = 0;
  var bytesDone = 0;
  void report(String label) => onProgress(SyncProgress(label: label, done: done, total: totalSteps, bytesDone: bytesDone, bytesTotal: bytesTotal));

  Future<Uint8List> pullChunks(String type, String key, String value, int bytes, String sha, String label) async {
    final total = chunkCount(bytes);
    final out = Uint8List(bytes);
    var offset = 0;
    for (var index = 0; index < total; index++) {
      final reply = _asRecord(await channel.call('s', type, {key: value, 'index': index}), 'Transfer failed.');
      if (reply['ok'] == false) throw SyncRpcError('${reply['error'] ?? 'Transfer failed.'}');
      final chunk = _base64Field(reply['data'], '$label chunk');
      final expected = bytes - offset > kChunkBytes ? kChunkBytes : bytes - offset;
      if (chunk.length != expected) throw SyncRpcError('$label chunk has the wrong size.');
      out.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
      bytesDone += chunk.length;
      report(label);
    }
    if (offset != bytes) throw SyncRpcError('$label is incomplete.');
    if (sha256Hex(out) != sha) throw SyncRpcError('$label failed the SHA-256 check.');
    return out;
  }

  Future<void> pushChunks(String type, String key, String value, Uint8List bytes, String sha, String label) async {
    final total = chunkCount(bytes.length);
    for (var index = 0; index < total; index++) {
      final start = index * kChunkBytes;
      final end = start + kChunkBytes > bytes.length ? bytes.length : start + kChunkBytes;
      final chunk = bytes.sublist(start, end);
      final reply = _asRecord(
        await channel.call('s', type, {
          key: value,
          'sha256': sha,
          'bytes': bytes.length,
          'index': index,
          'total': total,
          'data': base64Encode(chunk),
        }),
        'Transfer failed.',
      );
      if (reply['ok'] == false) throw SyncRpcError('${reply['error'] ?? 'Transfer failed.'}');
      bytesDone += chunk.length;
      report(label);
    }
  }

  final docsIn = <String, Uint8List>{};
  for (final name in diff.docsToPull) {
    final entry = remote.docs[name]!;
    final bytes = await pullChunks('get-doc-chunk', 'doc', name, entry.bytes, entry.sha256, 'Receiving $name.json');
    final check = validateSyncDoc(name, bytes);
    if (!check.ok) throw SyncRpcError(check.error!);
    docsIn[name] = bytes;
    done++;
    report('Receiving $name.json');
  }

  // Data that exists on only one device is never a conflict: the merge adds
  // it automatically. A section is a conflict only when both sides hold rows
  // and the documents differ, so the initiator asks which side to keep.
  const sectionLabels = {'journal': 'Journal', 'strategies': 'Playbook', 'watchlist': 'Watchlist'};
  final conflicts = <SyncConflict>[];
  for (final name in sectionLabels.keys) {
    if (local.manifest.docs[name]?.sha256 == remote.docs[name]?.sha256) continue;
    final localBytes = local.snapshot.docs[name];
    final remoteBytes = docsIn[name];
    if (localBytes == null || remoteBytes == null) continue;
    final localCount = countSyncDoc(name, localBytes);
    final remoteCount = countSyncDoc(name, remoteBytes);
    if (localCount == 0 || remoteCount == 0) continue;
    // Same rows on both sides is not a conflict even when the document
    // hashes differ because of a timestamp.
    if (syncSectionContentKey(name, localBytes) == syncSectionContentKey(name, remoteBytes)) continue;
    conflicts.add(SyncConflict(section: name, label: sectionLabels[name]!, localCount: localCount, remoteCount: remoteCount));
  }
  var choices = const <String, String>{};
  if (conflicts.isNotEmpty && resolveConflicts != null) {
    report('Waiting for your choice');
    final resolved = await resolveConflicts(conflicts, remote.device.name);
    if (resolved['abort'] == '1') throw SyncRpcError('Sync stopped.');
    final clean = <String, String>{};
    for (final conflict in conflicts) {
      final pick = resolved[conflict.section];
      if (pick == 'local' || pick == 'remote') clean[conflict.section] = pick!;
    }
    choices = clean;
  }

  final mediaIn = <String, Uint8List>{};
  for (final entry in diff.mediaToPull) {
    final bytes = await pullChunks('get-media-chunk', 'name', entry.name, entry.bytes, entry.sha256, 'Receiving screenshots');
    mediaIn[entry.name] = bytes;
    done++;
    report('Receiving screenshots');
  }
  for (final name in diff.docsToPush) {
    final bytes = local.snapshot.docs[name];
    final entry = local.manifest.docs[name];
    if (bytes == null || entry == null) continue;
    await pushChunks('put-doc-chunk', 'doc', name, bytes, entry.sha256, 'Sending $name.json');
    done++;
    report('Sending $name.json');
  }
  for (final entry in diff.mediaToPush) {
    final media = local.snapshot.media[entry.name];
    if (media == null) throw SyncRpcError('The local screenshot ${entry.name} disappeared during the transfer.');
    await pushChunks('put-media-chunk', 'name', entry.name, media.bytes, entry.sha256, 'Sending screenshots');
    done++;
    report('Sending screenshots');
  }
  report('Applying changes');
  final commitReply = _asRecord(
    await channel.call('s', 'commit', {'pulledDocs': diff.docsToPull, 'pulledMedia': diff.mediaToPull.length, 'choices': choices}),
    'The other device could not save the sync.',
  );
  if (commitReply['ok'] == false) throw SyncRpcError('${commitReply['error'] ?? 'The other device could not save the sync.'}');
  final remoteCounts = _asRecord(commitReply['received'], 'The other device sent an invalid reply.');
  final applied = await applyIncoming(SyncApplyInput(docs: docsIn, media: mediaIn, remoteManifest: remote, choices: choices));
  try {
    await channel.call('s', 'finalize', {
      'sent': {'trades': applied.trades, 'strategies': applied.strategies, 'watchlist': applied.watchlist, 'screenshots': applied.screenshots},
    });
  } catch (_) {
    // Data is committed on both sides; a lost summary must not undo it.
  }
  return SyncResultSummary(
    peerName: peerName,
    receivedTrades: applied.trades,
    receivedStrategies: applied.strategies,
    receivedWatchlist: applied.watchlist,
    receivedScreenshots: applied.screenshots,
    sentTrades: (remoteCounts['trades'] as num?)?.toInt() ?? 0,
    sentStrategies: (remoteCounts['strategies'] as num?)?.toInt() ?? 0,
    sentWatchlist: (remoteCounts['watchlist'] as num?)?.toInt() ?? 0,
    sentScreenshots: (remoteCounts['screenshots'] as num?)?.toInt() ?? 0,
    settingsApplied: applied.settingsApplied || commitReply['settingsApplied'] == true,
  );
}

// ------------------------------------------------------------------ responder

class SyncResponder {
  SyncResponder({
    required this.device,
    required this.token,
    required this.transcript,
    required this.buildLocal,
    required this.commit,
    this.onProgress,
    this.onFinalize,
    this.onAbort,
  });

  final DeviceInfo device;
  final String token;
  final String transcript;
  final Future<({SyncSnapshot snapshot, SyncManifest manifest})> Function(bool syncSettings) buildLocal;
  final Future<SyncApplied> Function({
    required Map<String, Uint8List> docs,
    required Map<String, Uint8List> media,
    required SyncManifest remoteManifest,
    required bool syncSettings,
    Map<String, String> choices,
  }) commit;
  final void Function(SyncProgress)? onProgress;
  final void Function({required int trades, required int strategies, required int watchlist, required int screenshots})? onFinalize;
  final void Function()? onAbort;

  ({SyncSnapshot snapshot, SyncManifest manifest})? _local;
  bool _syncSettings = false;
  SyncManifest? _remote;
  final Map<String, Uint8List> _stagedDocs = {};
  final Map<String, Uint8List> _stagedMedia = {};
  final Map<String, _Upload> _uploads = {};
  bool _committed = false;
  bool _aborted = false;

  void reset() {
    _local = null;
    _syncSettings = false;
    _remote = null;
    _stagedDocs.clear();
    _stagedMedia.clear();
    _uploads.clear();
    _committed = false;
    _aborted = false;
  }

  Future<({SyncSnapshot snapshot, SyncManifest manifest})> _ensureLocal() async {
    _local ??= await buildLocal(_syncSettings);
    return _local!;
  }

  void _progress(String label, int done, int total, int bytesDone, int bytesTotal) =>
      onProgress?.call(SyncProgress(label: label, done: done, total: total, bytesDone: bytesDone, bytesTotal: bytesTotal));

  Future<Map<String, dynamic>> handle(Map<String, dynamic> payload) async {
    if (_aborted) throw SyncRpcError('This sync session was cancelled.');
    final type = payload['type'];
    if (type is! String) throw SyncRpcError('The sync request has no type.');
    switch (type) {
      case 'manifest':
        if (_remote != null) throw SyncRpcError('The manifest was already exchanged.');
        if (!verifyTokenProofHex(token, transcript, payload['proof'])) {
          throw SyncRpcError('The other device could not prove it holds the pairing token.');
        }
        final valid = validateManifest(payload['manifest']);
        if (valid.manifest == null) throw SyncRpcError(valid.error!);
        final remote = valid.manifest!;
        if (remote.device.id == device.id) throw SyncRpcError('The other device has the same identity as this one.');
        _syncSettings = payload['syncSettings'] == true;
        _remote = remote;
        final local = await _ensureLocal();
        return {'manifest': local.manifest.toJson(), 'proof': tokenProofHex(token, transcript)};
      case 'get-doc-chunk':
        final remote = _remote;
        if (remote == null) throw SyncRpcError('The manifest was not exchanged yet.');
        final doc = payload['doc'];
        if (doc is! String || !kSyncDocs.contains(doc)) throw SyncRpcError('That document cannot be requested.');
        if (doc == 'settings' && !_syncSettings) throw SyncRpcError('Settings were not enabled for this sync.');
        final index = payload['index'];
        if (index is! int || index < 0) throw SyncRpcError('Invalid chunk index.');
        final local = await _ensureLocal();
        final bytes = local.snapshot.docs[doc]!;
        final start = index * kChunkBytes;
        if (start >= bytes.length) throw SyncRpcError('Chunk index is out of range.');
        final end = start + kChunkBytes > bytes.length ? bytes.length : start + kChunkBytes;
        final entry = local.manifest.docs[doc];
        _progress('Sending $doc.json', index + 1, chunkCount(entry?.bytes ?? bytes.length), end, entry?.bytes ?? bytes.length);
        return {'ok': true, 'data': base64Encode(bytes.sublist(start, end))};
      case 'get-media-chunk':
        if (_remote == null) throw SyncRpcError('The manifest was not exchanged yet.');
        final name = payload['name'];
        final index = payload['index'];
        if (name is! String || index is! int || index < 0) throw SyncRpcError('Invalid chunk request.');
        final local = await _ensureLocal();
        final entry = local.manifest.media.where((m) => m.name == name).firstOrNull;
        final media = local.snapshot.media[name];
        if (entry == null || media == null) throw SyncRpcError('The requested screenshot is not available.');
        final start = index * kChunkBytes;
        if (start >= media.bytes.length) throw SyncRpcError('Chunk index is out of range.');
        final end = start + kChunkBytes > media.bytes.length ? media.bytes.length : start + kChunkBytes;
        _progress('Sending screenshots', index + 1, chunkCount(entry.bytes), end, entry.bytes);
        return {'ok': true, 'data': base64Encode(media.bytes.sublist(start, end))};
      case 'put-doc-chunk':
      case 'put-media-chunk':
        final remote = _remote;
        if (remote == null) throw SyncRpcError('The manifest was not exchanged yet.');
        if (_committed) throw SyncRpcError('The sync was already committed.');
        final isDoc = type == 'put-doc-chunk';
        final key = isDoc ? payload['doc'] : payload['name'];
        if (key is! String) throw SyncRpcError('Invalid upload target.');
        int expectedBytes;
        String expectedSha;
        if (isDoc) {
          if (!kSyncDocs.contains(key)) throw SyncRpcError('Unknown document.');
          if (key == 'settings' && !_syncSettings) throw SyncRpcError('Settings were not enabled for this sync.');
          final entry = remote.docs[key];
          if (entry == null) throw SyncRpcError('That document is not in the manifest.');
          expectedBytes = entry.bytes;
          expectedSha = entry.sha256;
        } else {
          final entry = remote.media.where((m) => m.name == key).firstOrNull;
          if (entry == null) throw SyncRpcError('That screenshot is not in the manifest.');
          expectedBytes = entry.bytes;
          expectedSha = entry.sha256;
        }
        if (payload['sha256'] != expectedSha || payload['bytes'] != expectedBytes) {
          throw SyncRpcError('The upload does not match the manifest.');
        }
        final total = chunkCount(expectedBytes);
        if (payload['total'] != total) throw SyncRpcError('Invalid chunk count.');
        final index = payload['index'];
        if (index is! int || index < 0 || index >= total) throw SyncRpcError('Invalid chunk index.');
        final chunk = _base64Field(payload['data'], 'chunk');
        final expectedChunk = (expectedBytes - index * kChunkBytes) > kChunkBytes ? kChunkBytes : expectedBytes - index * kChunkBytes;
        if (chunk.length != expectedChunk) throw SyncRpcError('The chunk has the wrong size.');
        final uploadKey = '${isDoc ? 'doc' : 'media'}:$key';
        final upload = _uploads.putIfAbsent(uploadKey, () => _Upload(expectedSha, expectedBytes, total));
        if (upload.sha256 != expectedSha || upload.bytes != expectedBytes || upload.total != total) {
          throw SyncRpcError('The upload does not match the manifest.');
        }
        if (upload.chunks[index] != null) throw SyncRpcError('That chunk was already received.');
        upload.chunks[index] = chunk;
        upload.received++;
        if (upload.received == total) {
          final out = Uint8List(expectedBytes);
          var offset = 0;
          for (final part in upload.chunks) {
            if (part == null) throw SyncRpcError('The upload is incomplete.');
            out.setRange(offset, offset + part.length, part);
            offset += part.length;
          }
          if (offset != expectedBytes) throw SyncRpcError('The upload is incomplete.');
          if (sha256Hex(out) != expectedSha) {
            _uploads.remove(uploadKey);
            throw SyncRpcError('The upload failed the SHA-256 check.');
          }
          if (isDoc) {
            final check = validateSyncDoc(key, out);
            if (!check.ok) {
              _uploads.remove(uploadKey);
              throw SyncRpcError(check.error!);
            }
            _stagedDocs[key] = out;
          } else {
            if (!isSafeSyncMediaName(key)) {
              _uploads.remove(uploadKey);
              throw SyncRpcError('The other device sent an unsafe screenshot name.');
            }
            _stagedMedia[key] = out;
          }
          _uploads.remove(uploadKey);
        }
        return {'ok': true};
      case 'commit':
        if (_committed) throw SyncRpcError('The sync was already committed.');
        final remote = _remote;
        if (remote == null) throw SyncRpcError('The manifest was not exchanged yet.');
        _committed = true;
        _progress('Applying changes', 1, 1, 1, 1);
        // Mirror the initiator's choice into this device's perspective: when
        // the initiator keeps its own copy, that copy is the incoming one here.
        final mirrored = <String, String>{};
        final rawChoices = payload['choices'];
        if (rawChoices is Map) {
          for (final section in const ['journal', 'strategies', 'watchlist']) {
            final pick = rawChoices[section];
            if (pick == 'local') mirrored[section] = 'remote';
            if (pick == 'remote') mirrored[section] = 'local';
          }
        }
        final applied = await commit(
          docs: Map.of(_stagedDocs),
          media: Map.of(_stagedMedia),
          remoteManifest: remote,
          syncSettings: _syncSettings,
          choices: mirrored,
        );
        return {'ok': true, 'received': applied.toJson(), 'settingsApplied': applied.settingsApplied};
      case 'finalize':
        final sent = payload['sent'];
        if (sent is Map) {
          onFinalize?.call(
            trades: (sent['trades'] as num?)?.toInt() ?? 0,
            strategies: (sent['strategies'] as num?)?.toInt() ?? 0,
            watchlist: (sent['watchlist'] as num?)?.toInt() ?? 0,
            screenshots: (sent['screenshots'] as num?)?.toInt() ?? 0,
          );
        }
        return {'ok': true};
      case 'abort':
        _aborted = true;
        _stagedDocs.clear();
        _stagedMedia.clear();
        _uploads.clear();
        onAbort?.call();
        return {'ok': true};
      default:
        throw SyncRpcError('Unknown sync request.');
    }
  }
}

class _Upload {
  _Upload(this.sha256, this.bytes, this.total);
  final String sha256;
  final int bytes;
  final int total;
  late final List<Uint8List?> chunks = List<Uint8List?>.filled(total, null);
  int received = 0;
}

// ------------------------------------------------------------------ merge

class SyncMergeOutcome {
  const SyncMergeOutcome({
    required this.journal,
    required this.strategies,
    required this.watchlist,
    required this.settings,
    required this.addedTrades,
    required this.updatedTrades,
    required this.addedStrategies,
    required this.addedWatchlist,
    required this.screenshots,
    this.updatedStrategies = 0,
    this.updatedWatchlist = 0,
  });
  final JournalData journal;
  final List<Strategy> strategies;
  final List<WatchItem> watchlist;
  final Settings settings;
  final int addedTrades;
  final int updatedTrades;
  final int addedStrategies;
  final int addedWatchlist;
  final int screenshots;
  final int updatedStrategies;
  final int updatedWatchlist;
}

/// Merges an incoming sync into the local vault. Rows that exist on only one
/// device are always added. When the same row exists on both sides with
/// different contents, [choices] decides the winner per section (`'local'` or
/// `'remote'`). Sections without a choice keep the legacy desktop rules:
/// trades follow the newer journal.updatedAt (tie -> lower device id), and
/// strategies and stocks keep the local copy.
SyncMergeOutcome mergeSyncVault({
  required JournalData localJournal,
  required Settings localSettings,
  required List<Strategy> localStrategies,
  required List<WatchItem> localWatchlist,
  required Map<String, Uint8List> incomingDocs,
  required Map<String, Uint8List> incomingMedia,
  required SyncManifest remoteManifest,
  required DeviceInfo localDevice,
  required String Function(String name) mediaUrl,
  Map<String, String> choices = const {},
}) {
  dynamic parse(String name) {
    final bytes = incomingDocs[name];
    if (bytes == null) return null;
    return jsonDecode(utf8.decode(bytes));
  }

  final incomingJournalDoc = parse('journal');
  JournalData? incomingJournal;
  var remoteUpdatedAt = '';
  if (incomingJournalDoc is Map && incomingJournalDoc['trades'] is List) {
    final trades = <Trade>[];
    for (final entry in incomingJournalDoc['trades'] as List) {
      final t = normalizeTrade(entry);
      if (t != null) trades.add(t);
    }
    remoteUpdatedAt = incomingJournalDoc['updatedAt'] is String ? incomingJournalDoc['updatedAt'] as String : '';
    incomingJournal = JournalData(trades: trades, updatedAt: remoteUpdatedAt);
  }
  final incomingSettings = parse('settings') == null ? null : safeSettings(parse('settings'));
  final incomingStrategies = parse('strategies') == null ? <Strategy>[] : normalizeStrategies(parse('strategies'));
  final incomingWatch = parse('watchlist') == null ? <WatchItem>[] : normalizeWatchlist(parse('watchlist'));

  String? restoreRef(String ref) {
    if (ref.isEmpty) return null;
    if (ref.startsWith('data:')) return ref;
    final name = ref.startsWith('screenshots/') ? ref.substring('screenshots/'.length) : ref;
    if (!isSafeSyncMediaName(name)) return null;
    if (!incomingMedia.containsKey(name)) return null;
    return mediaUrl(name);
  }

  List<String> restoreShots(List<String> shots) => [for (final ref in shots) if (restoreRef(ref) != null) restoreRef(ref)!];

  final journalChoice = choices['journal'];
  final preferRemote = journalChoice == 'remote'
      ? true
      : (journalChoice == 'local'
          ? false
          : (remoteUpdatedAt.compareTo(localJournal.updatedAt) > 0 ||
              (remoteUpdatedAt == localJournal.updatedAt && remoteManifest.device.id.compareTo(localDevice.id) < 0)));
  final trades = [...localJournal.trades];
  final indexById = {for (var i = 0; i < trades.length; i++) trades[i].id: i};
  var addedTrades = 0;
  var updatedTrades = 0;
  for (final t in incomingJournal?.trades ?? const <Trade>[]) {
    final next = t.withScreenshots(restoreShots(t.screenshots ?? const []));
    final existing = indexById[t.id];
    if (existing == null) {
      indexById[t.id] = trades.length;
      trades.add(next);
      addedTrades++;
    } else if (preferRemote) {
      final current = trades[existing];
      if (jsonEncode(current.toJson()) != jsonEncode(next.toJson())) {
        trades[existing] = next;
        updatedTrades++;
      }
    }
  }
  trades.sort((a, b) => a.date.compareTo(b.date));

  Strategy restoreStrategy(Strategy s) => Strategy(
        id: s.id,
        name: s.name,
        thesis: s.thesis,
        profile: s.profile,
        checklist: s.checklist,
        entry: s.entry,
        exit: s.exit,
        risk: s.risk,
        manage: s.manage,
        nogo: s.nogo,
        mind: s.mind,
        review: s.review,
        screenshots: [
          for (final shot in s.screenshots)
            StrategyScreenshot(url: shot.url.isEmpty ? '' : (restoreRef(shot.url) ?? ''), caption: shot.caption),
        ],
      );

  final strategies = [...localStrategies];
  final strategyIndex = {for (var i = 0; i < strategies.length; i++) strategies[i].id: i};
  final preferIncomingStrategy = choices['strategies'] == 'remote';
  var addedStrategies = 0;
  var updatedStrategies = 0;
  for (final s in incomingStrategies) {
    final next = restoreStrategy(s);
    final existing = strategyIndex[s.id];
    if (existing == null) {
      strategyIndex[s.id] = strategies.length;
      strategies.add(next);
      addedStrategies++;
    } else if (preferIncomingStrategy) {
      if (jsonEncode(strategies[existing].toJson()) != jsonEncode(next.toJson())) {
        strategies[existing] = next;
        updatedStrategies++;
      }
    }
  }

  final watchlist = [...localWatchlist];
  final watchIndex = {for (var i = 0; i < watchlist.length; i++) watchlist[i].id: i};
  final preferIncomingWatch = choices['watchlist'] == 'remote';
  var addedWatch = 0;
  var updatedWatch = 0;
  for (final w in incomingWatch) {
    final next = w.copyWith(screenshots: restoreShots(w.screenshots));
    final existing = watchIndex[w.id];
    if (existing == null) {
      watchIndex[w.id] = watchlist.length;
      watchlist.add(next);
      addedWatch++;
    } else if (preferIncomingWatch) {
      if (jsonEncode(watchlist[existing].toJson()) != jsonEncode(next.toJson())) {
        watchlist[existing] = next;
        updatedWatch++;
      }
    } else {
      // Local row wins, except reminder fields: a reminder set on one device
      // is carried to the same stock on the other device.
      final current = watchlist[existing];
      final merged = mergeReminderFields(current, w);
      if (!identical(merged, current)) {
        watchlist[existing] = merged;
        updatedWatch++;
      }
    }
  }

  final changed = addedTrades + updatedTrades + addedStrategies + updatedStrategies + addedWatch + updatedWatch > 0;
  return SyncMergeOutcome(
    journal: JournalData(
      trades: trades,
      updatedAt: changed ? DateTime.now().toUtc().toIso8601String() : localJournal.updatedAt,
    ),
    strategies: strategies,
    watchlist: watchlist,
    settings: incomingSettings ?? localSettings,
    addedTrades: addedTrades,
    updatedTrades: updatedTrades,
    addedStrategies: addedStrategies,
    addedWatchlist: addedWatch,
    screenshots: incomingMedia.length,
    updatedStrategies: updatedStrategies,
    updatedWatchlist: updatedWatch,
  );
}

String plural(int count, String one, [String? many]) => '$count ${count == 1 ? one : (many ?? '${one}s')}';

String syncSummaryMessage(SyncResultSummary r) {
  final received = [
    if (r.receivedTrades > 0) plural(r.receivedTrades, 'trade'),
    if (r.receivedStrategies > 0) plural(r.receivedStrategies, 'strategy', 'strategies'),
    if (r.receivedWatchlist > 0) plural(r.receivedWatchlist, 'stock'),
    if (r.receivedScreenshots > 0) plural(r.receivedScreenshots, 'screenshot'),
  ].join(', ');
  final sent = [
    if (r.sentTrades > 0) plural(r.sentTrades, 'trade'),
    if (r.sentStrategies > 0) plural(r.sentStrategies, 'strategy', 'strategies'),
    if (r.sentWatchlist > 0) plural(r.sentWatchlist, 'stock'),
    if (r.sentScreenshots > 0) plural(r.sentScreenshots, 'screenshot'),
  ].join(', ');
  final parts = <String>[];
  if (received.isNotEmpty) parts.add('received $received');
  if (sent.isNotEmpty) parts.add('sent $sent');
  if (r.settingsApplied) parts.add('settings synced');
  if (parts.isEmpty) return 'Synced with ${r.peerName}. Both vaults were already up to date.';
  return 'Synced with ${r.peerName}: ${parts.join(' · ')}.';
}
