// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trade_flutter/logic/all_time_analysis.dart';
import 'package:vault_trade_flutter/logic/defaults.dart';
import 'package:vault_trade_flutter/logic/format.dart';
import 'package:vault_trade_flutter/logic/normalizers.dart';
import 'package:vault_trade_flutter/logic/pdf_reports.dart';
import 'package:vault_trade_flutter/logic/reminders.dart';
import 'package:vault_trade_flutter/logic/sync_crypto.dart';
import 'package:vault_trade_flutter/logic/sync_protocol.dart';
import 'package:vault_trade_flutter/logic/sync_uri.dart';
import 'package:vault_trade_flutter/logic/vault_transfer.dart';
import 'package:vault_trade_flutter/models/models.dart';

Map<String, dynamic> tradeJson({
  String id = 't1',
  String date = '2026-12-01',
  String symbol = 'AAPL',
  num entry = 100,
  num? exit = 110,
  num? stop = 95,
  List<num>? targets,
  num? result,
  num? shares,
  num? percentage,
  String? rr,
  String? notes,
  List<String>? screenshots,
}) {
  return <String, dynamic>{
    'id': id,
    'date': date,
    'symbol': symbol,
    'entryPrice': entry,
    'exitPrice': ?exit,
    'stopLoss': ?stop,
    'takeProfits': ?targets,
    'result': ?result,
    'percentage': ?percentage,
    'shares': ?shares,
    'rr': ?rr,
    'notes': ?notes,
    'screenshots': ?screenshots,
  };
}

Trade makeTrade({
  String id = 't',
  String date = '2026-12-01',
  String symbol = 'AAPL',
  double entry = 100,
  double exit = 105,
  double? stop,
  List<double>? targets,
  int? shares,
  double result = 0,
  double? percentage,
  String? rr,
  String notes = '',
  String? entryTime,
  List<String>? screenshots,
}) {
  return Trade(
    id: id,
    date: date,
    symbol: symbol,
    entryPrice: entry,
    exitPrice: exit,
    stopLoss: stop,
    takeProfits: targets,
    shares: shares,
    entryTime: entryTime,
    result: result,
    percentage: percentage,
    rr: rr,
    notes: notes,
    screenshots: screenshots,
  );
}

Strategy makeStrategy({String id = 's1', String name = 'Breakout', List<StrategyScreenshot> screenshots = const []}) {
  return Strategy(
    id: id,
    name: name,
    thesis: 'Buy strength after a tight base.',
    profile: const [StrategyProfileRow(k: 'Markets', v: 'US equities')],
    checklist: const ['Trend up', 'Volume confirms'],
    entry: const ['Break above range high'],
    exit: const ['Take profit at 2R'],
    risk: const ['Risk 1% per trade'],
    manage: const ['Move stop to breakeven'],
    nogo: const ['Choppy open'],
    mind: const ['No revenge trades'],
    review: const ['Journal the screenshot'],
    screenshots: screenshots,
  );
}

WatchItem makeWatch({
  String id = 'w1',
  String symbol = 'NVDA',
  bool reminderOn = true,
  String reminderDate = '2026-12-19',
  String reminderTime = '09:30',
  String reminderFiredFor = '',
  String thesis = 'Watching the opening range.',
}) {
  return WatchItem(
    id: id,
    symbol: symbol,
    session: 'Pre-market',
    status: 'Watching',
    bias: 'Bullish',
    catalyst: 'Earnings',
    entry: '120',
    exit: '118',
    stop: '115',
    target: '135',
    reviewDate: '',
    thesis: thesis,
    triggers: const [WatchTrigger(t: 'Holds VWAP'), WatchTrigger(t: 'Breaks premarket high', d: true)],
    notes: const [],
    screenshots: const [],
    pinned: false,
    reminderOn: reminderOn,
    reminderDate: reminderDate,
    reminderTime: reminderTime,
    reminderNote: 'Check the open',
    reminderFiredFor: reminderFiredFor,
    createdAt: '2026-12-18T10:00:00.000Z',
  );
}

Future<({SyncSnapshot snapshot, SyncManifest manifest})> snapshotFor({
  required DeviceInfo device,
  required String updatedAt,
  required List<Trade> trades,
  Settings settings = const Settings(),
  List<Strategy> strategies = const [],
  List<WatchItem> watchlist = const [],
  Map<String, Uint8List> screenshots = const {},
  bool syncSettings = true,
}) async {
  final journal = JournalData(trades: trades, updatedAt: updatedAt);
  final snapshot = await buildSyncSnapshot(
    journal: journal,
    settings: settings,
    strategies: strategies,
    watchlist: watchlist,
    readScreenshot: (url) async => screenshots[url],
    newName: (ext) => 'generated.$ext',
    now: DateTime.utc(2026, 12, 19),
  );
  return (
    snapshot: snapshot,
    manifest: buildManifest(snapshot, device, syncSettings: syncSettings, now: DateTime.utc(2026, 12, 19)),
  );
}

class _MemoryChannel implements SyncChannel {
  _MemoryChannel(this.initiatorCipher, this.responderCipher, this.responder);
  final EnvelopeCipher initiatorCipher;
  final EnvelopeCipher responderCipher;
  final SyncResponder responder;

