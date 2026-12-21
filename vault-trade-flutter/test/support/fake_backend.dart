// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:typed_data';

import 'package:vault_trade_flutter/data/vault_backend.dart';
import 'package:vault_trade_flutter/logic/defaults.dart';
import 'package:vault_trade_flutter/models/models.dart';

/// In-memory backend for widget tests. It mirrors the native backend: saves
/// replace the stored document and screenshots get a `vt-media://` URL.
class FakeBackend implements VaultBackend {
  FakeBackend({
    List<Trade> trades = const [],
    this.settings = const Settings(),
    List<Strategy> strategies = const [],
    List<WatchItem> watchlist = const [],
    DeviceInfo? device,
    this.failBootstrap = false,
    this.mode = 'native',
  })  : _journal = JournalData(trades: trades, updatedAt: '2026-12-16T10:00:00.000Z'),
        _strategies = List<Strategy>.of(strategies),
        _watchlist = List<WatchItem>.of(watchlist),
        device = device ?? const DeviceInfo(id: 'dev_test_local', name: 'Test Phone', platform: 'test');

  JournalData _journal;
  Settings settings;
  List<Strategy> _strategies;
  List<WatchItem> _watchlist;
  final DeviceInfo device;
  final bool failBootstrap;
  @override
  final String mode;

  bool failSaves = false;
  void _maybeFail() {
    if (failSaves) throw StateError('disk full');
  }

  int saveCount = 0;
  int deleteAllCount = 0;
  int saveVaultCount = 0;
  int settingsSaveCount = 0;
  int exportCallCount = 0;
  final Map<String, Uint8List> files = {};
  final List<({String fileName, Uint8List bytes})> sharedPdfs = [];

  PickFileResult nextImport = const PickFileResult(canceled: true);
  ShotPickResult nextShots = const ShotPickResult(canceled: true);

  JournalData get journal => _journal;
  List<Trade> get trades => _journal.trades;
  List<Strategy> get strategies => _strategies;
  List<WatchItem> get watchlist => _watchlist;

  @override
  Future<BootstrapData> bootstrap() async {
    if (failBootstrap) throw StateError('disk unavailable');
    return BootstrapData(
      mode: mode,
      appVersion: '3.0.0',
      dataDir: '/data/vault',
      journal: _journal,
      settings: settings,
      strategies: List<Strategy>.of(_strategies),
      watchlist: List<WatchItem>.of(_watchlist),
      device: device,
    );
  }

  @override
  Future<JournalData> saveJournal(JournalData journal) async {
    _maybeFail();
    saveCount += 1;
    _journal = JournalData(
      trades: List<Trade>.of(journal.trades),
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    return _journal;
  }

  @override
  Future<Settings> saveSettings(Settings settings) async {
    _maybeFail();
    settingsSaveCount += 1;
    this.settings = settings;
    return settings;
  }

  @override
  Future<List<Strategy>> saveStrategies(List<Strategy> strategies) async {
    _maybeFail();
    _strategies = List<Strategy>.of(strategies);
    return _strategies;
  }

  @override
  Future<List<WatchItem>> saveWatchlist(List<WatchItem> watchlist) async {
    _maybeFail();
    _watchlist = List<WatchItem>.of(watchlist);
    return _watchlist;
  }

  @override
  Future<void> saveVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  }) async {
    _maybeFail();
    saveVaultCount += 1;
    _journal = JournalData(trades: List<Trade>.of(journal.trades), updatedAt: journal.updatedAt);
    this.settings = settings;
    _strategies = List<Strategy>.of(strategies);
    _watchlist = List<WatchItem>.of(watchlist);
  }

  @override
  Future<void> deleteAllData() async {
    _maybeFail();
    deleteAllCount += 1;
    _journal = JournalData.empty();
    settings = defaultSettings();
    _strategies = <Strategy>[];
    _watchlist = <WatchItem>[];
    files.clear();
  }

  @override
  Future<String?> saveScreenshot(ShotBytes shot) async {
    final url = 'vt-media://screenshots/${uid('shot')}.${shot.ext}';
    files[url] = shot.bytes;
    return url;
  }

  @override
  Future<String?> saveImportedScreenshot(String filename, Uint8List bytes) async {
    final url = 'vt-media://screenshots/$filename';
    files[url] = bytes;
    return url;
  }

  @override
  Future<Uint8List?> readScreenshot(String url) async => files[url];

  @override
  Future<String?> filePathForShare(String url) async => null;

  @override
  Future<PickFileResult> pickImportFile() async => nextImport;

  @override
  Future<ShotPickResult> pickScreenshots({int limit = 12}) async {
    if (nextShots.shots.isEmpty) return nextShots;
    return ShotPickResult(shots: nextShots.shots.take(limit).toList(), skipped: nextShots.skipped);
  }

  @override
  Future<TransferResult> exportVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  }) async {
    exportCallCount += 1;
    final shots = journal.trades.fold<int>(0, (sum, trade) => sum + (trade.screenshots?.length ?? 0));
    return TransferResult(
      ok: true,
      trades: journal.trades.length,
      strategies: strategies.length,
      watchlist: watchlist.length,
      screenshots: shots,
      skipped: 0,
      message: 'Exported vault.',
    );
  }

  @override
  Future<TransferResult> sharePdf(String fileName, Uint8List bytes) async {
    sharedPdfs.add((fileName: fileName, bytes: bytes));
    return TransferResult(
      ok: true,
      trades: 0,
      screenshots: 0,
      skipped: 0,
      message: 'Shared $fileName.',
    );
  }

  @override
  Future<void> dispose() async {}
}
