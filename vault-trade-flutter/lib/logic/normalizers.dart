// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import '../models/models.dart';
import 'defaults.dart';

final RegExp _safeUrlRe = RegExp(
  r'^(?:vt-media://screenshots/[a-z0-9._-]+\.(?:png|jpg|jpeg|webp)|screenshots/[a-z0-9._-]+\.(?:png|jpg|jpeg|webp)|data:image/(?:png|jpeg|webp);base64,[a-z0-9+/=]+)$',
  caseSensitive: false,
);

bool isSafeImageUrl(String url) {
  if (url.isEmpty || url.length > 12000000) return false;
  return _safeUrlRe.hasMatch(url) && !url.contains('..');
}

String _clean(Object? value, int limit) {
  if (value is! String) return '';
  return value.substring(0, value.length > limit ? limit : value.length);
}

String _option(List<String> list, Object? value, String fallback) =>
    value is String && list.contains(value) ? value : fallback;

Strategy? normalizeStrategy(Object? input) {
  if (input is! Map) return null;
  final raw = Map<String, dynamic>.from(input);
  final profile = <StrategyProfileRow>[];
  if (raw['profile'] is List) {
    for (final entry in (raw['profile'] as List).take(12)) {
      if (entry is! Map) continue;
      profile.add(StrategyProfileRow(k: _clean(entry['k'], 80), v: _clean(entry['v'], 160)));
    }
  }
  final shots = <StrategyScreenshot>[];
  if (raw['screenshots'] is List) {
    for (final entry in (raw['screenshots'] as List).take(kStrategyShotLimit)) {
      if (entry is! Map) continue;
      final url = entry['url'];
      if (url is! String) continue;
      if (url.isNotEmpty && !isSafeImageUrl(url)) continue;
      shots.add(StrategyScreenshot(url: url, caption: _clean(entry['caption'], 100)));
    }
  }
  List<String> list(String key) => _listStrings(raw[key], kStrategyListLimit, 300);
  final id = raw['id'];
  return Strategy(
    id: id is String && id.isNotEmpty && id.length <= 100 ? id : uid('strategy'),
    name: _clean(raw['name'], 120),
    thesis: _clean(raw['thesis'], 2000),
    profile: profile,
    checklist: list('checklist'),
    entry: list('entry'),
    exit: list('exit'),
    risk: list('risk'),
    manage: list('manage'),
    nogo: list('nogo'),
    mind: list('mind'),
    review: list('review'),
    screenshots: shots,
  );
}

List<Strategy> normalizeStrategies(Object? raw) {
  if (raw is Map && raw['strategies'] is List) return normalizeStrategies(raw['strategies']);
  if (raw is! List) return [];
  final out = <Strategy>[];
  for (final entry in raw.take(kStrategyLimit)) {
    final item = normalizeStrategy(entry);
    if (item != null) out.add(item);
  }
  return out;
}

List<String> _listStrings(Object? raw, int count, int itemLimit) {
  if (raw is! List) return <String>[];
  return [for (final entry in raw.take(count)) _clean(entry, itemLimit)];
}

final RegExp _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final RegExp _timeRe = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
final RegExp _slotRe = RegExp(r'^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d$');

String _pattern(Object? value, RegExp pattern) {
  final text = value is String ? value.trim() : '';
  return pattern.hasMatch(text) ? text : '';
}

WatchItem? normalizeWatchItem(Object? input) {
  if (input is! Map) return null;
  final raw = Map<String, dynamic>.from(input);
  final symbol = _clean(raw['symbol'], 16).trim().toUpperCase();
  if (symbol.isEmpty) return null;
  final id = raw['id'];
  final createdAt = raw['createdAt'] is String && DateTime.tryParse(raw['createdAt']) != null
      ? raw['createdAt'] as String
      : DateTime.now().toUtc().toIso8601String();
  final triggers = <WatchTrigger>[];
  if (raw['triggers'] is List) {
    for (final entry in (raw['triggers'] as List).take(kWatchTriggerLimit)) {
      if (entry is! Map) continue;
      final t = _clean(entry['t'], 200).trim();
      if (t.isEmpty) continue;
      triggers.add(WatchTrigger(t: t, d: entry['d'] == true));
    }
  }
  final notes = <WatchNote>[];
  if (raw['notes'] is List) {
    for (final entry in (raw['notes'] as List).take(kWatchNoteLimit)) {
      if (entry is! Map) continue;
      final text = _clean(entry['text'], 1000);
      if (text.trim().isEmpty) continue;
      final at = entry['at'] is String && DateTime.tryParse(entry['at'] as String) != null
          ? entry['at'] as String
          : createdAt;
      final noteId = entry['id'];
      notes.add(WatchNote(
        id: noteId is String && noteId.isNotEmpty && noteId.length <= 100 ? noteId : uid('note'),
        at: at,
        text: text,
      ));
    }
  }
  final shots = <String>[];
  if (raw['screenshots'] is List) {
    for (final entry in (raw['screenshots'] as List).take(kWatchShotLimit)) {
      if (entry is String && isSafeImageUrl(entry)) shots.add(entry);
    }
  }
  return WatchItem(
    id: id is String && id.isNotEmpty && id.length <= 100 ? id : uid('watch'),
    symbol: symbol,
    session: _option(kWatchSessions, raw['session'], 'Pre-market'),
    status: _option(kWatchStatuses, raw['status'], 'Watching'),
    bias: _option(kWatchBiases, raw['bias'], 'Neutral'),
    catalyst: _option(kWatchCatalysts, raw['catalyst'], 'None'),
    entry: _clean(raw['entry'], 24),
    exit: _clean(raw['exit'], 24),
    stop: _clean(raw['stop'], 24),
    target: _clean(raw['target'], 24),
    reviewDate: _clean(raw['reviewDate'], 40),
    thesis: _clean(raw['thesis'], 2000),
    triggers: triggers,
    notes: notes,
    screenshots: shots,
    pinned: raw['pinned'] == true,
    reminderOn: raw['reminderOn'] == true,
    reminderDate: _pattern(raw['reminderDate'], _dateRe),
    reminderTime: _pattern(raw['reminderTime'], _timeRe),
    reminderNote: _clean(raw['reminderNote'], 200),
    reminderFiredFor: _pattern(raw['reminderFiredFor'], _slotRe),
    createdAt: createdAt,
  );
}

List<WatchItem> normalizeWatchlist(Object? raw) {
  if (raw is Map) {
    if (raw['items'] is List) return normalizeWatchlist(raw['items']);
    if (raw['watchlist'] is List) return normalizeWatchlist(raw['watchlist']);
    return [];
  }
  if (raw is! List) return [];
  final out = <WatchItem>[];
  for (final entry in raw.take(kWatchLimit)) {
    final item = normalizeWatchItem(entry);
    if (item != null) out.add(item);
  }
  return out;
}

