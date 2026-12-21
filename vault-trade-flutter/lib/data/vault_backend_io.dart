// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_info.dart';
import '../logic/defaults.dart';
import '../logic/normalizers.dart';
import '../logic/vault_transfer.dart';
import '../models/models.dart';
import 'vault_backend.dart';

VaultBackend createBackend() => IoVaultBackend();

final RegExp _shotNameRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,119}\.(?:png|jpe?g|webp)$', caseSensitive: false);

/// Mobile backend: everything lives under `<documents>/vault/` using the same
/// files as the desktop app. Writes are atomic; reads tolerate old/corrupt files.
class IoVaultBackend implements VaultBackend {
  Directory? _vaultDir;
  String? _dataDir;
  final ImagePicker _picker = ImagePicker();

  @override
  String get mode => 'native';

  Directory get _vault => _vaultDir!;
  Directory get _shots => Directory(p.join(_vault.path, 'screenshots'));
  File get _journalFile => File(p.join(_vault.path, 'journal.json'));
  File get _settingsFile => File(p.join(_vault.path, 'settings.json'));
  File get _strategiesFile => File(p.join(_vault.path, 'strategies.json'));
  File get _watchlistFile => File(p.join(_vault.path, 'watchlist.json'));
  File get _deviceFile => File(p.join(_vault.path, '.device.json'));

  Future<void> _ensure() async {
    if (_vaultDir != null) return;
    final docs = await getApplicationDocumentsDirectory();
    _dataDir = p.join(docs.path, 'vault');
    _vaultDir = Directory(_dataDir!);
    await _vaultDir!.create(recursive: true);
    await _shots.create(recursive: true);
  }

  Future<void> _writeAtomic(File file, String text) async {
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(text, flush: true);
    try {
      await temp.rename(file.path);
    } catch (_) {
      await file.writeAsString(text, flush: true);
      try {
        await temp.delete();
      } catch (_) {}
    }
  }