  @override
  Future<Map<String, dynamic>> call(String kind, String type, [Map<String, dynamic> payload = const {}]) async {
    final outgoing = await initiatorCipher.seal(kind, {'type': type, ...payload});
    final opened = await responderCipher.open(outgoing.toJson(), kind);
    Map<String, dynamic> reply;
    try {
      reply = await responder.handle(opened);
    } catch (error) {
      reply = {'ok': false, 'error': '$error'};
    }
    final incoming = await responderCipher.seal(kind, reply);
    return initiatorCipher.open(incoming.toJson(), kind);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('normalizers', () {
    test('keeps a full long trade and derives the exit from the highest target', () {
      final trade = normalizeTrade({
        'id': 'trade_1',
        'date': '2026-12-16',
        'symbol': ' aapl ',
        'entryPrice': 100.126,
        'stopLoss': 95.004,
        'exitPrice': 999,
        'takeProfits': [120, 105.555, 95, 'bad', 115],
        'shares': 10.4,
        'result': 210.5,
        'percentage': 64.126,
        'rr': '1 / 2.5',
        'entryTime': '09:35',
        'exitTime': '25:00',
        'filledTargets': [0, -1, 1.4],
        'notes': 'Breakout retest',
        'screenshots': ['vt-media://screenshots/abc-123.png', 'https://evil.example/x.png'],
      })!;
      expect(trade.symbol, 'AAPL');
      expect(trade.entryPrice, 100.13);
      expect(trade.stopLoss, 95.0);
      expect(trade.takeProfits, [105.56, 115.0, 120.0]);
      expect(trade.exitPrice, 120.0);
      expect(trade.shares, 10);
      expect(trade.result, 210.5);
      expect(trade.percentage, 64.13);
      expect(trade.rr, '1:2.5');
      expect(trade.entryTime, '09:35');
      expect(trade.exitTime, isNull);
      expect(trade.filledTargets, [0, 1]);
      expect(trade.notes, 'Breakout retest');
      expect(trade.screenshots, ['vt-media://screenshots/abc-123.png']);
    });

    test('falls back to the stored exit price and computes the long result', () {
      final trade = normalizeTrade(tradeJson(entry: 50, exit: 55, stop: 48, shares: 10, result: 50, percentage: 10))!;
      expect(trade.takeProfits, isNull);
      expect(trade.exitPrice, 55.0);
      expect(trade.result, 50.0);
      expect(trade.percentage, 10.0);
    });

    test('rejects a trade with no symbol and a bad date', () {
      expect(normalizeTrade({'symbol': '   ', 'date': '2026-12-01'}), isNull);
      final trade = normalizeTrade({'symbol': 'MSFT', 'date': '12/01/2026', 'entryPrice': 10});
      expect(trade, isNull);
    });

    test('normalizes strategies and enforces list and screenshot limits', () {
      final raw = <String, dynamic>{
        'name': 'A' * 200,
        'profile': [for (var i = 0; i < 20; i++) {'k': 'k$i', 'v': 'v$i'}],
        'checklist': [for (var i = 0; i < 30; i++) 'check $i'],
        'screenshots': [
          {'url': 'https://bad.example/a.png', 'caption': 'bad'},
          {'url': 'vt-media://screenshots/good.png', 'caption': 'good'},
        ],
      };
      final strategy = normalizeStrategy(raw)!;
      expect(strategy.name.length, 120);
      expect(strategy.profile.length, 12);
      expect(strategy.checklist.length, kStrategyListLimit);
      expect(strategy.screenshots.length, 1);
      expect(strategy.screenshots.single.url, 'vt-media://screenshots/good.png');
      expect(normalizeStrategy('nope'), isNull);
    });

    test('normalizes watchlist items and keeps reminder limits valid', () {
      final item = normalizeWatchItem({
        'symbol': ' nvda ',
        'session': 'Unknown',
        'status': 'Watching',
        'bias': 'Bullish',
        'entry': '123.45',
        'triggers': [for (var i = 0; i < 40; i++) {'t': 'trigger $i'}, {'t': '   '}],
        'notes': [{'text': 'note one'}, {'text': '   '}],
        'reminderOn': true,
        'reminderDate': '2026-12-19',
        'reminderTime': '9:30',
        'reminderFiredFor': 'garbage',
        'screenshots': ['vt-media://screenshots/a.png', 'javascript:alert(1)'],
      })!;
      expect(item.symbol, 'NVDA');
      expect(item.session, 'Pre-market');
      expect(item.triggers.length, kWatchTriggerLimit);
      expect(item.notes.length, 1);
      expect(item.reminderTime, '');
      expect(item.reminderFiredFor, '');
      expect(item.screenshots, ['vt-media://screenshots/a.png']);
      expect(normalizeWatchItem({'symbol': '   '}), isNull);
    });
  });

  group('reminders', () {
    test('parses valid slots and rejects impossible dates', () {
      final slot = parseReminderSlot('2026-12-19', '09:30')!;
      expect(slot.key, '2026-12-19T09:30');
      expect(slot.at, DateTime(2026, 12, 19, 9, 30));
      expect(parseReminderSlot('2026-02-31', '09:30'), isNull);
      expect(parseReminderSlot('2026-12-19', '24:00'), isNull);
      expect(parseReminderSlot('1999-01-01', '09:30'), isNull);
    });

    test('returns only enabled reminders inside the five minute grace window', () {
      final now = DateTime(2026, 12, 19, 9, 33);
      final due = makeWatch(id: 'due');
      final fired = makeWatch(id: 'fired', reminderFiredFor: '2026-12-19T09:30');
      final off = makeWatch(id: 'off', reminderOn: false);
      final future = makeWatch(id: 'future', reminderTime: '09:40');
      final late = makeWatch(id: 'late', reminderTime: '09:20');
      final result = dueReminders([due, fired, off, future, late], now);
      expect(result.map((r) => r.item.id), ['due']);
      expect(result.single.slot.key, '2026-12-19T09:30');
    });

    test('formats reminder text with fallbacks', () {
      final item = makeWatch();
      expect(formatReminderSlotForItem(item), 'Sat, Dec 19, 2026 at 09:30');
      expect(formatReminderSlotForItem(item, null), 'Sat, Dec 19, 2026 at 09:30');
      expect(reminderTitle(item), 'Reminder: NVDA');
      final message = reminderMessage(item);
      expect(message, contains('Bullish'));
      expect(message, contains('Check the open'));
    });

    test('merges reminder fields of the same stock the same way on both sides', () {
      final none = makeWatch(id: 'w1', reminderOn: false, reminderDate: '', reminderTime: '');
      final early = makeWatch(id: 'w1', reminderDate: '2026-12-21', reminderTime: '09:00');
      final late = makeWatch(id: 'w1', reminderDate: '2026-12-22', reminderTime: '09:00');
      expect(mergeReminderFields(none, early).reminderOn, isTrue);
      expect(mergeReminderFields(none, early).reminderDate, '2026-12-21');
      expect(mergeReminderFields(early, none).reminderDate, '2026-12-21');
      expect(mergeReminderFields(early, late).reminderDate, '2026-12-21');
      expect(mergeReminderFields(late, early).reminderDate, '2026-12-21');
      expect(mergeReminderFields(early, late).thesis, 'Watching the opening range.');
      final fired = makeWatch(id: 'w1', reminderOn: false, reminderDate: '', reminderTime: '', reminderFiredFor: '2026-12-20T09:30');
      expect(mergeReminderFields(none, fired).reminderFiredFor, '2026-12-20T09:30');
      expect(mergeReminderFields(fired, none).reminderFiredFor, '2026-12-20T09:30');
      expect(identical(mergeReminderFields(none, none), none), isTrue);
    });
  });

  group('vault transfer', () {
    test('backup zip round-trips journal, strategies, watchlist and screenshots', () async {
      final shotBytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final trade = makeTrade(id: 't1', screenshots: const ['vt-media://screenshots/trade-setup.png']);
      final strategy = makeStrategy(screenshots: const [StrategyScreenshot(url: 'vt-media://screenshots/st-setup.png', caption: 'Chart')]);
      final watch = makeWatch().copyWith(screenshots: const ['vt-media://screenshots/w-setup.png']);
      final files = await buildVaultBackup(
        journal: JournalData(trades: [trade], updatedAt: '2026-12-19T10:00:00.000Z'),
        settings: const Settings(theme: 'dark', currency: 'EUR', watchlist: true, savedSymbols: ['AAPL', 'NVDA']),
        strategies: [strategy],
        watchlist: [watch],
        readScreenshot: (url) async => shotBytes,
        appVersion: '3.0.0',
        now: DateTime.utc(2026, 12, 19),
      );
      expect(files.map((f) => f.path), containsAll(['manifest.json', 'journal.json', 'strategies.json', 'watchlist.json', 'settings.json']));
      final zip = encodeZip(files);
      final parsed = parseVaultBytes('vault-trade-backup.zip', zip);
      expect(parsed.ok, isTrue);
      expect(parsed.vault!.journal.trades.single.id, 't1');
      expect(parsed.vault!.strategies!.single.name, 'Breakout');
      expect(parsed.vault!.watchlist!.single.symbol, 'NVDA');
      expect(parsed.vault!.settings!.currency, 'EUR');
      expect(parsed.vault!.settings!.savedSymbols, ['AAPL', 'NVDA']);
      expect(parsed.vault!.media.length, 3);

      final stored = <String, Uint8List>{};
      final merged = await mergeVaultData(
        localJournal: JournalData.empty(),
        localSettings: const Settings(),
        localStrategies: const [],
        localWatchlist: const [],
        incoming: parsed.vault!,
        storeMedia: (name, bytes) async {
          stored[name] = bytes;
          return 'vt-media://screenshots/$name';
        },
      );
      expect(merged.addedTrades, 1);
      expect(merged.addedStrategies, 1);
      expect(merged.addedWatchlist, 1);
      expect(merged.settingsRestored, isTrue);
      expect(merged.settings.savedSymbols, ['AAPL', 'NVDA']);
      expect(merged.journal.trades.single.screenshots!.single, startsWith('vt-media://screenshots/'));
      expect(stored.length, 3);
    });

    test('zip import fills in a reminder for a stock already on the device', () async {
      final incoming = makeWatch(id: 'w1', reminderDate: '2026-12-22', reminderTime: '15:45');
      final files = await buildVaultBackup(
        journal: JournalData(trades: [makeTrade(id: 't1')], updatedAt: '2026-12-19T10:00:00.000Z'),
        settings: const Settings(),
        strategies: [makeStrategy()],
        watchlist: [incoming],
        readScreenshot: (url) async => null,
        appVersion: '3.1.0',
        now: DateTime.utc(2026, 12, 19),
      );
      final parsed = parseVaultBytes('backup.zip', encodeZip(files));
      expect(parsed.ok, isTrue);
      final localWatch = makeWatch(id: 'w1', reminderOn: false, reminderDate: '', reminderTime: '').copyWith(thesis: 'Local thesis');
      final merged = await mergeVaultData(
        localJournal: JournalData(trades: [makeTrade(id: 't1')], updatedAt: '2026-12-19T10:00:00.000Z'),
        localSettings: const Settings(),
        localStrategies: [makeStrategy(name: 'Local name')],
        localWatchlist: [localWatch],
        incoming: parsed.vault!,
        storeMedia: (name, bytes) async => 'vt-media://screenshots/$name',
      );
      expect(merged.addedWatchlist, 0);
      expect(merged.watchlist, hasLength(1));
      expect(merged.watchlist.single.reminderOn, isTrue);
      expect(merged.watchlist.single.reminderDate, '2026-12-22');
      expect(merged.watchlist.single.reminderTime, '15:45');
      expect(merged.watchlist.single.thesis, 'Local thesis');
      expect(merged.strategies.single.name, 'Local name');
      expect(merged.skipped, 3);
    });

    test('rejects zip path traversal and malformed archives', () {
      expect(normalizeArchivePaths({'../evil.txt': Uint8List(1)}), isNull);
      expect(normalizeArchivePaths({'/abs.txt': Uint8List(1)}), isNull);
      expect(parseVaultBytes('bad.zip', Uint8List.fromList([1, 2, 3, 4])).ok, isFalse);
      expect(parseVaultFiles({}).ok, isFalse);
    });
  });

  group('all-time analysis', () {
    test('computes totals, filters ranges and returns empty state safely', () {
      final now = DateTime(2026, 12, 19);
      final fmt = const Fmt('USD');
      final trades = [
        makeTrade(id: 'a', date: '2026-12-01', result: 100, exit: 110),
        makeTrade(id: 'b', date: '2026-12-02', result: -40, exit: 96),
        makeTrade(id: 'c', date: '2025-01-10', result: 25, exit: 102.5),
      ];
      final all = analyzeTrades(trades, AnalysisRange.all, now, fmt);
      expect(all.count, 3);
      expect(all.stats.net, closeTo(85, 0.001));
      expect(all.stats.wins, 2);
      expect(all.stats.losses, 1);
      expect(all.equity.length, 4); // opening zero point + three trades
      expect(all.equityEnd, closeTo(85, 0.001));
      expect(all.insights, isNotEmpty);

      final recent = analyzeTrades(trades, AnalysisRange.d30, now, fmt);
      expect(recent.count, 2);
      expect(recent.stats.net, closeTo(60, 0.001));

      final empty = analyzeTrades(const [], AnalysisRange.all, now, fmt);
      expect(empty.count, 0);
      expect(empty.kpis, isNotEmpty);
      expect(empty.equity.length, 1); // opening zero point only
      expect(empty.equityEnd, 0);
    });
  });

  group('sync crypto', () {
    test('derives the same shared secret on both sides and rejects bad keys', () async {
      final alice = await generateKeyPair();
      final bob = await generateKeyPair();
      expect(isPublicKey(alice.publicKey), isTrue);
      expect(alice.publicKey, isNot(bob.publicKey));
      final ab = await deriveSharedBits(alice, bob.publicKey);
      final ba = await deriveSharedBits(bob, alice.publicKey);
      expect(ab.length, 32);
      expect(ab, ba);
      expect(isPublicKey('not-a-key'), isFalse);
      await expectLater(deriveSharedBits(alice, toBase64Url(Uint8List(65)..[0] = 4)), throwsStateError);
    });

    test('matches Node prime256v1 public keys and shared secrets (known vectors)', () async {
      // Node: crypto.createECDH('prime256v1'); setPrivateKey(32 bytes of 1);
      // getPublicKey('base64url') -> uncompressed generator point.
      const alicePub = 'BGsX0fLhLEJH-Lzm5WOkQPJ3A32BLeszoPShOUXYmMKWT-NC4v4af5uO5-tKfA-eFivOM1drMV7Oy7ZAaDe_UfU';
      // Node: private scalar 2 -> public key 2G.
      const bobPub = 'BHzyexiNA09-ilI4AwS1GsPAiWnid_IbNaYLSPxHZpl4B3dVENuO0EApPZrGn3Qw27p9reY86YIpngS3nSJ4c9E';
      // Node: alice(1).computeSecret(bobPub).toString('base64url')
      const expectedSecret = 'fPJ7GI0DT36KUjgDBLUaw8CJaeJ38hs1pgtI_EdmmXg';
      expect(isPublicKey(alicePub), isTrue);
      expect(isPublicKey(bobPub), isTrue);
      expect(toBase64Url(await deriveSharedBits(SyncKeyPair(publicKey: alicePub, privateScalar: BigInt.one), bobPub)), expectedSecret);
      expect(toBase64Url(await deriveSharedBits(SyncKeyPair(publicKey: bobPub, privateScalar: BigInt.two), alicePub)), expectedSecret);
    });
  });

  group('sync URI', () {
    test('builds and parses a legacy invite with hosts and a self-hosted relay', () {
      final future = DateTime.now().millisecondsSinceEpoch + 60000;
      final invite = PairInvite(
        sid: randomToken(24),
        token: randomToken(32),
        exp: future,
        hosts: const ['192.168.1.20:47823', '[fe80::1]:47823'],
        fp: 'abcdef0123456789',
        relay: 'https://relay.example/',
      );
      final uri = buildPairUri(invite);
      expect(uri, startsWith('vaulttrade://pair?sid='));
      expect(uri, contains('&fp=${invite.fp}&h='));
      final parsed = parsePairUri(uri);
      expect(parsed.error, isNull);
      expect(parsed.invite!.sid, invite.sid);
      expect(parsed.invite!.token, invite.token);
      expect(parsed.invite!.hosts, invite.hosts);
      expect(parsed.invite!.relay, 'https://relay.example');
      expect(validatePairInvite(parsed.invite!, future - 60000), isNull);
      expect(validatePairInvite(parsed.invite!, future + 1), isNotNull);
      expect(parsePairUri('https://example.com').error, isNotNull);
      expect(parsePairUri('vaulttrade://pair?sid=abc').error, isNotNull);
    });

    test('short QR invite has only four fields and is short enough to scan fast', () {
      final future = DateTime.now().millisecondsSinceEpoch + 60000;
      final invite = PairInvite(
        sid: randomToken(16),
        token: randomToken(32),
        exp: future,
        hosts: const [],
        fp: 'abcdef0123456789abcdef0123456789',
      );
      final uri = buildPairUri(invite);
      final params = Uri.parse(uri).queryParameters.keys.toList();
      expect(params, ['sid', 'tok', 'exp', 'fp']);
      expect(uri.length, lessThanOrEqualTo(146));
      final parsed = parsePairUri(uri);
      expect(parsed.error, isNull);
      expect(parsed.invite!.hosts, isEmpty);
      expect(parsed.invite!.relay, isNull);
    });

    test('parser ignores unknown fields so newer invites still pair', () {
      const base = 'vaulttrade://pair?sid=session_compat_0001'
          '&tok=compat_token_0123456789abcdefghijklmnop'
          '&exp=1900000000000'
          '&fp=abcdef0123456789';
      for (final extra in ['&m=emqx%2Chivemq', '&v=2&zz=future', '&h=', '&m=evil&h=&mode=qr']) {
        final parsed = parsePairUri('$base$extra');
        expect(parsed.error, isNull, reason: extra);
        expect(parsed.invite!.hosts, isEmpty, reason: extra);
      }
    });

    test('parser rejects duplicate known fields and malformed values', () {
      const base = 'vaulttrade://pair?sid=session_compat_0001'
          '&tok=compat_token_0123456789abcdefghijklmnop'
          '&exp=1900000000000'
          '&fp=abcdef0123456789';
      expect(parsePairUri('$base&sid=session_compat_0002').error, 'That invite has duplicate fields.');
      expect(parsePairUri('$base&tok=compat_token_0123456789abcdefghijklmnop').error, 'That invite has duplicate fields.');
      expect(parsePairUri('$base&exp=1900000000001').error, 'That invite has duplicate fields.');
      expect(parsePairUri('$base&fp=abcdef0123456789').error, 'That invite has duplicate fields.');
      expect(parsePairUri('$base&h=1.2.3.4%3A1&h=1.2.3.4%3A2').error, 'That invite has duplicate fields.');
      expect(parsePairUri('vaulttrade://pair?sid=session_compat_0001&tok=compat_token_0123456789abcdefghijklmnop&exp=1900000000000').error, isNotNull);
      expect(parsePairUri('vaulttrade://pair?sid=session_compat_0001&tok=compat_token_0123456789abcdefghijklmnop&exp=1900000000000&fp=zzzz').error, isNotNull);
      expect(parsePairUri('$base&r=ftp%3A%2F%2Frelay.example').error, isNotNull);
      expect(parsePairUri('$base&r=https%3A%2F%2Fuser%3Apass%40relay.example').error, isNotNull);
    });
  });

  group('sync protocol', () {
    test('seals and opens envelopes and rejects replay', () async {
      final key = await deriveTokenKey('token', 'session_1234567890', 'join');
      final a = EnvelopeCipher('session_1234567890', key);
      final b = EnvelopeCipher('session_1234567890', key);
      final env = await a.seal('t', {'type': 'ping'});
      final opened = await b.open(env.toJson(), 't');
      expect(opened['type'], 'ping');
      await expectLater(b.open(env.toJson(), 't'), throwsStateError);
    });

    test('initiator and responder transfer vault data both ways', () async {
      final aliceDevice = const DeviceInfo(id: 'dev_alice', name: 'Pixel', platform: 'android');
      final bobDevice = const DeviceInfo(id: 'dev_bobby', name: 'iPhone', platform: 'ios');
      final shared = List<int>.generate(32, (i) => i);
      const sid = 'session_abcdefghijklmnop';
      const token = 'token_abcdefghijklmnopqrstuvwxyz012345';
      final transcript = buildTranscript(
        sid: sid,
        deviceA: aliceDevice,
        deviceB: bobDevice,
        pubA: 'pubA',
        pubB: 'pubB',
        exp: 1900000000000,
      );
      final key = await deriveSessionKey(shared, sid, transcript);

      Uint8List shot(int seed) => Uint8List.fromList(List<int>.generate(1200, (i) => (i + seed) & 0xff));
      final aliceShot = shot(3);
      final bobShot = shot(9);
      final aliceLocal = await snapshotFor(
        device: aliceDevice,
        updatedAt: '2026-12-19T10:00:00.000Z',
        trades: [makeTrade(id: 'alice_trade', symbol: 'AAPL', screenshots: const ['vt-media://screenshots/alice-setup.png'])],
        strategies: [makeStrategy(id: 'alice_strat', name: 'Gap and go')],
        watchlist: [makeWatch(id: 'alice_watch', symbol: 'TSLA', reminderOn: false)],
        settings: const Settings(savedSymbols: ['AAPL', 'NVDA']),
        screenshots: {'vt-media://screenshots/alice-setup.png': aliceShot},
      );
      Map<String, Uint8List> bobStagedDocs = {};
      Map<String, Uint8List> bobStagedMedia = {};
      SyncManifest? bobRemoteManifest;
      final responder = SyncResponder(
        device: bobDevice,
        token: token,
        transcript: transcript,
        buildLocal: (syncSettings) async => snapshotFor(
          device: bobDevice,
          updatedAt: '2026-12-19T09:00:00.000Z',
          trades: [makeTrade(id: 'bob_trade', symbol: 'MSFT', screenshots: const ['vt-media://screenshots/bob-setup.png'])],
          settings: const Settings(currency: 'GBP'),
          screenshots: {'vt-media://screenshots/bob-setup.png': bobShot},
          syncSettings: syncSettings,
        ),
        commit: ({required docs, required media, required remoteManifest, required syncSettings, Map<String, String> choices = const {}}) async {
          bobStagedDocs = docs;
          bobStagedMedia = media;
          bobRemoteManifest = remoteManifest;
          return SyncApplied(trades: 1, strategies: 1, watchlist: 1, screenshots: 0, settingsApplied: true);
        },
      );
      final channel = _MemoryChannel(
        EnvelopeCipher(sid, key),
        EnvelopeCipher(sid, key),
        responder,
      );

      Map<String, Uint8List> aliceIncomingDocs = {};
      Map<String, Uint8List> aliceIncomingMedia = {};
      SyncResultSummary result = const SyncResultSummary(peerName: '');
      final summary = await runInitiator(
        channel: channel,
        token: token,
        transcript: transcript,
        device: aliceDevice,
        peerName: bobDevice.name,
        syncSettings: true,
        settingsMode: 'push',
        buildLocal: () async => aliceLocal,
        applyIncoming: (input) async {
          aliceIncomingDocs = input.docs;
          aliceIncomingMedia = input.media;
          expect(input.remoteManifest.device.id, bobDevice.id);
          return const SyncApplied(trades: 1, strategies: 0, watchlist: 0, screenshots: 1, settingsApplied: true);
        },
        onProgress: (_) {},
      );
      result = summary;
      expect(result.peerName, 'iPhone');
      expect(result.sentTrades, 1);
      expect(result.receivedTrades, 1);
      expect(result.settingsApplied, isTrue);
      expect(aliceIncomingDocs.keys, contains('journal'));
      expect(aliceIncomingMedia['bob-setup.png'], bobShot);
      expect(bobStagedDocs.keys, containsAll(['journal', 'strategies', 'watchlist', 'settings']));
      final pushedSettings = safeSettings(jsonDecode(utf8.decode(bobStagedDocs['settings']!)));
      expect(pushedSettings!.savedSymbols, ['AAPL', 'NVDA']);
      expect(bobRemoteManifest!.device.id, aliceDevice.id);
      expect(bobStagedMedia['alice-setup.png'], aliceShot);
      expect(bobRemoteManifest!.media.single.name, 'alice-setup.png');

      final merged = mergeSyncVault(
        localJournal: JournalData(trades: [makeTrade(id: 'bob_trade', symbol: 'MSFT')], updatedAt: '2026-12-19T09:00:00.000Z'),
        localSettings: const Settings(currency: 'GBP'),
        localStrategies: const [],
        localWatchlist: const [],
        incomingDocs: bobStagedDocs,
        incomingMedia: bobStagedMedia,
        remoteManifest: bobRemoteManifest!,
        localDevice: bobDevice,
        mediaUrl: (name) => 'vt-media://screenshots/$name',
      );
      expect(merged.addedTrades, 1);
      expect(merged.addedStrategies, 1);
      expect(merged.addedWatchlist, 1);
      expect(merged.journal.trades.map((t) => t.id), containsAll(['bob_trade', 'alice_trade']));
      expect(merged.settings.currency, 'USD'); // settings come from the merged remote doc
      expect(merged.settings.savedSymbols, ['AAPL', 'NVDA']); // saved symbols travel with sync settings
    });

    test('sync leaves settings out of the manifest when Include settings is off', () async {
      const device = DeviceInfo(id: 'dev_tablet', name: 'Tablet', platform: 'android');
      final local = await snapshotFor(
        device: device,
        updatedAt: '2026-12-19T10:00:00.000Z',
        trades: [makeTrade(id: 't1')],
        settings: const Settings(savedSymbols: ['AAPL']),
        syncSettings: false,
      );
      expect(local.snapshot.docs.keys, contains('settings'));
      expect(local.manifest.docs.keys, isNot(contains('settings')));
    });

    test('asks per section on real conflicts and mirrors the choice to the responder', () async {
      final aliceDevice = const DeviceInfo(id: 'dev_alice', name: 'Pixel', platform: 'android');
      final bobDevice = const DeviceInfo(id: 'dev_bobby', name: 'iPhone', platform: 'ios');
      final shared = List<int>.generate(32, (i) => i);
      const sid = 'session_abcdefghijklmnop';
      const token = 'token_abcdefghijklmnopqrstuvwxyz012345';
      final transcript = buildTranscript(
        sid: sid,
        deviceA: aliceDevice,
        deviceB: bobDevice,
        pubA: 'pubA',
        pubB: 'pubB',
        exp: 1900000000000,
      );
      final key = await deriveSessionKey(shared, sid, transcript);

      final aliceJournal = JournalData(trades: [
        makeTrade(id: 'shared_trade', result: 100, notes: 'alice version'),
        makeTrade(id: 'alice_trade', symbol: 'AAPL', result: 20),
      ], updatedAt: '2026-12-19T10:00:00.000Z');
      final bobJournal = JournalData(trades: [
        makeTrade(id: 'shared_trade', result: 250, notes: 'bob version'),
        makeTrade(id: 'bob_trade', symbol: 'MSFT', result: 30),
      ], updatedAt: '2026-12-19T09:00:00.000Z');
      final aliceStrategies = [makeStrategy(id: 'shared_strat', name: 'Alice breakout'), makeStrategy(id: 'alice_strat', name: 'Alice only')];
      final bobStrategies = [makeStrategy(id: 'shared_strat', name: 'Bob breakout')];
      final aliceWatch = [makeWatch(id: 'shared_watch', symbol: 'NVDA', reminderOn: false, thesis: 'Alice thesis'), makeWatch(id: 'alice_watch', symbol: 'AMD', reminderOn: false)];
      final bobWatch = [makeWatch(id: 'shared_watch', symbol: 'NVDA', reminderOn: false, thesis: 'Bob thesis')];

      final aliceLocal = await snapshotFor(
        device: aliceDevice,
        updatedAt: '2026-12-19T10:00:00.000Z',
        trades: aliceJournal.trades,
        strategies: aliceStrategies,
        watchlist: aliceWatch,
      );
      final bobLocal = await snapshotFor(
        device: bobDevice,
        updatedAt: '2026-12-19T09:00:00.000Z',
        trades: bobJournal.trades,
        strategies: bobStrategies,
        watchlist: bobWatch,
      );

      List<SyncConflict>? seen;
      Map<String, String>? responderChoices;
      final responder = SyncResponder(
        device: bobDevice,
        token: token,
        transcript: transcript,
        buildLocal: (syncSettings) async => bobLocal,
        commit: ({required docs, required media, required remoteManifest, required syncSettings, Map<String, String> choices = const {}}) async {
          responderChoices = choices;
          return const SyncApplied(trades: 3);
        },
      );
      final channel = _MemoryChannel(EnvelopeCipher(sid, key), EnvelopeCipher(sid, key), responder);
      const choices = {'journal': 'remote', 'strategies': 'local', 'watchlist': 'remote'};
      SyncApplyInput? aliceInput;
      await runInitiator(
        channel: channel,
        token: token,
        transcript: transcript,
        device: aliceDevice,
        peerName: bobDevice.name,
        syncSettings: true,
        settingsMode: 'push',
        buildLocal: () async => aliceLocal,
        applyIncoming: (input) async {
          aliceInput = input;
          return const SyncApplied(trades: 3, strategies: 2, watchlist: 2);
        },
        onProgress: (_) {},
        resolveConflicts: (conflicts, peer) async {
          seen = conflicts;
          expect(peer, 'iPhone');
          return choices;
        },
      );
      expect(seen, isNotNull);
      expect(seen!.map((c) => c.section).toList(), ['journal', 'strategies', 'watchlist']);
      expect(seen!.first.localCount, 2);
      expect(seen!.first.remoteCount, 2);
      expect(aliceInput!.choices, choices);
      // The responder sees the same choices from its own point of view.
      expect(responderChoices, {'journal': 'local', 'strategies': 'remote', 'watchlist': 'local'});

      Map<String, Uint8List> docs(SyncSnapshot s) => s.docs;
      Map<String, Uint8List> media(SyncSnapshot s) => {for (final e in s.media.entries) e.key: e.value.bytes};
      final aliceMerged = mergeSyncVault(
        localJournal: aliceJournal,
        localSettings: const Settings(),
        localStrategies: aliceStrategies,
        localWatchlist: aliceWatch,
        incomingDocs: docs(bobLocal.snapshot),
        incomingMedia: media(bobLocal.snapshot),
        remoteManifest: bobLocal.manifest,
        localDevice: aliceDevice,
        mediaUrl: (name) => 'vt-media://screenshots/$name',
        choices: choices,
      );
      final bobMerged = mergeSyncVault(
        localJournal: bobJournal,
        localSettings: const Settings(),
        localStrategies: bobStrategies,
        localWatchlist: bobWatch,
        incomingDocs: docs(aliceLocal.snapshot),
        incomingMedia: media(aliceLocal.snapshot),
        remoteManifest: aliceLocal.manifest,
        localDevice: bobDevice,
        mediaUrl: (name) => 'vt-media://screenshots/$name',
        choices: responderChoices ?? const {},
      );

      // Journal: Bob wins the shared trade on both devices; unique trades survive.
      expect(aliceMerged.journal.trades.map((t) => t.id).toSet(), {'shared_trade', 'alice_trade', 'bob_trade'});
      expect(bobMerged.journal.trades.map((t) => t.id).toSet(), {'shared_trade', 'alice_trade', 'bob_trade'});
      expect(aliceMerged.journal.trades.firstWhere((t) => t.id == 'shared_trade').result, 250);
      expect(bobMerged.journal.trades.firstWhere((t) => t.id == 'shared_trade').result, 250);
      // Strategies: Alice wins the shared strategy on both devices; unique ones survive.
      expect(aliceMerged.strategies.map((s) => s.id).toSet(), {'shared_strat', 'alice_strat'});
      expect(bobMerged.strategies.map((s) => s.id).toSet(), {'shared_strat', 'alice_strat'});
      expect(aliceMerged.strategies.firstWhere((s) => s.id == 'shared_strat').name, 'Alice breakout');
      expect(bobMerged.strategies.firstWhere((s) => s.id == 'shared_strat').name, 'Alice breakout');
      // Watchlist: Bob wins the shared stock on both devices; unique ones survive.
      expect(aliceMerged.watchlist.map((w) => w.id).toSet(), {'shared_watch', 'alice_watch'});
      expect(bobMerged.watchlist.map((w) => w.id).toSet(), {'shared_watch', 'alice_watch'});
      expect(aliceMerged.watchlist.firstWhere((w) => w.id == 'shared_watch').thesis, 'Bob thesis');
      expect(bobMerged.watchlist.firstWhere((w) => w.id == 'shared_watch').thesis, 'Bob thesis');
    });

    test('identical sections with different journal timestamps skip the conflict prompt', () async {
      final aliceDevice = const DeviceInfo(id: 'dev_alice', name: 'Pixel', platform: 'android');
      final bobDevice = const DeviceInfo(id: 'dev_bobby', name: 'iPhone', platform: 'ios');
      final shared = List<int>.generate(32, (i) => i);
      const sid = 'session_abcdefghijklmnop';
      const token = 'token_abcdefghijklmnopqrstuvwxyz012345';
      final transcript = buildTranscript(sid: sid, deviceA: aliceDevice, deviceB: bobDevice, pubA: 'pubA', pubB: 'pubB', exp: 1900000000000);
      final key = await deriveSessionKey(shared, sid, transcript);
      final trades = [makeTrade(id: 'same', result: 40)];
      final strategies = [makeStrategy()];
      final watch = [makeWatch(reminderOn: false)];
      final aliceLocal = await snapshotFor(device: aliceDevice, updatedAt: '2026-12-19T10:00:00.000Z', trades: trades, strategies: strategies, watchlist: watch);
      final bobLocal = await snapshotFor(device: bobDevice, updatedAt: '2026-12-19T08:00:00.000Z', trades: trades, strategies: strategies, watchlist: watch);
      expect(aliceLocal.manifest.docs['journal']!.sha256, isNot(bobLocal.manifest.docs['journal']!.sha256));
      var prompted = false;
      final responder = SyncResponder(
        device: bobDevice,
        token: token,
        transcript: transcript,
        buildLocal: (_) async => bobLocal,
        commit: ({required docs, required media, required remoteManifest, required syncSettings, Map<String, String> choices = const {}}) async => const SyncApplied(),
      );
      final channel = _MemoryChannel(EnvelopeCipher(sid, key), EnvelopeCipher(sid, key), responder);
      await runInitiator(
        channel: channel,
        token: token,
        transcript: transcript,
        device: aliceDevice,
        peerName: bobDevice.name,
        syncSettings: true,
        settingsMode: 'push',
        buildLocal: () async => aliceLocal,
        applyIncoming: (input) async => const SyncApplied(),
        onProgress: (_) {},
        resolveConflicts: (conflicts, peer) async {
          prompted = true;
          return const {};
        },
      );
      expect(prompted, isFalse);
    });

    test('sync carries strategies, screenshots and reminders, including on a stock both sides have', () async {
      const aliceDevice = DeviceInfo(id: 'dev_alice', name: 'Alice', platform: 'android');
      const bobDevice = DeviceInfo(id: 'dev_bob', name: 'Bob', platform: 'windows');
      final shotBytes = Uint8List.fromList([1, 2, 3, 4]);
      final shots = <String, Uint8List>{
        'vt-media://screenshots/t1.png': shotBytes,
        'vt-media://screenshots/st-setup.png': shotBytes,
        'vt-media://screenshots/w2.png': shotBytes,
      };
      final aliceStrategy = makeStrategy(
        id: 's1',
        name: 'ORB desk',
        screenshots: const [StrategyScreenshot(url: 'vt-media://screenshots/st-setup.png', caption: 'Chart')],
      );
      final aliceStock = makeWatch(id: 'w1', reminderDate: '2026-12-22', reminderTime: '15:45');
      final aliceNew = makeWatch(id: 'w2', symbol: 'AAPL', reminderOn: false, reminderDate: '', reminderTime: '')
          .copyWith(screenshots: const ['vt-media://screenshots/w2.png']);
      final snap = await snapshotFor(
        device: aliceDevice,
        updatedAt: '2026-12-19T10:00:00.000Z',
        trades: [makeTrade(id: 't1', screenshots: const ['vt-media://screenshots/t1.png'])],
        strategies: [aliceStrategy],
        watchlist: [aliceStock, aliceNew],
        screenshots: shots,
      );
      final media = {for (final e in snap.snapshot.media.entries) e.key: e.value.bytes};
      expect(media.length, 3);
      final bobLocal = makeWatch(id: 'w1', reminderOn: false, reminderDate: '', reminderTime: '').copyWith(thesis: 'Bob thesis');
      final outcome = mergeSyncVault(
        localJournal: JournalData.empty(),
        localSettings: const Settings(),
        localStrategies: [makeStrategy(id: 's1', name: 'Bob strategy')],
        localWatchlist: [bobLocal],
        incomingDocs: snap.snapshot.docs,
        incomingMedia: media,
        remoteManifest: snap.manifest,
        localDevice: bobDevice,
        mediaUrl: (name) => 'vt-media://screenshots/$name',
      );
      expect(outcome.addedTrades, 1);
      expect(outcome.journal.trades.single.screenshots!.single, 'vt-media://screenshots/t1.png');
      expect(outcome.addedStrategies, 0);
      expect(outcome.strategies.single.name, 'Bob strategy');
      expect(outcome.addedWatchlist, 1);
      expect(outcome.updatedWatchlist, 1);
      expect(outcome.screenshots, 3);
      final w1 = outcome.watchlist.firstWhere((w) => w.id == 'w1');
      expect(w1.reminderOn, isTrue);
      expect(w1.reminderDate, '2026-12-22');
      expect(w1.reminderTime, '15:45');
      expect(w1.thesis, 'Bob thesis');
      final w2 = outcome.watchlist.firstWhere((w) => w.id == 'w2');
      expect(w2.screenshots, ['vt-media://screenshots/w2.png']);

      // The initiator's conflict choice replaces existing playbook rows too.
      final replaced = mergeSyncVault(
        localJournal: JournalData.empty(),
        localSettings: const Settings(),
        localStrategies: [makeStrategy(id: 's1', name: 'Bob strategy')],
        localWatchlist: [bobLocal],
        incomingDocs: snap.snapshot.docs,
        incomingMedia: media,
        remoteManifest: snap.manifest,
        localDevice: bobDevice,
        mediaUrl: (name) => 'vt-media://screenshots/$name',
        choices: const {'strategies': 'remote', 'watchlist': 'remote'},
      );
      expect(replaced.updatedStrategies, 1);
      expect(replaced.strategies.single.name, 'ORB desk');
      expect(replaced.strategies.single.screenshots.single.url, 'vt-media://screenshots/st-setup.png');
      expect(replaced.updatedWatchlist, 1);
      expect(replaced.watchlist.firstWhere((w) => w.id == 'w1').thesis, 'Watching the opening range.');
    });

    test('rejects tampered manifests and mismatched envelopes', () async {
      final valid = validateManifest({'format': kSyncFormat, 'version': kSyncVersion, 'device': {'id': 'dev_alice', 'name': 'Pixel', 'platform': 'android'}, 'docs': {}});
      expect(valid.manifest, isNull);
      expect(valid.error, isNotNull);

      final keyA = await deriveTokenKey('token-a', 'session_1234567890', 'join');
      final keyB = await deriveTokenKey('token-b', 'session_1234567890', 'join');
      final a = EnvelopeCipher('session_1234567890', keyA);
      final b = EnvelopeCipher('session_1234567890', keyB);
      final env = await a.seal('t', {'type': 'ping'});
      await expectLater(b.open(env.toJson(), 't'), throwsA(anything));
      await expectLater(b.open(env.toJson(), 's'), throwsStateError);
    });
  });

  group('PDF reports', () {
    test('build all report variants with the %PDF header', () async {
      final fmt = const Fmt('USD');
      final trade = makeTrade(id: 't1', notes: 'Clean breakout', screenshots: const []);
      final tradePdf = await buildTradePdf(trade, fmt, readScreenshot: (_) async => null);
      final periodPdf = await buildPeriodPdf(title: 'December 2026', trades: [trade], fmt: fmt, readScreenshot: (_) async => null);
      final dayPdf = await buildPeriodPdf(title: 'Dec 19', trades: [trade], fmt: fmt, dayKey: trade.date, readScreenshot: (_) async => null);
      final playbookPdf = await buildPlaybookPdf(makeStrategy(), readScreenshot: (_) async => null);
      final watchPdf = await buildWatchlistListPdf([makeWatch()], fmt, readScreenshot: (_) async => null);
      final watchItemPdf = await buildWatchItemPdf(makeWatch(), fmt, readScreenshot: (_) async => null);
      final analysis = analyzeTrades([trade], AnalysisRange.all, DateTime(2026, 12, 19), fmt);
      final analysisPdf = await buildAnalysisPdf(analysis, fmt);
      for (final pdf in [tradePdf, periodPdf, dayPdf, playbookPdf, watchPdf, watchItemPdf, analysisPdf]) {
        expect(pdf.length, greaterThan(500));
        expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      }
    });
  });
}

