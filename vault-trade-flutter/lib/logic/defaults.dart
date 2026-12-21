// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:math';

import '../models/models.dart';
import 'currencies.dart';
import 'rr.dart';

final Random _random = Random.secure();

/// A lowercase RFC 4122 version 4 identifier, e.g. `3f2a...`.
String uuidV4() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String uid([String prefix = 'id']) => '${prefix}_${uuidV4()}';

String _pad2(int value) => value.toString().padLeft(2, '0');

String dateKey(DateTime date) => '${date.year}-${_pad2(date.month)}-${_pad2(date.day)}';

String todayKey() => dateKey(DateTime.now());

double round2(num value) => (value * 100).round() / 100;

const int kSavedSymbolLimit = 60;
final RegExp savedSymbolPattern = RegExp(r'^[A-Z0-9.-]{1,12}$');

/// Uppercases, dedupes and sorts the saved-symbol list from settings.json.
List<String> normalizeSavedSymbols(Object? input) {
  if (input is! List) return const [];
  final out = <String>[];
  for (final value in input) {
    if (out.length >= kSavedSymbolLimit) break;
    if (value is! String) continue;
    final symbol = value.trim().toUpperCase();
    if (!savedSymbolPattern.hasMatch(symbol) || out.contains(symbol)) continue;
    out.add(symbol);
  }
  out.sort();
  return out;
}

Settings defaultSettings() => const Settings(theme: 'light', currency: 'USD', watchlist: true, savedSymbols: []);

final RegExp _timeRe = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
final RegExp _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final RegExp _screenshotRe = RegExp(
  r'^(?:vt-media://screenshots/[a-f0-9-]+\.(?:png|jpg|webp)|screenshots/[a-z0-9._-]+\.(?:png|jpe?g|webp)|data:image/(?:png|jpeg|webp);base64,[a-z0-9+/=]+)$',
  caseSensitive: false,
);

/// Only images the app itself wrote are accepted, so an imported or
/// hand-edited journal cannot turn a trade into a request to an external host.
List<String>? _screenshotsFrom(Map<String, dynamic> raw) {
  final dynamic source = raw['screenshots'] is List
      ? raw['screenshots']
      : (raw['screenshot'] is String && (raw['screenshot'] as String).isNotEmpty
          ? [raw['screenshot']]
          : const []);
  final out = <String>[];
  if (source is List) {
    for (final value in source) {
      if (out.length >= 200) break;
      if (value is! String || value.isEmpty || value.length > 12000000) continue;
      if (!_screenshotRe.hasMatch(value)) continue;
      out.add(value);
    }
  }
  return out.isEmpty ? null : out;
}

double? _numOrNull(Object? value) {
  if (value is num && value.isFinite) return value.toDouble();
  return null;
}

/// Converts a legacy or hand-edited trade into the current long-only shape.
/// Mirrors normalizeTrade() in the desktop app's shared/defaults.ts.
Trade? normalizeTrade(Object? input) {
  if (input is! Map) return null;
  final raw = Map<String, dynamic>.from(input);
  final symbol = raw['symbol'] is String ? (raw['symbol'] as String).trim().toUpperCase() : '';
  final date =
      raw['date'] is String && _dateRe.hasMatch(raw['date'] as String) ? raw['date'] as String : '';
  final entryPrice = _numOrNull(raw['entryPrice']) ?? 0;
  if (symbol.isEmpty || date.isEmpty || entryPrice <= 0) return null;

  final rawShares = _numOrNull(raw['shares']);
  final int? shares = rawShares != null && rawShares > 0 ? rawShares.round() : null;

  final rawStop = _numOrNull(raw['stopLoss']);
  final double? stopLoss =
      rawStop != null && rawStop > 0 && rawStop < entryPrice ? round2(rawStop) : null;

  final takeProfits = <double>[];
  if (raw['takeProfits'] is List) {
    for (final value in raw['takeProfits'] as List) {
      final numValue = _numOrNull(value);
      if (numValue != null && numValue > entryPrice) takeProfits.add(round2(numValue));
    }
    takeProfits.sort();
    if (takeProfits.length > 10) takeProfits.removeRange(10, takeProfits.length);
  }

  final storedExitPrice = _numOrNull(raw['exitPrice']) ?? 0;
  // The highest take profit is the trade's exit. Older journals still carry a
  // stored exit price, so it remains the fallback when no target exists.
  final exitPrice = takeProfits.isNotEmpty ? takeProfits.last : storedExitPrice;
  if (exitPrice <= 0) return null;

  final longResult = round2((exitPrice - entryPrice) * (shares ?? 0));
  final rawResult = _numOrNull(raw['result']);
  final result = rawResult != null ? round2(rawResult) : longResult;

  final rawPct = _numOrNull(raw['percentage']);
  final double? percentage =
      rawPct != null ? round2(rawPct.clamp(0, 100).toDouble()) : null;

  List<int>? filledTargets;
  if (raw['filledTargets'] is List) {
    filledTargets = <int>[];
    for (final value in raw['filledTargets'] as List) {
      if (filledTargets.length >= 10) break;
      final numValue = _numOrNull(value);
      if (numValue != null && numValue >= 0) filledTargets.add(numValue.round());
    }
  }

  final rawId = raw['id'];
  final id = rawId is String && rawId.isNotEmpty && rawId.length <= 100
      ? rawId
      : uid('trade');

  final screenshots = _screenshotsFrom(raw);

  return Trade(
    id: id,
    date: date,
    symbol: symbol,
    entryPrice: round2(entryPrice),
    exitPrice: round2(exitPrice),
    stopLoss: stopLoss,
    takeProfits: takeProfits.isEmpty ? null : takeProfits,
    filledTargets: filledTargets,
    shares: shares,
    entryTime: raw['entryTime'] is String && _timeRe.hasMatch(raw['entryTime'] as String)
        ? raw['entryTime'] as String
        : null,
    exitTime: raw['exitTime'] is String && _timeRe.hasMatch(raw['exitTime'] as String)
        ? raw['exitTime'] as String
        : null,
    result: result,
    percentage: percentage,
    rr: normalizeRr(raw['rr']),
    notes: raw['notes'] is String
        ? (raw['notes'] as String).substring(0, min(500, (raw['notes'] as String).length))
        : '',
    screenshots: screenshots,
  );
}

JournalData normalizeJournal(Map<String, dynamic>? journal) {
  final source = journal?['trades'] is List ? journal!['trades'] as List : const <dynamic>[];
  final trades = <Trade>[];
  for (final entry in source) {
    final trade = normalizeTrade(entry);
    if (trade != null) trades.add(trade);
  }
  final updatedAt = journal?['updatedAt'];
  return JournalData(
    trades: trades,
    updatedAt: updatedAt is String && updatedAt.isNotEmpty
        ? updatedAt
        : DateTime.now().toUtc().toIso8601String(),
  );
}

Settings? safeSettings(Object? input) {
  if (input is! Map) return null;
  final theme = input['theme'];
  final currency = input['currency'];
  if (theme != 'dark' && theme != 'light') return null;
  if (!isCurrencyCode(currency)) return null;
  return Settings(
    theme: theme as String,
    currency: (currency as String).toUpperCase(),
    watchlist: input['watchlist'] != false,
    savedSymbols: normalizeSavedSymbols(input['savedSymbols']),
  );
}

