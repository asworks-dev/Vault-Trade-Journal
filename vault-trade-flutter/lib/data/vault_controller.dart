// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app_info.dart';
import '../logic/all_time_analysis.dart';
import '../logic/calendar.dart';
import '../logic/currencies.dart';
import '../logic/defaults.dart';
import '../logic/demo_data.dart';
import '../logic/format.dart';
import '../logic/metrics.dart';
import '../logic/normalizers.dart';
import '../logic/pdf_reports.dart';
import '../logic/reminders.dart';
import '../logic/sync_protocol.dart';
import '../logic/vault_transfer.dart';
import '../models/models.dart';
import '../services/notification_service.dart';
import 'sync_engine.dart';
import 'vault_backend.dart';

/// App state: the whole vault (journal, playbook, watchlist, settings) plus
/// navigation, reminders, backups, PDFs and sync. Every mutation is written to
/// the desktop-compatible files before it is shown as saved.
class VaultController extends ChangeNotifier implements SyncContext {
  VaultController(this.backend, {NotificationService? notifications})
      : notifications = notifications ?? NotificationService();

  final VaultBackend backend;
  final NotificationService notifications;

  bool loading = true;
  String? bootError;
  String mode = 'native';
  String appVersion = kAppVersion;
  String dataDir = '';
  DeviceInfo device = const DeviceInfo(id: 'device_unknown', name: 'Vault Trade', platform: 'Mobile');

  List<Trade> _trades = const [];
  String _updatedAt = DateTime.now().toUtc().toIso8601String();
  Settings _settings = defaultSettings();
  List<Strategy> _strategies = const [];
  List<WatchItem> _watchlist = const [];

  List<Trade> get trades => _trades;
  String get updatedAt => _updatedAt;
  Settings get settings => _settings;
  String get currency => _settings.currency;
  Fmt get fmt => Fmt(currency);
  List<Strategy> get strategies => _strategies;
  List<WatchItem> get watchlist => _watchlist;

  // Navigation
  int tab = 0;
  static const List<String> tabTitles = ['Journal', 'Analysis', 'Consistency', 'Playbook', 'Watchlist'];
  DateTime cursorMonth = DateTime(DateTime.now().year, DateTime.now().month);
  String scope = 'month'; // 'all' | 'month' | 'week' | 'day:YYYY-MM-DD'
  String? focusKey;
  int jumpNonce = 0;
  int analysisRangeIndex = 0;

  // Busy flags
  bool exporting = false;
  bool importing = false;
  bool deletingAll = false;
  bool pdfBusy = false;

  // Toast
  ToastState? toast;
  int _toastSeq = 0;
  Timer? _toastTimer;
  bool _disposed = false;

  // Sync
  SyncEngine? _syncEngine;
  SyncEngine get syncEngine => _syncEngine!;
  bool get syncReady => _syncEngine != null;

  // Reminder focus (notification tap or fired reminder opens the stock sheet)
  String? reminderFocusItemId;
  int reminderFocusNonce = 0;
  Timer? _reminderTimer;
  bool _reminderBusy = false;

  // ---------------------------------------------------------------- lifecycle

  Future<void> init() async {
    try {
      final data = await backend.bootstrap();
      mode = data.mode;
      appVersion = data.appVersion;
      dataDir = data.dataDir;
      device = data.device;
      _trades = _sorted(_cleanTrades(data.journal.trades));
      _updatedAt = data.journal.updatedAt;
      _settings = data.settings;
      _strategies = data.strategies;
      _watchlist = _sortWatch(data.watchlist);
      bootError = null;
    } catch (error) {
      bootError = '$error';
    }
    loading = false;
    _notify();
    if (bootError == null) {
      await _afterBoot();
    }
  }

  Future<void> _afterBoot() async {
    _setupSyncEngine();
    await _bootNotifications();
    // Reschedule onto the custom-sound channel, then drop the old channel.
    unawaited(_rescheduleAll(askPermission: false).then((_) => notifications.dropLegacyChannel()));
    _reminderTimer?.cancel();
    _reminderTimer = Timer.periodic(const Duration(seconds: 15), (_) => _reminderTick());
    if (mode != 'preview') unawaited(_reminderTick());
  }

  void _setupSyncEngine() {
    if (_syncEngine != null) return;
    final engine = createSyncEngine(
      device: device,
      context: this,
      relayUrl: const String.fromEnvironment('VT_SYNC_RELAY'),
    );
    engine.addListener(_onSyncChanged);
    _syncEngine = engine;
  }

  void _onSyncChanged() => _notify();

  Future<void> _bootNotifications() async {
    if (mode == 'preview') return;
    await notifications.init();
    notifications.onTap = (payload) {
      if (payload != null) _openReminder(payload);
    };
    final launch = await notifications.launchPayload();
    if (launch != null) _openReminder(launch);
  }

  void _openReminder(String itemId) {
    if (!_watchlist.any((w) => w.id == itemId)) return;
    reminderFocusItemId = itemId;
    reminderFocusNonce += 1;
    _notify();
  }

  void clearReminderFocus() {
    reminderFocusItemId = null;
  }

  Future<void> retry() async {
    loading = true;
    bootError = null;
    _notify();
    await init();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _toastTimer?.cancel();
    _reminderTimer?.cancel();
    final engine = _syncEngine;
    if (engine != null) {
      engine.removeListener(_onSyncChanged);
      unawaited(engine.disposeEngine());
    }
    unawaited(backend.dispose());
    super.dispose();
  }

