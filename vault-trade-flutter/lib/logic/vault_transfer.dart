// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../models/models.dart';
import 'defaults.dart';
import 'reminders.dart';
import 'normalizers.dart';

const String kVaultArchiveFormat = 'vault-trade.vault';
const int kVaultArchiveVersion = 1;
const String kFolderFormat = 'vault-trade.journal.folder';
const int kFolderVersion = 1;

final RegExp _safeMediaRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,119}\.(?:png|jpe?g|webp)$', caseSensitive: false);
final RegExp _vtMediaRe = RegExp(r'^vt-media://screenshots/([A-Za-z0-9._-]+\.(?:png|jpe?g|webp))$', caseSensitive: false);
final RegExp _dataUrlRe = RegExp(r'^data:image/(png|jpeg|jpg|webp);base64,([A-Za-z0-9+/=]+)$');

bool isSafeMediaName(String name) => _safeMediaRe.hasMatch(name) && !name.contains('..');

String _pretty(Object? value) => const JsonEncoder.withIndent('  ').convert(value);
Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

String backupFileName([DateTime? at]) {
  final when = at ?? DateTime.now();
  String p(int v) => v.toString().padLeft(2, '0');
  return 'Vault Trade Journal Backup ${when.year}-${p(when.month)}-${p(when.day)} ${p(when.hour)}${p(when.minute)}.zip';
}