  Future<String?> _readText(File file) async {
    try {
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<JournalData> _readJournal() async {
    final text = await _readText(_journalFile);
    if (text == null) return JournalData.empty();
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return JournalData.empty();
      final doc = Map<String, dynamic>.from(decoded);
      if (doc['trades'] is List) return normalizeJournal(doc);
      if (doc['journal'] is Map && (doc['journal'] as Map)['trades'] is List) {
        return normalizeJournal(Map<String, dynamic>.from(doc['journal'] as Map));
      }
    } catch (_) {}
    return JournalData.empty();
  }

  @override
  Future<BootstrapData> bootstrap() async {
    await _ensure();
    if (!await _journalFile.exists()) {
      await saveJournal(JournalData.empty());
    }
    if (!await _settingsFile.exists()) {
      await saveSettings(defaultSettings());
    }
    final journal = await _readJournal();
    var settings = defaultSettings();
    try {
      final text = await _readText(_settingsFile);
      if (text != null) settings = safeSettings(jsonDecode(text)) ?? settings;
    } catch (_) {}
    var strategies = <Strategy>[];
    try {
      final text = await _readText(_strategiesFile);
      if (text != null) strategies = normalizeStrategies(jsonDecode(text));
    } catch (_) {}
    var watchlist = <WatchItem>[];
    try {
      final text = await _readText(_watchlistFile);
      if (text != null) watchlist = normalizeWatchlist(jsonDecode(text));
    } catch (_) {}
    final device = await _readDevice();
    return BootstrapData(
      mode: mode,
      appVersion: kAppVersion,
      dataDir: _dataDir!,
      journal: journal,
      settings: settings,
      strategies: strategies,
      watchlist: watchlist,
      device: device,
    );
  }

  Future<DeviceInfo> _readDevice() async {
    try {
      final text = await _readText(_deviceFile);
      if (text != null) {
        final raw = jsonDecode(text);
        if (raw is Map) {
          final id = raw['id'];
          final name = raw['name'];
          final platform = raw['platform'];
          if (id is String && RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(id) && name is String && platform is String) {
            return DeviceInfo(id: id, name: name, platform: platform);
          }
        }
      }
    } catch (_) {}
    var host = '';
    try {
      host = Platform.localHostname.trim();
    } catch (_) {}
    final platform = Platform.isAndroid ? 'Android' : (Platform.isIOS ? 'iOS' : (Platform.isWindows ? 'Windows' : (Platform.isMacOS ? 'macOS' : 'Linux')));
    final name = (host.isNotEmpty && host.toLowerCase() != 'localhost') ? host : 'Vault Trade $platform';
    final device = DeviceInfo(id: uid('dev'), name: name.length > 64 ? name.substring(0, 64) : name, platform: platform);
    try {
      await _writeAtomic(_deviceFile, const JsonEncoder.withIndent('  ').convert(device.toJson()));
    } catch (_) {}
    return device;
  }

  @override
  Future<JournalData> saveJournal(JournalData journal) async {
    await _ensure();
    final now = DateTime.now().toUtc().toIso8601String();
    final saved = JournalData(trades: journal.trades, updatedAt: now);
    final doc = <String, dynamic>{
      'format': kFolderFormat,
      'version': kFolderVersion,
      'exportedAt': now,
      'updatedAt': now,
      'trades': [for (final trade in saved.trades) trade.toJson()],
    };
    await _writeAtomic(_journalFile, const JsonEncoder.withIndent('  ').convert(doc));
    return saved;
  }

  @override
  Future<Settings> saveSettings(Settings settings) async {
    await _ensure();
    await _writeAtomic(_settingsFile, const JsonEncoder.withIndent('  ').convert(settings.toJson()));
    return settings;
  }

  @override
  Future<List<Strategy>> saveStrategies(List<Strategy> strategies) async {
    await _ensure();
    final clean = normalizeStrategies([for (final s in strategies) s.toJson()]);
    await _writeAtomic(_strategiesFile, const JsonEncoder.withIndent('  ').convert([for (final s in clean) s.toJson()]));
    return clean;
  }

  @override
  Future<List<WatchItem>> saveWatchlist(List<WatchItem> watchlist) async {
    await _ensure();
    final clean = normalizeWatchlist([for (final w in watchlist) w.toJson()]);
    await _writeAtomic(_watchlistFile, const JsonEncoder.withIndent('  ').convert([for (final w in clean) w.toJson()]));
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
    await _ensure();
    // Remove every file and folder in the vault except the device identity:
    // `.device.json` is not journal data and keeps the sync device stable.
    try {
      await for (final entity in _vault.list(followLinks: false)) {
        if (p.basename(entity.path) == '.device.json') continue;
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
    await _shots.create(recursive: true);
    await saveVault(
      journal: JournalData.empty(),
      settings: defaultSettings(),
      strategies: const [],
      watchlist: const [],
    );
  }

  @override
  Future<String?> saveScreenshot(ShotBytes shot) async {
    await _ensure();
    if (!const ['png', 'jpg', 'webp'].contains(shot.ext)) return null;
    if (shot.bytes.isEmpty || shot.bytes.length > kMediaLimit) return null;
    final name = '${uuidV4()}.${shot.ext}';
    await File(p.join(_shots.path, name)).writeAsBytes(shot.bytes, flush: true);
    return 'vt-media://screenshots/$name';
  }

  @override
  Future<String?> saveImportedScreenshot(String filename, Uint8List bytes) async {
    await _ensure();
    if (bytes.isEmpty || bytes.length > kMediaLimit) return null;
    final base = p.basename(filename.replaceAll('\\', '/'));
    String name;
    if (_shotNameRe.hasMatch(base) && !base.contains('..')) {
      final ext = p.extension(base).toLowerCase();
      final safeExt = ext == '.jpeg' ? '.jpg' : ext;
      final stem = base.substring(0, base.length - ext.length);
      name = '$stem$safeExt';
    } else {
      name = '${uuidV4()}.png';
    }
    var target = File(p.join(_shots.path, name));
    if (await target.exists()) {
      final existing = await target.readAsBytes();
      if (_sameBytes(existing, bytes)) return 'vt-media://screenshots/$name';
      name = '${uuidV4()}${p.extension(name)}';
      target = File(p.join(_shots.path, name));
    }
    await target.writeAsBytes(bytes, flush: true);
    return 'vt-media://screenshots/$name';
  }

  bool _sameBytes(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Uint8List? _decodeDataUrl(String url) {
    final match = RegExp(r'^data:image/(png|jpeg|jpg|webp);base64,([A-Za-z0-9+/=]+)$').firstMatch(url);
    if (match == null) return null;
    try {
      final bytes = Uint8List.fromList(base64Decode(match.group(2)!));
      if (bytes.isEmpty || bytes.length > kMediaLimit) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  File? _shotFile(String name) {
    if (!_shotNameRe.hasMatch(name) || name.contains('..')) return null;
    return File(p.join(_shots.path, name));
  }

  @override
  Future<Uint8List?> readScreenshot(String url) async {
    await _ensure();
    String? name;
    if (url.startsWith('vt-media://screenshots/')) {
      name = url.substring('vt-media://screenshots/'.length);
    } else if (url.startsWith('screenshots/')) {
      name = url.substring('screenshots/'.length);
    }
    if (name != null) {
      final file = _shotFile(name);
      if (file == null) return null;
      try {
        if (!await file.exists()) return null;
        final bytes = await file.readAsBytes();
        return (bytes.isEmpty || bytes.length > kMediaLimit) ? null : bytes;
      } catch (_) {
        return null;
      }
    }
    if (url.startsWith('data:image/')) return _decodeDataUrl(url);
    return null;
  }

  @override
  Future<String?> filePathForShare(String url) async {
    await _ensure();
    if (!url.startsWith('vt-media://screenshots/')) return null;
    final file = _shotFile(url.substring('vt-media://screenshots/'.length));
    if (file == null || !await file.exists()) return null;
    return file.path;
  }

  @override
  Future<PickFileResult> pickImportFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip', 'json'],
      dialogTitle: 'Choose a Vault Trade backup',
    );
    if (files.isEmpty) return const PickFileResult(canceled: true);
    final file = files.first;
    final bytes = await file.readAsBytes();
    return PickFileResult(filename: file.name, bytes: bytes);
  }

  String? _imageExt(Uint8List bytes) {
    if (bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return 'png';
    if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return 'jpg';
    if (bytes.length >= 12 && bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46 && bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
      return 'webp';
    }
    return null;
  }

  @override
  Future<ShotPickResult> pickScreenshots({int limit = 12}) async {
    final picked = await _picker.pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 88, limit: limit < 2 ? 2 : limit);
    if (picked.isEmpty) return const ShotPickResult(canceled: true);
    final shots = <ShotBytes>[];
    var skipped = 0;
    for (final file in picked) {
      if (shots.length >= limit) {
        skipped++;
        continue;
      }
      try {
        final bytes = await file.readAsBytes();
        final ext = _imageExt(bytes);
        if (ext == null || bytes.length > kMediaLimit) {
          skipped++;
          continue;
        }
        shots.add(ShotBytes(bytes: bytes, ext: ext));
      } catch (_) {
        skipped++;
      }
    }
    return ShotPickResult(shots: shots, skipped: skipped);
  }

  @override
  Future<TransferResult> exportVault({
    required JournalData journal,
    required Settings settings,
    required List<Strategy> strategies,
    required List<WatchItem> watchlist,
  }) async {
    await _ensure();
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
      final tradeCount = journal.trades.length;
      final strategyCount = strategies.length;
      final stockCount = watchlist.length;
      final shotCount = files.length - 5;
      final summary = 'Exported ${exportFileCountLabel(tradeCount, strategyCount, stockCount, shotCount)}.';
      // Opens the system save dialog so the ZIP lands in a folder the user picks.
      Uri? saved;
      try {
        saved = await FilePicker.saveFile(
          dialogTitle: 'Save vault backup',
          fileName: '$baseName.zip',
          mimeType: 'application/zip',
          bytes: encodeZip(files),
        );
      } catch (error) {
        return TransferResult(ok: false, trades: 0, screenshots: 0, skipped: 0, message: 'Export failed: $error');
      }
      if (saved == null) {
        return TransferResult(ok: true, canceled: true, trades: tradeCount, strategies: strategyCount, watchlist: stockCount, screenshots: shotCount, skipped: 0, message: 'Export canceled.');
      }
      return TransferResult(ok: true, trades: tradeCount, strategies: strategyCount, watchlist: stockCount, screenshots: shotCount, skipped: 0, message: '$summary Saved as "$baseName.zip".');
    } catch (error) {
      return TransferResult(ok: false, trades: 0, screenshots: 0, skipped: 0, message: 'Export failed: $error');
    }
  }

  @override
  Future<TransferResult> sharePdf(String fileName, Uint8List bytes) async {
    await _ensure();
    try {
      final exportsDir = Directory(p.join(_vault.path, 'exports'));
      await exportsDir.create(recursive: true);
      final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '_');
      final path = p.join(exportsDir.path, safeName);
      await File(path).writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(path, mimeType: 'application/pdf', name: safeName)],
        subject: safeName,
        sharePositionOrigin: const Rect.fromLTWH(1, 1, 1, 1),
      ));
      return TransferResult(ok: true, trades: 0, screenshots: 0, skipped: 0, message: 'PDF ready to share.');
    } catch (error) {
      return TransferResult(ok: false, trades: 0, screenshots: 0, skipped: 0, message: 'PDF could not be shared: $error');
    }
  }

  @override
  Future<void> dispose() async {}
}