  // ---------------------------------------------------------------- journal

  List<Trade> _cleanTrades(List<Trade> input) {
    final out = <Trade>[];
    for (final trade in input) {
      final clean = normalizeTrade(trade.toJson());
      if (clean != null) out.add(clean);
    }
    return out;
  }

  List<Trade> _sorted(List<Trade> input) {
    final indexed = [for (var i = 0; i < input.length; i++) (i, input[i])];
    indexed.sort((a, b) {
      var c = a.$2.date.compareTo(b.$2.date);
      if (c != 0) return c;
      c = (a.$2.entryTime ?? '').compareTo(b.$2.entryTime ?? '');
      if (c != 0) return c;
      return a.$1.compareTo(b.$1);
    });
    return [for (final item in indexed) item.$2];
  }

  List<WatchItem> _sortWatch(List<WatchItem> input) {
    final indexed = [for (var i = 0; i < input.length; i++) (i, input[i])];
    indexed.sort((a, b) {
      if (a.$2.pinned != b.$2.pinned) return a.$2.pinned ? -1 : 1;
      final c = b.$2.createdAt.compareTo(a.$2.createdAt);
      if (c != 0) return c;
      return a.$1.compareTo(b.$1);
    });
    return [for (final item in indexed) item.$2];
  }

  /// Writes the journal and returns false when the disk write failed, in which
  /// case the in-memory list and timestamp are rolled back to the last saved
  /// state so the UI never shows a trade that is not on disk.
  Future<bool> _persistTrades(List<Trade> nextTrades) async {
    final prevTrades = _trades;
    final prevUpdatedAt = _updatedAt;
    _trades = nextTrades;
    _notify();
    try {
      final saved = await backend.saveJournal(JournalData(trades: nextTrades, updatedAt: _updatedAt));
      _updatedAt = saved.updatedAt;
      _notify();
      return true;
    } catch (error) {
      _trades = prevTrades;
      _updatedAt = prevUpdatedAt;
      _notify();
      showToast('Could not save journal.json: $error', tone: 'error');
      return false;
    }
  }

  Future<bool> saveTrade(Trade trade, {bool quiet = false}) async {
    final clean = normalizeTrade(trade.toJson());
    if (clean == null) {
      showToast('That trade is missing a symbol, date, or entry price.', tone: 'error');
      return false;
    }
    final next = [..._trades];
    final index = next.indexWhere((item) => item.id == clean.id);
    final isNew = index < 0;
    if (isNew) {
      if (next.length >= kTradeLimit) {
        showToast('The journal is full ($kTradeLimit trades).', tone: 'error');
        return false;
      }
      next.add(clean);
    } else {
      next[index] = clean;
    }
    if (quiet) {
      final prevTrades = _trades;
      final prevUpdatedAt = _updatedAt;
      try {
        _trades = _sorted(next);
        final saved = await backend.saveJournal(JournalData(trades: _trades, updatedAt: _updatedAt));
        _updatedAt = saved.updatedAt;
        _notify();
        return true;
      } catch (error) {
        _trades = prevTrades;
        _updatedAt = prevUpdatedAt;
        _notify();
        showToast('Draft not saved: $error', tone: 'error');
        return false;
      }
    }
    return _persistTrades(_sorted(next));
  }

  Future<bool> saveTradeQuietly(Trade trade) => saveTrade(trade, quiet: true);

  Future<Trade?> deleteTrade(String id) async {
    final index = _trades.indexWhere((t) => t.id == id);
    if (index < 0) return null;
    final removed = _trades[index];
    final saved = await _persistTrades(_trades.where((trade) => trade.id != id).toList());
    if (!saved) return null;
    if (selectedDayKey != null && tradesForDay(selectedDayKey!).isEmpty) {
      scope = 'month';
    }
    _notify();
    showToast('Trade deleted.');
    return removed;
  }

  Future<void> restoreTrade(Trade trade) async {
    final next = [..._trades];
    if (next.any((t) => t.id == trade.id)) return;
    next.add(trade);
    if (await _persistTrades(_sorted(next))) showToast('Trade restored.');
  }

  // ---------------------------------------------------------------- settings

  Future<void> setTheme(String theme) async {
    if (theme != 'dark' && theme != 'light') return;
    if (_settings.theme == theme) return;
    await _saveSettings(_settings.copyWith(theme: theme));
  }

  Future<void> setCurrency(String code) async {
    if (!isCurrencyCode(code)) return;
    final clean = code.toUpperCase();
    if (_settings.currency == clean) return;
    await _saveSettings(_settings.copyWith(currency: clean));
  }

  Future<void> setWatchlistEnabled(bool enabled) async {
    if (_settings.watchlist == enabled) return;
    await _saveSettings(_settings.copyWith(watchlist: enabled));
    if (!enabled && !_settings.watchlist && tab == 4) {
      tab = 0;
      _notify();
    }
  }