/// Builds the complete vault backup: manifest + four documents + screenshots.
Future<List<ExportFile>> buildVaultBackup({
  required JournalData journal,
  required Settings settings,
  required List<Strategy> strategies,
  required List<WatchItem> watchlist,
  required Future<Uint8List?> Function(String url) readScreenshot,
  String appVersion = '',
  DateTime? now,
}) async {
  final exportedAt = (now ?? DateTime.now()).toUtc().toIso8601String();
  final media = <String, Uint8List>{};
  final urlToName = <String, String>{};
  final usedNames = <String>{};

  Future<String?> relativeFor(String url) async {
    if (url.isEmpty) return null;
    final known = urlToName[url];
    if (known != null) return 'screenshots/$known';
    String? name;
    final vt = _vtMediaRe.firstMatch(url);
    final data = _dataUrlRe.firstMatch(url);
    if (vt != null) {
      name = vt.group(1);
    } else if (data != null) {
      final ext = data.group(1) == 'jpeg' ? 'jpg' : data.group(1)!;
      name = '${uuidV4()}.$ext';
    } else if (url.startsWith('screenshots/')) {
      name = url.substring('screenshots/'.length);
    }
    if (name == null || !isSafeMediaName(name)) {
      return null;
    }
    if (!media.containsKey(name)) {
      final bytes = await readScreenshot(url);
      if (bytes == null || bytes.isEmpty || bytes.length > kMediaLimit) {
        return null;
      }
      media[name] = bytes;
    }
    usedNames.add(name);
    urlToName[url] = name;
    return 'screenshots/$name';
  }

  final outTrades = <Trade>[];
  for (final trade in journal.trades.take(kTradeLimit)) {
    final shots = <String>[];
    for (final url in trade.screenshots ?? const <String>[]) {
      final rel = await relativeFor(url);
      if (rel != null) shots.add(rel);
    }
    outTrades.add(trade.withScreenshots(shots));
  }
  final outStrategies = <Strategy>[];
  for (final s in strategies.take(kStrategyLimit)) {
    final shots = <StrategyScreenshot>[];
    for (final shot in s.screenshots) {
      if (shot.url.isEmpty) {
        shots.add(shot);
        continue;
      }
      final rel = await relativeFor(shot.url);
      shots.add(StrategyScreenshot(url: rel ?? '', caption: shot.caption));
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
  for (final item in watchlist.take(kWatchLimit)) {
    final shots = <String>[];
    for (final url in item.screenshots) {
      final rel = await relativeFor(url);
      if (rel != null) shots.add(rel);
    }
    outWatch.add(item.copyWith(screenshots: shots));
  }

  final journalDoc = {
    'format': kFolderFormat,
    'version': kFolderVersion,
    'exportedAt': exportedAt,
    'updatedAt': journal.updatedAt,
    'trades': [for (final t in outTrades) t.toJson()],
  };
  final payload = <ExportFile>[
    ExportFile(path: 'journal.json', bytes: _bytes(_pretty(journalDoc))),
    ExportFile(path: 'strategies.json', bytes: _bytes(_pretty([for (final s in outStrategies) s.toJson()]))),
    ExportFile(path: 'watchlist.json', bytes: _bytes(_pretty([for (final w in outWatch) w.toJson()]))),
    ExportFile(path: 'settings.json', bytes: _bytes(_pretty(settings.toJson()))),
    for (final name in usedNames.toList()..sort())
      if (media[name] != null) ExportFile(path: 'screenshots/$name', bytes: media[name]!),
  ];
  final manifest = {
    'format': kVaultArchiveFormat,
    'version': kVaultArchiveVersion,
    'exportedAt': exportedAt,
    if (appVersion.isNotEmpty) 'appVersion': appVersion,
    'counts': {
      'trades': outTrades.length,
      'strategies': outStrategies.length,
      'watchlist': outWatch.length,
      'screenshots': media.length,
    },
    'files': [
      for (final f in payload) {'path': f.path, 'bytes': f.bytes.length},
    ],
  };
  return [
    ExportFile(path: 'manifest.json', bytes: _bytes(_pretty(manifest))),
    ...payload,
  ];
}

Uint8List encodeZip(List<ExportFile> files) {
  final archive = Archive();
  for (final f in files) {
    archive.addFile(ArchiveFile(f.path, f.bytes.length, f.bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Map<String, Uint8List> decodeZip(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final out = <String, Uint8List>{};
  for (final file in archive) {
    if (!file.isFile) continue;
    final data = file.readBytes();
    if (data == null) continue;
    out[file.name.replaceAll('\\', '/')] = Uint8List.fromList(data);
  }
  return out;
}

/// Strips path prefixes and rejects unsafe entries. Returns null on traversal.
Map<String, Uint8List>? normalizeArchivePaths(Map<String, Uint8List> raw) {
  final entries = <String, Uint8List>{};
  for (final e in raw.entries) {
    var path = e.key.replaceAll('\\', '/');
    while (path.startsWith('./')) {
      path = path.substring(2);
    }
    if (path.isEmpty || path.endsWith('/') || path.startsWith('__MACOSX/') || path.endsWith('.DS_Store')) continue;
    if (path.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(path)) return null;
    final parts = path.split('/');
    if (parts.contains('..')) return null;
    entries[parts.where((p) => p.isNotEmpty && p != '.').join('/')] = e.value;
  }
  if (entries.isEmpty) return {};
  const known = ['manifest.json', 'journal.json', 'strategies.json', 'watchlist.json', 'settings.json'];
  final hasRoot = entries.keys.any(known.contains);
  if (!hasRoot) {
    final first = entries.keys.map((k) => k.split('/').first).toSet();
    if (first.length == 1 && entries.keys.every((k) => k.contains('/'))) {
      final prefix = '${first.first}/';
      return {
        for (final e in entries.entries)
          if (e.key.startsWith(prefix)) e.key.substring(prefix.length): e.value,
      };
    }
  }
  return entries;
}

class ParsedVault {
  const ParsedVault({
    required this.journal,
    this.settings,
    this.strategies,
    this.watchlist,
    required this.media,
    required this.hasManifest,
  });
  final JournalData journal;
  final Settings? settings;
  final List<Strategy>? strategies;
  final List<WatchItem>? watchlist;
  final Map<String, Uint8List> media;
  final bool hasManifest;
}

class VaultParseResult {
  const VaultParseResult.ok(this.vault) : error = null;
  const VaultParseResult.fail(this.error) : vault = null;
  final ParsedVault? vault;
  final String? error;
  bool get ok => error == null;
}

VaultParseResult parseVaultFiles(Map<String, Uint8List> raw) {
  final files = normalizeArchivePaths(raw);
  if (files == null) return const VaultParseResult.fail('That backup has an unsafe file path.');
  if (files.isEmpty) return const VaultParseResult.fail('That backup is empty.');

  dynamic readJson(String name) {
    final b = files[name];
    if (b == null) return null;
    return jsonDecode(utf8.decode(b));
  }

  try {
    final manifest = readJson('manifest.json');
    var hasManifest = false;
    if (manifest != null) {
      if (manifest is! Map || manifest['format'] != kVaultArchiveFormat) {
        return const VaultParseResult.fail('This ZIP is not a Vault Trade backup.');
      }
      final version = manifest['version'];
      if (version is! int) {
        return const VaultParseResult.fail('This backup format version is not supported.');
      }
      if (version > kVaultArchiveVersion) {
        return const VaultParseResult.fail('This backup was made by a newer version of Vault Trade Journal.');
      }
      if (version != kVaultArchiveVersion) {
        return const VaultParseResult.fail('This backup format version is not supported.');
      }
      hasManifest = true;
    }

    var journal = JournalData(trades: const [], updatedAt: DateTime.now().toUtc().toIso8601String());
    final hasJournal = files.containsKey('journal.json');
    if (hasJournal) {
      final doc = readJson('journal.json');
      if (doc is! Map) return const VaultParseResult.fail('journal.json has no readable trades.');
      dynamic source = doc['trades'];
      if (source == null && doc['journal'] is Map) source = (doc['journal'] as Map)['trades'];
      if (source is! List) return const VaultParseResult.fail('journal.json has no readable trades.');
      final trades = <Trade>[];
      for (final entry in source.take(kTradeLimit)) {
        final t = normalizeTrade(entry);
        if (t != null) trades.add(t);
      }
      journal = JournalData(
        trades: trades,
        updatedAt: doc['updatedAt'] is String && (doc['updatedAt'] as String).isNotEmpty
            ? doc['updatedAt'] as String
            : DateTime.now().toUtc().toIso8601String(),
      );
    }

    List<Strategy>? strategies;
    if (files.containsKey('strategies.json')) {
      final doc = readJson('strategies.json');
      if (doc is! List && !(doc is Map && doc['strategies'] is List)) {
        return const VaultParseResult.fail('strategies.json is not readable.');
      }
      strategies = normalizeStrategies(doc);
    }
    List<WatchItem>? watchlist;
    if (files.containsKey('watchlist.json')) {
      final doc = readJson('watchlist.json');
      final valid = doc is List || (doc is Map && (doc['items'] is List || doc['watchlist'] is List));
      if (!valid) return const VaultParseResult.fail('watchlist.json is not readable.');
      watchlist = normalizeWatchlist(doc);
    }
    if (!hasJournal && strategies == null && watchlist == null) {
      return const VaultParseResult.fail('This backup has no journal.json, strategies.json or watchlist.json.');
    }
    Settings? settings;
    if (files.containsKey('settings.json')) {
      settings = safeSettings(readJson('settings.json'));
    }

    final media = <String, Uint8List>{};
    var total = 0;
    for (final e in files.entries) {
      if (!e.key.startsWith('screenshots/')) continue;
      final name = e.key.substring('screenshots/'.length);
      if (!isSafeMediaName(name)) continue;
      if (e.value.isEmpty || e.value.length > kMediaLimit) continue;
      if (media.length >= 5000) break;
      total += e.value.length;
      if (total > 512 * 1024 * 1024) return const VaultParseResult.fail('The screenshots in this backup are too large to import.');
      media[name] = e.value;
    }
    return VaultParseResult.ok(ParsedVault(
      journal: journal,
      settings: settings,
      strategies: strategies,
      watchlist: watchlist,
      media: media,
      hasManifest: hasManifest,
    ));
  } catch (_) {
    return const VaultParseResult.fail('That backup file could not be read.');
  }
}

VaultParseResult parseVaultBytes(String filename, Uint8List bytes) {
  final lower = filename.toLowerCase();
  final isZip = lower.endsWith('.zip') || (bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4b && bytes[2] == 0x03 && bytes[3] == 0x04);
  if (isZip) {
    try {
      return parseVaultFiles(decodeZip(bytes));
    } catch (_) {
      return const VaultParseResult.fail('That zip file could not be read.');
    }
  }
  return parseVaultFiles({'journal.json': bytes});
}

class VaultMergeOutcome {
  const VaultMergeOutcome({
    required this.journal,
    required this.strategies,
    required this.watchlist,
    required this.settings,
    required this.addedTrades,
    required this.addedStrategies,
    required this.addedWatchlist,
    required this.skipped,
    required this.screenshots,
    required this.settingsRestored,
  });
  final JournalData journal;
  final List<Strategy> strategies;
  final List<WatchItem> watchlist;
  final Settings settings;
  final int addedTrades;
  final int addedStrategies;
  final int addedWatchlist;
  final int skipped;
  final int screenshots;
  final bool settingsRestored;
}

/// Merges a parsed backup into the local vault. Rows already here win.
/// Only added rows copy screenshots; duplicates are counted as skipped.
Future<VaultMergeOutcome> mergeVaultData({
  required JournalData localJournal,
  required Settings localSettings,
  required List<Strategy> localStrategies,
  required List<WatchItem> localWatchlist,
  required ParsedVault incoming,
  required Future<String?> Function(String filename, Uint8List bytes) storeMedia,
}) async {
  final existingTradeIds = localJournal.trades.map((t) => t.id).toSet();
  final existingStrategyIds = localStrategies.map((s) => s.id).toSet();
  final existingWatchIds = localWatchlist.map((w) => w.id).toSet();
  final copiedNames = <String, String?>{};
  var screenshotCount = 0;

  Future<String?> restoreShot(String ref) async {
    if (ref.isEmpty) return null;
    if (ref.startsWith('data:')) return ref;
    final name = ref.startsWith('screenshots/') ? ref.substring('screenshots/'.length) : ref;
    if (!isSafeMediaName(name)) return null;
    if (copiedNames.containsKey(name)) return copiedNames[name];
    final bytes = incoming.media[name];
    if (bytes == null) {
      copiedNames[name] = null;
      return null;
    }
    final url = await storeMedia(name, bytes);
    copiedNames[name] = url;
    if (url != null) screenshotCount++;
    return url;
  }

  var addedTrades = 0;
  var skipped = 0;
  final trades = [...localJournal.trades];
  for (final trade in incoming.journal.trades) {
    if (existingTradeIds.contains(trade.id)) {
      skipped++;
      continue;
    }
    existingTradeIds.add(trade.id);
    final shots = <String>[];
    for (final ref in trade.screenshots ?? const <String>[]) {
      final url = await restoreShot(ref);
      if (url != null) shots.add(url);
    }
    trades.add(trade.withScreenshots(shots));
    addedTrades++;
  }
  trades.sort((a, b) => a.date.compareTo(b.date));

  var addedStrategies = 0;
  final strategies = [...localStrategies];
  for (final strategy in incoming.strategies ?? const <Strategy>[]) {
    if (existingStrategyIds.contains(strategy.id)) {
      skipped++;
      continue;
    }
    existingStrategyIds.add(strategy.id);
    final shots = <StrategyScreenshot>[];
    for (final shot in strategy.screenshots) {
      if (shot.url.isEmpty) {
        shots.add(shot);
      } else {
        shots.add(StrategyScreenshot(url: await restoreShot(shot.url) ?? '', caption: shot.caption));
      }
    }
    strategies.add(Strategy(
      id: strategy.id,
      name: strategy.name,
      thesis: strategy.thesis,
      profile: strategy.profile,
      checklist: strategy.checklist,
      entry: strategy.entry,
      exit: strategy.exit,
      risk: strategy.risk,
      manage: strategy.manage,
      nogo: strategy.nogo,
      mind: strategy.mind,
      review: strategy.review,
      screenshots: shots,
    ));
    addedStrategies++;
  }

  var addedWatch = 0;
  final watchlist = [...localWatchlist];
  for (final item in incoming.watchlist ?? const <WatchItem>[]) {
    if (existingWatchIds.contains(item.id)) {
      // The local row keeps its fields, but a reminder that exists on only
      // one side (e.g. a time set on the phone) is filled in here too.
      final index = watchlist.indexWhere((w) => w.id == item.id);
      if (index >= 0) {
        final current = watchlist[index];
        final merged = mergeReminderFields(current, item);
        if (!identical(merged, current)) watchlist[index] = merged;
      }
      skipped++;
      continue;
    }
    existingWatchIds.add(item.id);
    final shots = <String>[];
    for (final ref in item.screenshots) {
      final url = await restoreShot(ref);
      if (url != null) shots.add(url);
    }
    watchlist.add(item.copyWith(screenshots: shots));
    addedWatch++;
  }

  final changed = addedTrades + addedStrategies + addedWatch > 0;
  return VaultMergeOutcome(
    journal: JournalData(
      trades: trades,
      updatedAt: changed ? DateTime.now().toUtc().toIso8601String() : localJournal.updatedAt,
    ),
    strategies: strategies,
    watchlist: watchlist,
    settings: incoming.settings ?? localSettings,
    addedTrades: addedTrades,
    addedStrategies: addedStrategies,
    addedWatchlist: addedWatch,
    skipped: skipped,
    screenshots: screenshotCount,
    settingsRestored: incoming.settings != null,
  );
}

String vaultBackupMessage(VaultMergeOutcome outcome) {
  final parts = <String>[];
  if (outcome.addedTrades > 0) parts.add('${outcome.addedTrades} trade${outcome.addedTrades == 1 ? '' : 's'}');
  if (outcome.addedStrategies > 0) parts.add('${outcome.addedStrategies} strateg${outcome.addedStrategies == 1 ? 'y' : 'ies'}');
  if (outcome.addedWatchlist > 0) parts.add('${outcome.addedWatchlist} stock${outcome.addedWatchlist == 1 ? '' : 's'}');
  if (outcome.screenshots > 0) parts.add('${outcome.screenshots} screenshot${outcome.screenshots == 1 ? '' : 's'}');
  if (parts.isEmpty) return outcome.skipped > 0 ? 'Everything in that backup is already here.' : 'The backup was empty.';
  final text = 'Imported ${parts.join(', ')}';
  return '$text${outcome.skipped > 0 ? ' · ${outcome.skipped} already here' : ''}${outcome.settingsRestored ? ' · settings restored' : ''}.';
}

String exportFileCountLabel(int trades, int strategies, int watchlist, int screenshots) =>
    '$trades trade${trades == 1 ? '' : 's'} · $strategies strateg${strategies == 1 ? 'y' : 'ies'} · $watchlist stock${watchlist == 1 ? '' : 's'} · $screenshots screenshot${screenshots == 1 ? '' : 's'}';
