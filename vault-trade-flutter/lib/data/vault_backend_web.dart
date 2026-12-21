// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../app_info.dart';
import '../logic/defaults.dart';
import '../logic/normalizers.dart';
import '../logic/vault_transfer.dart';
import '../models/models.dart';
import 'vault_backend.dart';

VaultBackend createBackend() => WebVaultBackend();

/// Browser preview storage. Keeps the same documents in localStorage so the
/// phone UI can be reviewed at a phone viewport; the shipping app never uses it.
class WebVaultBackend implements VaultBackend {
  static const _journalKey = 'vault.journal';
  static const _settingsKey = 'vault.settings';
  static const _strategiesKey = 'vault.strategies';
  static const _watchlistKey = 'vault.watchlist';

  @override
  String get mode => 'preview';

  Future<dynamic> _readJson(String key) async {
    final raw = web.window.localStorage.getItem(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<BootstrapData> bootstrap() async {
    var journal = JournalData.empty();
    final rawJournal = await _readJson(_journalKey);
    if (rawJournal is Map) {
      if (rawJournal['trades'] is List) {
        journal = normalizeJournal(Map<String, dynamic>.from(rawJournal));
      } else if (rawJournal['journal'] is Map && (rawJournal['journal'] as Map)['trades'] is List) {
        journal = normalizeJournal(Map<String, dynamic>.from(rawJournal['journal'] as Map));
      }
    }
    final settings = safeSettings(await _readJson(_settingsKey)) ?? defaultSettings();
    final strategies = normalizeStrategies(await _readJson(_strategiesKey));
    final watchlist = normalizeWatchlist(await _readJson(_watchlistKey));
    return BootstrapData(
      mode: mode,
      appVersion: kAppVersion,
      dataDir: 'Browser preview storage',
      journal: journal,
      settings: settings,
      strategies: strategies,
      watchlist: watchlist,
      device: const DeviceInfo(id: 'preview_device_01', name: 'Browser preview', platform: 'Web'),
    );
  }

  @override
  Future<JournalData> saveJournal(JournalData journal) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final saved = JournalData(trades: journal.trades, updatedAt: now);
    final doc = {
      'format': kFolderFormat,
      'version': kFolderVersion,
      'exportedAt': now,
      'updatedAt': now,
      'trades': [for (final t in saved.trades) t.toJson()],
    };
    web.window.localStorage.setItem(_journalKey, jsonEncode(doc));
    return saved;
  }

  @override
  Future<Settings> saveSettings(Settings settings) async {
    web.window.localStorage.setItem(_settingsKey, jsonEncode(settings.toJson()));
    return settings;
  }

  @override
  Future<List<Strategy>> saveStrategies(List<Strategy> strategies) async {
    final clean = normalizeStrategies([for (final s in strategies) s.toJson()]);
    web.window.localStorage.setItem(_strategiesKey, jsonEncode([for (final s in clean) s.toJson()]));
    return clean;
  }

  @override
  Future<List<WatchItem>> saveWatchlist(List<WatchItem> watchlist) async {
    final clean = normalizeWatchlist([for (final w in watchlist) w.toJson()]);
    web.window.localStorage.setItem(_watchlistKey, jsonEncode([for (final w in clean) w.toJson()]));
    return clean;
  }

  @override
  Future<void> saveVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  }) async {
    await saveJournal(journal);
    await saveSettings(settings);
    await saveStrategies(strategies);
    await saveWatchlist(watchlist);
  }

  @override
  Future<void> deleteAllData() async {
    web.window.localStorage.removeItem(_journalKey);
    web.window.localStorage.removeItem(_settingsKey);
    web.window.localStorage.removeItem(_strategiesKey);
    web.window.localStorage.removeItem(_watchlistKey);
    await saveVault(
      journal: JournalData.empty(),
      settings: defaultSettings(),
      strategies: const [],
      watchlist: const [],
    );
  }

  String _mime(String ext) => ext == 'jpg' ? 'jpeg' : ext;

  @override
  Future<String?> saveScreenshot(ShotBytes shot) async {
    if (!const ['png', 'jpg', 'webp'].contains(shot.ext)) return null;
    if (shot.bytes.isEmpty || shot.bytes.length > kMediaLimit) return null;
    return 'data:image/${_mime(shot.ext)};base64,${base64Encode(shot.bytes)}';
  }

  @override
  Future<String?> saveImportedScreenshot(String filename, Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > kMediaLimit) return null;
    final lower = filename.toLowerCase();
    final ext = lower.endsWith('.png') ? 'png' : (lower.endsWith('.webp') ? 'webp' : 'jpg');
    return 'data:image/${_mime(ext)};base64,${base64Encode(bytes)}';
  }

  Uint8List? _decodeDataUrl(String url) {
    final match = RegExp(r'^data:image/(png|jpeg|jpg|webp);base64,([A-Za-z0-9+/=]+)$').firstMatch(url);
    if (match == null) return null;
    try {
      final bytes = Uint8List.fromList(base64Decode(match.group(2)!));
      return (bytes.isEmpty || bytes.length > kMediaLimit) ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List?> readScreenshot(String url) async => url.startsWith('data:image/') ? _decodeDataUrl(url) : null;

  @override
  Future<String?> filePathForShare(String url) async => null;

  @override
  Future<PickFileResult> pickImportFile() async {
    final completer = Completer<PickFileResult>();
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = '.zip,.json,application/zip,application/json'
      ..style.display = 'none';
    Timer? focusTimer;
    late final JSFunction onFocus;
    void finish(PickFileResult result) {
      focusTimer?.cancel();
      web.window.removeEventListener('focus', onFocus);
      input.remove();
      if (!completer.isCompleted) completer.complete(result);
    }

    onFocus = ((web.Event _) {
      focusTimer?.cancel();
      // The picker dialog closed; if no file arrives shortly the user canceled.
      focusTimer = Timer(const Duration(milliseconds: 700), () {
        if (!completer.isCompleted) finish(const PickFileResult(canceled: true));
      });
    }).toJS;
    input.onchange = ((web.Event _) {
      focusTimer?.cancel();
      unawaited(_readPickedFile(input, finish));
    }).toJS;
    input.oncancel = ((web.Event _) => finish(const PickFileResult(canceled: true))).toJS;
    web.document.body?.appendChild(input);
    web.window.addEventListener('focus', onFocus);
    input.click();
    return completer.future;
  }

  Future<void> _readPickedFile(web.HTMLInputElement input, void Function(PickFileResult) finish) async {
    final files = input.files;
    final file = (files == null || files.length == 0) ? null : files.item(0);
    if (file == null) {
      finish(const PickFileResult(canceled: true));
      return;
    }
    try {
      final buffer = await file.arrayBuffer().toDart;
      finish(PickFileResult(filename: file.name, bytes: buffer.toDart.asUint8List()));
    } catch (_) {
      finish(const PickFileResult(canceled: true));
    }
  }

  @override
  Future<ShotPickResult> pickScreenshots({int limit = 12}) async => const ShotPickResult(unsupported: true);

  void _download(String fileName, String mime, Uint8List bytes) {
    final anchor = web.HTMLAnchorElement()
      ..href = 'data:$mime;base64,${base64Encode(bytes)}'
      ..download = fileName
      ..style.display = 'none';
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
  }

  @override
  Future<TransferResult> exportVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  }) async {
    try {
      final files = await buildVaultBackup(
        journal: journal,
        settings: settings,
        strategies: strategies,
        watchlist: watchlist,
        readScreenshot: readScreenshot,
        appVersion: kAppVersion,
      );
      final baseName = backupFileName().replaceAll('.zip', '');
      _download('$baseName.zip', 'application/zip', encodeZip(files));
      return TransferResult(
        ok: true,
        trades: journal.trades.length,
        strategies: strategies.length,
        watchlist: watchlist.length,
        screenshots: files.length - 5,
        skipped: 0,
        message: 'Exported ${exportFileCountLabel(journal.trades.length, strategies.length, watchlist.length, files.length - 5)}. ZIP downloaded.',
      );
    } catch (error) {
      return TransferResult(ok: false, trades: 0, screenshots: 0, skipped: 0, message: 'Export failed: $error');
    }
  }

  @override
  Future<TransferResult> sharePdf(String fileName, Uint8List bytes) async {
    try {
      final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '_');
      _download(safeName, 'application/pdf', bytes);
      return TransferResult(ok: true, trades: 0, screenshots: 0, skipped: 0, message: 'PDF downloaded.');
    } catch (error) {
      return TransferResult(ok: false, trades: 0, screenshots: 0, skipped: 0, message: 'PDF failed: $error');
    }
  }

  @override
  Future<void> dispose() async {}
}