  /// Adds a ticker to the reusable saved-symbol list kept in settings.json.
  Future<bool> saveSymbol(String input) async {
    final symbol = input.trim().toUpperCase();
    if (!savedSymbolPattern.hasMatch(symbol)) return false;
    if (_settings.savedSymbols.contains(symbol)) return true;
    if (_settings.savedSymbols.length >= kSavedSymbolLimit) {
      showToast('You can keep up to $kSavedSymbolLimit saved symbols.', tone: 'info');
      return false;
    }
    final next = [..._settings.savedSymbols, symbol]..sort();
    final ok = await _saveSettings(_settings.copyWith(savedSymbols: List<String>.unmodifiable(next)));
    if (ok) showToast('$symbol saved.');
    return ok;
  }

  /// Removes tickers from the saved-symbol list kept in settings.json.
  Future<bool> removeSavedSymbols(Iterable<String> symbols) async {
    final drop = symbols.map((symbol) => symbol.trim().toUpperCase()).toSet();
    final removed = _settings.savedSymbols.where(drop.contains).toList();
    if (removed.isEmpty) return true;
    final next = _settings.savedSymbols.where((symbol) => !drop.contains(symbol)).toList();
    final ok = await _saveSettings(_settings.copyWith(savedSymbols: List<String>.unmodifiable(next)));
    if (ok) {
      showToast(removed.length == 1 ? '${removed.single} removed.' : '${removed.length} symbols removed.');
    }
    return ok;
  }

  /// Saves settings and restores the previous values when the write fails.
  Future<bool> _saveSettings(Settings next) async {
    final previous = _settings;
    _settings = next;
    _notify();
    try {
      _settings = await backend.saveSettings(next);
      _notify();
      return true;
    } catch (error) {
      _settings = previous;
      _notify();
      showToast('Could not save settings.json: $error', tone: 'error');
      return false;
    }
  }

  // ----------------------------------------------------------------- toasts

