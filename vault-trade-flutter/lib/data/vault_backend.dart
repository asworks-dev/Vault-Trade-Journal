// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:typed_data';

import '../models/models.dart';
import 'vault_backend_stub.dart'
    if (dart.library.io) 'vault_backend_io.dart'
    if (dart.library.js_interop) 'vault_backend_web.dart' as impl;

class PickFileResult {
  const PickFileResult({this.canceled = false, this.unsupported = false, this.filename = '', this.bytes});
  final bool canceled;
  final bool unsupported;
  final String filename;
  final Uint8List? bytes;
}

class ShotPickResult {
  const ShotPickResult({this.canceled = false, this.unsupported = false, this.shots = const [], this.skipped = 0});
  final bool canceled;
  final bool unsupported;
  final List<ShotBytes> shots;
  final int skipped;
}

abstract class VaultBackend {
  String get mode; // native | preview

  Future<BootstrapData> bootstrap();

  Future<JournalData> saveJournal(JournalData journal);
  Future<Settings> saveSettings(Settings settings);
  Future<List<Strategy>> saveStrategies(List<Strategy> strategies);
  Future<List<WatchItem>> saveWatchlist(List<WatchItem> watchlist);

  /// Writes all four documents at once (backup import and sync).
  Future<void> saveVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  });

  /// Deletes every vault document and screenshot, then writes fresh empty
  /// documents with the default settings. Keeps the device identity.
  Future<void> deleteAllData();

  Future<String?> saveScreenshot(ShotBytes shot);
  Future<String?> saveImportedScreenshot(String filename, Uint8List bytes);
  Future<Uint8List?> readScreenshot(String url);
  Future<String?> filePathForShare(String url);

  Future<PickFileResult> pickImportFile();
  Future<ShotPickResult> pickScreenshots({int limit = 12});

  Future<TransferResult> exportVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  });

  Future<TransferResult> sharePdf(String fileName, Uint8List bytes);

  Future<void> dispose();
}

VaultBackend createVaultBackend() => impl.createBackend();
