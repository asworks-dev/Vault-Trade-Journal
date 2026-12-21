// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:typed_data';

import '../models/models.dart';
import 'vault_backend.dart';

VaultBackend createBackend() => _StubBackend();

class _StubBackend implements VaultBackend {
  @override
  String get mode => 'unsupported';

  Never _fail() => throw UnsupportedError('Vault storage is not available here.');

  @override
  Future<BootstrapData> bootstrap() async => _fail();

  @override
  Future<JournalData> saveJournal(JournalData journal) async => _fail();

  @override
  Future<Settings> saveSettings(Settings settings) async => _fail();

  @override
  Future<List<Strategy>> saveStrategies(List<Strategy> strategies) async => _fail();

  @override
  Future<List<WatchItem>> saveWatchlist(List<WatchItem> watchlist) async => _fail();

  @override
  Future<void> saveVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  }) async =>
      _fail();

  @override
  Future<void> deleteAllData() async => _fail();

  @override
  Future<String?> saveScreenshot(ShotBytes shot) async => null;

  @override
  Future<String?> saveImportedScreenshot(String filename, Uint8List bytes) async => null;

  @override
  Future<Uint8List?> readScreenshot(String url) async => null;

  @override
  Future<String?> filePathForShare(String url) async => null;

  @override
  Future<PickFileResult> pickImportFile() async => const PickFileResult(unsupported: true);

  @override
  Future<ShotPickResult> pickScreenshots({int limit = 12}) async => const ShotPickResult(unsupported: true);

  @override
  Future<TransferResult> exportVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  }) async =>
      const TransferResult(ok: false, trades: 0, screenshots: 0, skipped: 0, message: 'Export is not available here.');

  @override
  Future<TransferResult> sharePdf(String fileName, Uint8List bytes) async =>
      const TransferResult(ok: false, trades: 0, screenshots: 0, skipped: 0, message: 'PDF sharing is not available here.');

  @override
  Future<void> dispose() async {}
}