  void showToast(String message, {String tone = 'success'}) {
    _toastSeq += 1;
    toast = ToastState(id: _toastSeq, message: message, tone: tone);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 4800), () {
      toast = null;
      _notify();
    });
    _notify();
  }

  void dismissToast() {
    _toastTimer?.cancel();
    toast = null;
    _notify();
  }

  // ------------------------------------------------------------- screenshots

  Future<Uint8List?> readScreenshot(String url) => backend.readScreenshot(url);

  Future<String?> filePathForShare(String url) => backend.filePathForShare(url);

  Future<List<String>?> pickScreenshots({int limit = 12}) async {
    if (limit <= 0) return const [];
    try {
      final result = await backend.pickScreenshots(limit: limit);
      if (result.unsupported) {
        showToast('Screenshots can be attached in the mobile app.', tone: 'error');
        return null;
      }
      if (result.canceled) return null;
      final urls = <String>[];
      for (final shot in result.shots) {
        final url = await backend.saveScreenshot(shot);
        if (url != null) urls.add(url);
      }
      if (result.skipped > 0) {
        showToast('Some images were skipped — use PNG, JPEG or WebP under 8 MB.', tone: 'info');
      }
      return urls;
    } catch (_) {
      showToast('Could not open the photo picker.', tone: 'error');
      return null;
    }
  }

  // ---------------------------------------------------------------- playbook

  Future<Strategy?> saveStrategy(Strategy strategy, {bool announce = true}) async {
    final clean = normalizeStrategy(strategy.toJson());
    if (clean == null) return null;
    final next = [..._strategies];
    final index = next.indexWhere((s) => s.id == clean.id);
    if (index < 0) {
      if (next.length >= kStrategyLimit) {
        showToast('The playbook is full ($kStrategyLimit strategies).', tone: 'error');
        return null;
      }
      next.add(clean);
    } else {
      next[index] = clean;
    }
    final previous = _strategies;
    _strategies = next;
    _notify();
    try {
      _strategies = await backend.saveStrategies(next);
      _notify();
      if (announce) showToast(index < 0 ? 'Strategy added to the playbook.' : 'Strategy saved.');
      return clean;
    } catch (error) {
      _strategies = previous;
      _notify();
      showToast('Could not save strategies.json: $error', tone: 'error');
      return null;
    }
  }

  Future<void> deleteStrategy(String id) async {
    final previous = _strategies;
    final next = _strategies.where((s) => s.id != id).toList();
    _strategies = next;
    _notify();
    try {
      _strategies = await backend.saveStrategies(next);
      _notify();
      showToast('Strategy deleted.');
    } catch (error) {
      _strategies = previous;
      _notify();
      showToast('Could not save strategies.json: $error', tone: 'error');
    }
  }

  // --------------------------------------------------------------- watchlist

  /// Writes the watchlist and returns false when the disk write failed, in
  /// which case the in-memory list is rolled back.
  Future<bool> _persistWatchlist(List<WatchItem> next) async {
    final previous = _watchlist;
    _watchlist = _sortWatch(next);
    _notify();
    try {
      _watchlist = _sortWatch(await backend.saveWatchlist(_watchlist));
      _notify();
      return true;
    } catch (error) {
      _watchlist = previous;
      _notify();
      showToast('Could not save watchlist.json: $error', tone: 'error');
      return false;
    }
  }

  /// Validates and saves one stock. Returns null on failure; otherwise the
  /// saved item (with a re-armed reminder when date/time/note changed).
  Future<WatchItem?> saveWatchItem(WatchItem item, {bool announce = true, bool askPermission = false}) async {
    var clean = normalizeWatchItem(item.toJson());
    if (clean == null) {
      showToast('Add a ticker symbol first.', tone: 'error');
      return null;
    }
    final existingIndex = _watchlist.indexWhere((w) => w.id == clean!.id);
    final existing = existingIndex >= 0 ? _watchlist[existingIndex] : null;
    if (_watchlist.any((w) => w.id != clean!.id && w.symbol == clean.symbol)) {
      showToast('${clean.symbol} is already on the watchlist.', tone: 'error');
      return null;
    }
    if (existingIndex < 0 && _watchlist.length >= kWatchLimit) {
      showToast('The watchlist is full ($kWatchLimit stocks).', tone: 'error');
      return null;
    }
    if (clean.reminderOn) {
      final slot = parseReminderSlot(clean.reminderDate, clean.reminderTime);
      if (slot == null) {
        showToast('Add both a reminder date and a time, or turn the reminder off.', tone: 'error');
        return null;
      }
    }
    if (existing != null) {
      final timeChanged = existing.reminderDate != clean.reminderDate ||
          existing.reminderTime != clean.reminderTime ||
          existing.reminderNote != clean.reminderNote;
      final turnedOn = !existing.reminderOn && clean.reminderOn;
      if (timeChanged || turnedOn) {
        clean = clean.copyWith(reminderFiredFor: '');
      }
    }
    final next = [..._watchlist];
    if (existingIndex >= 0) {
      next[existingIndex] = clean;
    } else {
      next.add(clean);
    }
    if (!await _persistWatchlist(next)) return null;
    await _scheduleItem(clean, askPermission: askPermission || (clean.reminderOn && !(existing?.reminderOn ?? false)));
    if (announce) {
      showToast(existingIndex < 0 ? '${clean.symbol} added to the watchlist.' : '${clean.symbol} saved.');
    }
    return clean;
  }

  Future<void> toggleWatchPin(String id) async {
    final item = _watchlist.where((w) => w.id == id).firstOrNull;
    if (item == null) return;
    await _persistWatchlist([for (final w in _watchlist) w.id == id ? w.copyWith(pinned: !w.pinned) : w]);
  }

  /// Removes a stock and cancels its reminder. Returns the removed item so the
  /// UI can offer Undo.
  Future<WatchItem?> removeWatchItem(String id) async {
    final item = _watchlist.where((w) => w.id == id).firstOrNull;
    if (item == null) return null;
    if (!await _persistWatchlist(_watchlist.where((w) => w.id != id).toList())) return null;
    await notifications.cancel(NotificationService.idForItem(id));
    return item;
  }

  Future<void> restoreWatchItem(WatchItem item) async {
    if (_watchlist.any((w) => w.id == item.id)) return;
    if (_watchlist.any((w) => w.symbol == item.symbol)) {
      showToast('${item.symbol} is already on the watchlist.', tone: 'error');
      return;
    }
    if (await _persistWatchlist([..._watchlist, item])) {
      await _scheduleItem(item);
    }
  }

  Future<void> addWatchNote(WatchItem item, String text) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return;
    if (item.notes.length >= kWatchNoteLimit) {
      showToast('This stock has the maximum of $kWatchNoteLimit notes.', tone: 'error');
      return;
    }
    final note = WatchNote(id: uid('note'), at: DateTime.now().toUtc().toIso8601String(), text: cleanText);
    await saveWatchItem(item.copyWith(notes: [...item.notes, note]), announce: false);
  }

  // ---------------------------------------------------------------- reminders

  /// Schedules one stock reminder, or cancels it when off/invalid/already sent.
  Future<bool> _scheduleItem(WatchItem item, {bool askPermission = false}) =>
      _rescheduleItem(item, askPermission: askPermission);

  Future<bool> rescheduleReminder(WatchItem item, {bool askPermission = false}) =>
      _rescheduleItem(item, askPermission: askPermission);

  Future<bool> _rescheduleItem(WatchItem item, {bool askPermission = false, bool quiet = false}) async {
    if (mode == 'preview') return false;
    final id = NotificationService.idForItem(item.id);
    final slot = parseReminderSlot(item.reminderDate, item.reminderTime);
    final now = DateTime.now();
    final shouldSchedule = item.reminderOn && slot != null && item.reminderFiredFor != slot.key && slot.at.isAfter(now);
    if (!shouldSchedule) {
      await notifications.cancel(id);
      return false;
    }
    if (askPermission) {
      final granted = await notifications.requestPermission();
      if (!granted) {
        showToast('Notifications are off. Allow them in system settings so reminders can fire.', tone: 'info');
        return false;
      }
    }
    final scheduled = await notifications.schedule(
      id: id,
      at: slot.at,
      title: reminderTitle(item),
      body: reminderMessage(item),
      payload: item.id,
    );
    if (!scheduled && !quiet && item.reminderOn) {
      final detail = notifications.lastError;
      showToast(
        'This reminder could not be scheduled on this phone${detail == null ? '.' : ': $detail'}. Tap Phone reminders in Settings to test alerts.',
        tone: 'error',
      );
    }
    return scheduled;
  }

  Future<void> _rescheduleAll({bool askPermission = false}) async {
    for (final item in _watchlist) {
      await _rescheduleItem(item, askPermission: askPermission, quiet: true);
    }
  }

  Future<void> testReminder() async {
    if (mode == 'preview') {
      showToast('Phone notifications work in the installed app.', tone: 'info');
      return;
    }
    final granted = await notifications.requestPermission();
    if (!granted) {
      final detail = notifications.lastError;
      if (notifications.ready) {
        // Notifications were refused: take the user to this app's system page.
        showToast('Notifications are off. Turn them on for Vault Trade in system settings.', tone: 'info');
        await notifications.openSystemSettings();
      } else {
        showToast('Notifications could not start${detail == null ? '.' : ': $detail'}', tone: 'error');
      }
      return;
    }
    final sent = await notifications.showNow(
      id: 900001,
      title: 'Vault Trade test reminder',
      body: 'Watchlist alerts are working on this phone. A real reminder looks like this.',
    );
    showToast(
      sent
          ? 'Test notification sent. Check your notification shade.'
          : 'The test notification could not be shown${notifications.lastError == null ? '.' : ': ${notifications.lastError}'}',
      tone: sent ? 'success' : 'error',
    );
  }

  Future<void> _reminderTick() async {
    if (_reminderBusy || loading || _disposed) return;
    final due = dueReminders(_watchlist, DateTime.now());
    if (due.isEmpty) return;
    _reminderBusy = true;
    try {
      final fired = <String, String>{for (final d in due) d.item.id: d.slot.key};
      final next = [
        for (final w in _watchlist) fired.containsKey(w.id) ? w.copyWith(reminderFiredFor: fired[w.id]) : w,
      ];
      final previous = _watchlist;
      _watchlist = next;
      _notify();
      try {
        _watchlist = _sortWatch(await backend.saveWatchlist(next));
        _notify();
        final names = due.map((d) => d.item.symbol).join(', ');
        showToast('Reminder sent for $names.', tone: 'info');
      } catch (error) {
        _watchlist = previous;
        _notify();
        showToast('Could not save reminder state: $error', tone: 'error');
      }
    } finally {
      _reminderBusy = false;
    }
  }

  // ------------------------------------------------------- backup / restore

  Future<void> exportVault() async {
    if (exporting) return;
    exporting = true;
    _notify();
    try {
      final result = await backend.exportVault(
        journal: JournalData(trades: _trades, updatedAt: _updatedAt),
        settings: _settings,
        strategies: _strategies,
        watchlist: _watchlist,
      );
      if (result.canceled) return;
      showToast(result.message, tone: result.ok ? 'success' : 'error');
    } catch (error) {
      showToast('Export failed: $error', tone: 'error');
    } finally {
      exporting = false;
      _notify();
    }
  }

  Future<void> importVault() async {
    if (importing) return;
    importing = true;
    _notify();
    try {
      final picked = await backend.pickImportFile();
      if (picked.unsupported) {
        showToast('Import is available in the mobile app.', tone: 'error');
        return;
      }
      if (picked.canceled || picked.bytes == null) return;
      await _importBytes(picked.filename, picked.bytes!);
    } catch (error) {
      showToast('Import failed: $error', tone: 'error');
    } finally {
      importing = false;
      _notify();
    }
  }

  /// Imports backup bytes from a picked file or a drag-and-drop callback.
  Future<void> importVaultBytes(String filename, Uint8List bytes) async {
    if (importing) return;
    importing = true;
    _notify();
    try {
      await _importBytes(filename, bytes);
    } catch (error) {
      showToast('Import failed: $error', tone: 'error');
    } finally {
      importing = false;
      _notify();
    }
  }

  Future<void> _importBytes(String filename, Uint8List bytes) async {
    final parsed = parseVaultBytes(filename, bytes);
    if (!parsed.ok) {
      showToast(parsed.error!, tone: 'error');
      return;
    }
    await _applyImport(parsed.vault!);
  }

  @visibleForTesting
  Future<void> applyImportForTest(ParsedVault parsed) => _applyImport(parsed);

  Future<void> _applyImport(ParsedVault parsed) async {
    final outcome = await mergeVaultData(
      localJournal: JournalData(trades: _trades, updatedAt: _updatedAt),
      localSettings: _settings,
      localStrategies: _strategies,
      localWatchlist: _watchlist,
      incoming: parsed,
      storeMedia: backend.saveImportedScreenshot,
    );
    final previousTrades = _trades;
    final previousUpdatedAt = _updatedAt;
    final previousStrategies = _strategies;
    final previousWatchlist = _watchlist;
    final previousSettings = _settings;
    _trades = _sortWatchTrades(outcome.journal.trades);
    _updatedAt = outcome.journal.updatedAt;
    _strategies = outcome.strategies;
    _watchlist = _sortWatch(outcome.watchlist);
    _settings = outcome.settings;
    _notify();
    try {
      await backend.saveVault(
        journal: JournalData(trades: _trades, updatedAt: _updatedAt),
        settings: _settings,
        strategies: _strategies,
        watchlist: _watchlist,
      );
    } catch (error) {
      _trades = previousTrades;
      _updatedAt = previousUpdatedAt;
      _strategies = previousStrategies;
      _watchlist = previousWatchlist;
      _settings = previousSettings;
      _notify();
      showToast('Import failed: could not write the vault files.', tone: 'error');
      return;
    }
    showToast(vaultBackupMessage(outcome));
    await _rescheduleAll();
    _notify();
  }

  /// Adds the deterministic sample journal, playbook and watchlist. Existing
  /// rows are kept; sample IDs already present are skipped so tapping twice
  /// never duplicates anything. All three files are rolled back together when
  /// any write fails.
  Future<void> loadDemoData() async {
    if (importing) return;
    final demo = buildDemoVault(DateTime.now());
    final knownTrades = _trades.map((t) => t.id).toSet();
    final knownStrategies = _strategies.map((s) => s.id).toSet();
    final knownWatch = _watchlist.map((w) => w.id).toSet();
    final watchSymbols = _watchlist.map((w) => w.symbol).toSet();
    final addTrades = [
      for (final t in demo.trades)
        if (!knownTrades.contains(t.id)) t,
    ].take(kTradeLimit - _trades.length < 0 ? 0 : kTradeLimit - _trades.length).toList();
    final addStrategies = [
      for (final s in demo.strategies)
        if (!knownStrategies.contains(s.id)) s,
    ].take(kStrategyLimit - _strategies.length < 0 ? 0 : kStrategyLimit - _strategies.length).toList();
    final addWatch = [
      for (final w in demo.watchlist)
        if (!knownWatch.contains(w.id) && !watchSymbols.contains(w.symbol)) w,
    ].take(kWatchLimit - _watchlist.length < 0 ? 0 : kWatchLimit - _watchlist.length).toList();
    if (addTrades.isEmpty && addStrategies.isEmpty && addWatch.isEmpty) {
      showToast('The sample vault is already loaded.', tone: 'info');
      return;
    }
    importing = true;
    _notify();
    final previousTrades = _trades;
    final previousUpdatedAt = _updatedAt;
    final previousStrategies = _strategies;
    final previousWatchlist = _watchlist;
    _trades = _sorted([..._trades, ...addTrades]);
    _strategies = [..._strategies, ...addStrategies];
    _watchlist = _sortWatch([..._watchlist, ...addWatch]);
    _notify();
    try {
      final journal = await backend.saveJournal(JournalData(trades: _trades, updatedAt: _updatedAt));
      _updatedAt = journal.updatedAt;
      _strategies = await backend.saveStrategies(_strategies);
      _watchlist = _sortWatch(await backend.saveWatchlist(_watchlist));
    } catch (error) {
      _trades = previousTrades;
      _updatedAt = previousUpdatedAt;
      _strategies = previousStrategies;
      _watchlist = previousWatchlist;
      importing = false;
      _notify();
      showToast('Could not load the sample vault: $error', tone: 'error');
      return;
    }
    importing = false;
    _notify();
    final parts = <String>[
      if (addTrades.isNotEmpty) '${addTrades.length} trades',
      if (addStrategies.isNotEmpty) '${addStrategies.length} strategies',
      if (addWatch.isNotEmpty) '${addWatch.length} watchlist stocks',
    ];
    showToast('Sample vault loaded: ${parts.join(', ')}.');
    await _rescheduleAll();
  }

  /// Deletes every trade, strategy, watchlist stock, screenshot and preference
  /// on this device, cancels all reminders and returns to a fresh empty vault.
  Future<bool> deleteAllData() async {
    if (deletingAll || importing) return false;
    deletingAll = true;
    _notify();
    try {
      // End any running sync first so a transfer cannot write data back in.
      final engine = _syncEngine;
      if (engine != null) {
        try {
          await engine.cancel();
        } catch (_) {}
      }
      await backend.deleteAllData();
      await notifications.cancelAll();
      _trades = const [];
      _updatedAt = DateTime.now().toUtc().toIso8601String();
      _strategies = const [];
      _watchlist = const [];
      _settings = defaultSettings();
      tab = 0;
      scope = 'month';
      focusKey = null;
      cursorMonth = DateTime(DateTime.now().year, DateTime.now().month);
      analysisRangeIndex = 0;
      reminderFocusItemId = null;
      showToast('All data deleted. You are starting fresh.');
      return true;
    } catch (error) {
      showToast('Could not delete all data: $error', tone: 'error');
      return false;
    } finally {
      deletingAll = false;
      _notify();
    }
  }

  List<Trade> _sortWatchTrades(List<Trade> input) {
    final indexed = [for (var i = 0; i < input.length; i++) (i, input[i])];
    indexed.sort((a, b) {
      final c = a.$2.date.compareTo(b.$2.date);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final item in indexed) item.$2];
  }

  // --------------------------------------------------------------- PDFs

  Future<void> _runPdf(String fileName, Future<Uint8List> Function() build) async {
    if (pdfBusy) return;
    pdfBusy = true;
    _notify();
    try {
      final bytes = await build();
      final result = await backend.sharePdf(fileName, bytes);
      showToast(result.message, tone: result.ok ? 'success' : 'error');
    } catch (error) {
      showToast('PDF failed: $error', tone: 'error');
    } finally {
      pdfBusy = false;
      _notify();
    }
  }

  String _safeFileName(String value) => value.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();

  Future<void> shareTradePdf(Trade trade) => _runPdf(
        'Vault Trade - Trade - ${_safeFileName(trade.symbol)} - ${trade.date}.pdf',
        () => buildTradePdf(trade, fmt, readScreenshot: backend.readScreenshot),
      );

  Future<void> sharePeriodPdf(String title, List<Trade> list, {String? dayKey}) => _runPdf(
        dayKey != null ? 'Vault Trade - Trading Day - $dayKey.pdf' : 'Vault Trade - ${_safeFileName(title)}.pdf',
        () => buildPeriodPdf(title: title, trades: list, fmt: fmt, dayKey: dayKey, readScreenshot: backend.readScreenshot),
      );

  Future<void> sharePlaybookPdf(Strategy strategy) => _runPdf(
        'Vault Trade - ${_safeFileName(strategy.displayName)} - Strategy.pdf',
        () => buildPlaybookPdf(strategy, readScreenshot: backend.readScreenshot),
      );

  Future<void> shareWatchlistPdf({WatchItem? item}) => _runPdf(
        item == null ? 'Vault Trade - Watchlist.pdf' : 'Vault Trade - Watchlist - ${_safeFileName(item.symbol)}.pdf',
        () => item == null
            ? buildWatchlistListPdf(_watchlist, fmt, readScreenshot: backend.readScreenshot)
            : buildWatchItemPdf(item, fmt, readScreenshot: backend.readScreenshot),
      );

  Future<void> shareAnalysisPdf(AnalysisRange range) => _runPdf(
        'Vault Trade - All-Time Analysis - ${range.label}.pdf',
        () async {
          final model = analyzeTrades(_trades, range, DateTime.now(), fmt);
          return buildAnalysisPdf(model, fmt);
        },
      );

  // --------------------------------------------------------------- sync

  Future<void> startSyncLan() async {
    if (!syncReady) return;
    await syncEngine.startLan(syncSettings: true);
  }

  Future<void> startSyncQrHost() async {
    if (!syncReady) return;
    await syncEngine.startQrHost(syncSettings: true);
  }

  @override
  Future<({SyncSnapshot snapshot, SyncManifest manifest})> buildLocal(bool syncSettings) async {
    final snapshot = await buildSyncSnapshot(
      journal: JournalData(trades: _trades, updatedAt: _updatedAt),
      settings: _settings,
      strategies: _strategies,
      watchlist: _watchlist,
      readScreenshot: backend.readScreenshot,
      newName: (ext) => '${uuidV4()}.$ext',
    );
    final manifest = buildManifest(snapshot, device, syncSettings: syncSettings);
    return (snapshot: snapshot, manifest: manifest);
  }

  @override
  Future<SyncApplied> applyIncoming(SyncApplyInput input) async {
    final store = <String, String>{};
    var stored = 0;
    for (final entry in input.media.entries) {
      final url = await backend.saveImportedScreenshot(entry.key, entry.value);
      if (url != null) {
        store[entry.key] = url;
        stored++;
      }
    }
    final outcome = mergeSyncVault(
      localJournal: JournalData(trades: _trades, updatedAt: _updatedAt),
      localSettings: _settings,
      localStrategies: _strategies,
      localWatchlist: _watchlist,
      incomingDocs: input.docs,
      incomingMedia: input.media,
      remoteManifest: input.remoteManifest,
      localDevice: device,
      mediaUrl: (name) => store[name] ?? 'vt-media://screenshots/$name',
      choices: input.choices,
    );
    final previousTrades = _trades;
    final previousUpdatedAt = _updatedAt;
    final previousStrategies = _strategies;
    final previousWatchlist = _watchlist;
    final previousSettings = _settings;
    _trades = _sorted(outcome.journal.trades);
    _updatedAt = outcome.journal.updatedAt;
    _strategies = outcome.strategies;
    _watchlist = _sortWatch(outcome.watchlist);
    final settingsApplied = input.docs.containsKey('settings');
    _settings = outcome.settings;
    _notify();
    try {
      await backend.saveVault(
        journal: JournalData(trades: _trades, updatedAt: _updatedAt),
        settings: _settings,
        strategies: _strategies,
        watchlist: _watchlist,
      );
    } catch (error) {
      _trades = previousTrades;
      _updatedAt = previousUpdatedAt;
      _strategies = previousStrategies;
      _watchlist = previousWatchlist;
      _settings = previousSettings;
      _notify();
      showToast('Sync changes could not be saved: $error', tone: 'error');
      return const SyncApplied();
    }
    await _rescheduleAll();
    _notify();
    return SyncApplied(
      trades: outcome.addedTrades + outcome.updatedTrades,
      strategies: outcome.addedStrategies + outcome.updatedStrategies,
      watchlist: outcome.addedWatchlist + outcome.updatedWatchlist,
      screenshots: stored,
      settingsApplied: settingsApplied,
    );
  }

  // -------------------------------------------------------------- navigation

  void setTab(int index) {
    if (index == tab) return;
    if (index == 4 && !_settings.watchlist) {
      tab = 0;
    } else {
      tab = index;
    }
    _notify();
  }

  void setAnalysisRange(int index) {
    final safe = index.clamp(0, AnalysisRange.values.length - 1);
    if (safe == analysisRangeIndex) return;
    analysisRangeIndex = safe;
    _notify();
  }

  void setScope(String next) {
    if (scope == next) return;
    scope = next;
    _notify();
  }

  void shiftMonth(int delta) {
    cursorMonth = DateTime(cursorMonth.year, cursorMonth.month + delta);
    scope = 'month';
    focusKey = null;
    _notify();
  }

  void goToToday() {
    final now = DateTime.now();
    cursorMonth = DateTime(now.year, now.month);
    scope = 'month';
    focusKey = null;
    _notify();
  }

  void jumpToDay(String date) {
    final parsed = dateFromKey(date);
    tab = 0;
    cursorMonth = DateTime(parsed.year, parsed.month);
    scope = 'day:$date';
    focusKey = date;
    jumpNonce += 1;
    _notify();
  }

  void focusDay(String date) {
    final parsed = dateFromKey(date);
    cursorMonth = DateTime(parsed.year, parsed.month);
    scope = 'day:$date';
    focusKey = date;
    _notify();
  }

  /// Focuses the month-grid week row that contains [anyDayKey].
  void focusWeek(String anyDayKey) {
    final parsed = dateFromKey(anyDayKey);
    cursorMonth = DateTime(parsed.year, parsed.month);
    focusKey = anyDayKey;
    scope = 'week';
    _notify();
  }

  String? get selectedDayKey => scope.startsWith('day:') ? scope.substring(4) : null;

  String get weekFocusKey {
    final day = selectedDayKey;
    if (day != null) return day;
    if (focusKey != null) return focusKey!;
    final today = DateTime.now();
    if (today.year == cursorMonth.year && today.month == cursorMonth.month) return todayKey();
    return '${cursorMonth.year}-${cursorMonth.month.toString().padLeft(2, '0')}-15';
  }

  String get scopeOption {
    if (scope == 'all') return 'all';
    if (scope == 'week') return 'week';
    if (scope == 'month') return 'month';
    return 'day';
  }

  void setScopeOption(String option) {
    switch (option) {
      case 'all':
        scope = 'all';
      case 'month':
        scope = 'month';
      case 'week':
        final key = weekFocusKey;
        final parsed = dateFromKey(key);
        cursorMonth = DateTime(parsed.year, parsed.month);
        focusKey = key;
        scope = 'week';
      case 'day':
        final day = selectedDayKey ?? todayKey();
        focusDay(day);
        return;
    }
    _notify();
  }

  List<Trade> tradesForDay(String date) => _trades.where((trade) => trade.date == date).toList();

  List<Trade> tradesForWeek(String anyDayKey) {
    final start = weekStartOf(dateFromKey(anyDayKey));
    final keys = [for (var i = 0; i < 7; i++) dateKey(DateTime(start.year, start.month, start.day + i))];
    final set = keys.toSet();
    return _trades.where((trade) => set.contains(trade.date)).toList();
  }

  /// Trades in the month-grid week row that contains [anyDayKey]. Mirrors the
  /// desktop week rollup: only days inside the shown month count.
  List<Trade> tradesForWeekInMonth(DateTime month, String anyDayKey) {
    final day = dateFromKey(anyDayKey);
    final start = weekStartOf(day);
    final end = weekEndOf(day);
    final monthStart = DateTime(month.year, month.month, 1);
    final monthEnd = DateTime(month.year, month.month + 1, 0);
    final fromKey = dateKey(start.isBefore(monthStart) ? monthStart : start);
    final toKey = dateKey(end.isAfter(monthEnd) ? monthEnd : end);
    return _trades.where((trade) => trade.date.compareTo(fromKey) >= 0 && trade.date.compareTo(toKey) <= 0).toList();
  }

  List<Trade> get scopedTrades {
    switch (scope) {
      case 'month':
        return tradesForMonth(_trades, cursorMonth.year, cursorMonth.month);
      case 'week':
        return tradesForWeekInMonth(cursorMonth, weekFocusKey);
      case 'all':
        return _trades;
      default:
        final day = selectedDayKey;
        return day == null ? _trades : tradesForDay(day);
    }
  }

  String get scopeOptionLabel => switch (scopeOption) {
        'all' => 'All time',
        'week' => 'Week',
        'day' => 'Day',
        _ => 'Month',
      };

  String get scopePeriodLabel {
    final count = scopedTrades.length;
    final tradesLabel = '$count trade${count == 1 ? '' : 's'}';
    switch (scope) {
      case 'month':
        return '${monthTitle(cursorMonth)} · $tradesLabel';
      case 'week':
        final key = weekFocusKey;
        final day = dateFromKey(key);
        MonthWeek? row;
        for (final week in monthWeekRollups(cursorMonth.year, cursorMonth.month)) {
          if (key.compareTo(week.startKey) >= 0 && key.compareTo(week.endKey) <= 0) {
            row = week;
            break;
          }
        }
        final index = row?.index ?? monthWeekIndex(day, cursorMonth.year, cursorMonth.month);
        final range = row?.range ?? weekRangeLabel(day);
        return 'Week $index · $range';
      case 'all':
        return 'All time · $tradesLabel';
      default:
        final day = selectedDayKey;
        return '${day == null ? 'All time' : focusDayLabel(day)} · $tradesLabel';
    }
  }

  List<WatchItem> get upcomingReminders {
    final list = _watchlist.where((w) => w.reminderOn).toList();
    list.sort((a, b) {
      final sa = parseReminderSlot(a.reminderDate, a.reminderTime);
      final sb = parseReminderSlot(b.reminderDate, b.reminderTime);
      if (sa == null && sb == null) return a.symbol.compareTo(b.symbol);
      if (sa == null) return 1;
      if (sb == null) return -1;
      return sa.at.compareTo(sb.at);
    });
    return list;
  }

}
