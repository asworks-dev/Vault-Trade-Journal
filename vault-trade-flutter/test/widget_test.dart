// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trade_flutter/app.dart';
import 'package:vault_trade_flutter/data/vault_controller.dart';
import 'package:vault_trade_flutter/logic/all_time_analysis.dart';
import 'package:vault_trade_flutter/logic/defaults.dart';
import 'package:vault_trade_flutter/logic/metrics.dart';
import 'package:vault_trade_flutter/logic/vault_transfer.dart';
import 'package:vault_trade_flutter/models/models.dart';

import 'support/fake_backend.dart';

Future<FakeBackend> pumpApp(
  WidgetTester tester, {
  FakeBackend? backend,
  List<Trade> trades = const [],
  Settings settings = const Settings(),
  bool failBootstrap = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final fake = backend ?? FakeBackend(trades: trades, settings: settings, failBootstrap: failBootstrap);
  await tester.pumpWidget(VaultTradeApp(backend: fake));
  await tester.pumpAndSettle();
  return fake;
}

Trade sampleTrade({String id = 't1', String? date, String symbol = 'MSFT', double result = 50}) {
  return Trade(
    id: id,
    date: date ?? todayKey(),
    symbol: symbol,
    entryPrice: 50,
    exitPrice: 55,
    stopLoss: 48,
    takeProfits: const [55],
    filledTargets: const [0],
    shares: 10,
    entryTime: '09:35',
    exitTime: '10:20',
    result: result,
    percentage: 60,
    rr: '1:2.5',
    notes: 'Breakout retest',
  );
}

WatchItem sampleWatch({String id = 'w1', String symbol = 'NVDA', bool reminderOn = false}) {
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
    thesis: 'Watching the opening range.',
    triggers: const [WatchTrigger(t: 'Holds VWAP'), WatchTrigger(t: 'Breaks premarket high', d: true)],
    notes: const [],
    screenshots: const [],
    pinned: false,
    reminderOn: reminderOn,
    reminderDate: '',
    reminderTime: '',
    reminderNote: '',
    reminderFiredFor: '',
    createdAt: '2026-12-18T10:00:00.000Z',
  );
}

Future<void> tapNav(WidgetTester tester, String label) async {
  final finder = find.byIcon(const {
    'Journal': Icons.edit_note_rounded,
    'Playbook': Icons.menu_book_rounded,
    'Analysis': Icons.bar_chart_rounded,
    'Consistency': Icons.grid_view_rounded,
    'Watchlist': Icons.star_outline_rounded,
  }[label]!);
  expect(finder, findsOneWidget);
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty journal opens with the desktop-palette shell', (tester) async {
    await pumpApp(tester);
    expect(find.text('Journal'), findsWidgets);
    expect(find.text('Factor'), findsOneWidget);
    expect(find.text('Win rate'), findsOneWidget);
    expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
    expect(find.byIcon(Icons.bar_chart_rounded), findsOneWidget);
    expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
    expect(find.byIcon(Icons.star_outline_rounded), findsOneWidget);
    expect(find.text('Playbook'), findsNothing);
    expect(find.text('Watchlist'), findsNothing);
    expect(find.byIcon(Icons.sync_rounded), findsOneWidget);
    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
    expect(find.byIcon(Icons.tune_rounded), findsNothing);

    await tester.scrollUntilVisible(find.text('Your first trade starts here'), 220, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('Your first trade starts here'), findsOneWidget);
    expect(find.text('Log trade'), findsOneWidget);
  });

  testWidgets('boot failure shows a calm retry screen', (tester) async {
    await pumpApp(tester, failBootstrap: true);
    expect(find.text('Your vault could not be opened'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining('Your files were not changed'), findsOneWidget);
  });

  testWidgets('bottom navigation reaches every destination and its empty state', (tester) async {
    await pumpApp(tester);

    await tapNav(tester, 'Playbook');
    expect(find.text('No strategies yet'), findsOneWidget);

    await tapNav(tester, 'Analysis');
    expect(find.textContaining('No trades in'), findsWidgets);

    await tapNav(tester, 'Consistency');
    expect(find.text('Trading days'), findsOneWidget);
    expect(find.text('No trading days yet'), findsOneWidget);

    await tapNav(tester, 'Watchlist');
    expect(find.text('No stocks yet'), findsOneWidget);
  });

  testWidgets('journal shows a saved trade and opens the ticket editor', (tester) async {
    final backend = await pumpApp(tester, trades: [sampleTrade()]);
    expect(backend.trades.single.symbol, 'MSFT');
    await tester.scrollUntilVisible(find.textContaining('Open latest session'), 220, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Open latest session'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('MSFT'), 220, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('MSFT'), findsWidgets);

    await tester.tap(find.bySemanticsLabel('Log new trade'));
    await tester.pumpAndSettle();
    expect(find.text('New ticket'), findsOneWidget);
    expect(find.text('LIVE TICKET'), findsOneWidget);
    expect(find.text('SYMBOL'), findsOneWidget);
    expect(find.text('ENTRY PRICE'), findsOneWidget);
    expect(find.text('TAKE-PROFIT LADDER'), findsOneWidget);
  });

  testWidgets('watchlist shows stocks and opens the detail screen', (tester) async {
    await pumpApp(tester, backend: FakeBackend(watchlist: [sampleWatch()]));
    await tapNav(tester, 'Watchlist');
    expect(find.textContaining('NVDA'), findsWidgets);
    for (final tab in ['Marked', 'Planned', 'Entered', 'Exited', 'Passed']) {
      expect(find.text(tab), findsOneWidget);
    }
    expect(find.text('All sessions'), findsNothing);
    await tester.tap(find.textContaining('NVDA').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Watching the opening range'), findsWidgets);
    expect(find.textContaining('Holds VWAP'), findsWidgets);
  });

  testWidgets('settings opens, switches to Obsidian theme and saves it', (tester) async {
    final backend = await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Daylight'), findsOneWidget);
    expect(find.text('Obsidian'), findsOneWidget);
    expect(find.text('Display currency'), findsOneWidget);
    expect(find.text('Sync with another device'), findsNothing);

    await tester.tap(find.text('Obsidian'));
    await tester.pumpAndSettle();
    expect(backend.settings.theme, 'dark');
    expect(backend.settingsSaveCount, greaterThan(0));

    await tester.tap(find.text('Daylight'));
    await tester.pumpAndSettle();
    expect(backend.settings.theme, 'light');
  });

  testWidgets('sync opens from the top bar and shows the direct-connection entry without starting', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.sync_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Sync'), findsOneWidget);
    expect(find.text('Nearby (LAN)'), findsOneWidget);
    expect(find.text('QR code'), findsOneWidget);
    expect(find.text('Sync nearby'), findsOneWidget);
    expect(find.text('Find nearby devices'), findsOneWidget);
  });

  testWidgets('calendar shows week rollups and opens week and month deep analysis', (tester) async {
    await pumpApp(tester, trades: [sampleTrade()]);
    await tester.scrollUntilVisible(find.text('W1'), 180, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('W1'), findsOneWidget);
    await tester.tap(find.text('W1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Week analysis'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Cumulative P&L'), 180, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Cumulative P&L'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    final monthChip = find.bySemanticsLabel(RegExp(r'^[A-Z]{3} report,'));
    await tester.scrollUntilVisible(monthChip, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(monthChip);
    await tester.pumpAndSettle();
    expect(find.textContaining('Month analysis'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Cumulative P&L'), 180, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Cumulative P&L'), findsOneWidget);
    expect(find.textContaining('Win / loss'), findsOneWidget);
  });

  group('controller persistence', () {
    test('saves trades, strategies, watchlist and settings through the backend', () async {
      final backend = FakeBackend();
      final controller = VaultController(backend);
      await controller.init();
      addTearDown(controller.dispose);

      final saved = await controller.saveTrade(sampleTrade(), quiet: true);
      expect(saved, isTrue);
      expect(backend.trades.single.symbol, 'MSFT');
      expect(backend.saveCount, 1);

      final strat = await controller.saveStrategy(
        const Strategy(
          id: '',
          name: 'Opening range',
          thesis: 'Trade the first clean break.',
          profile: [],
          checklist: [],
          entry: [],
          exit: [],
          risk: [],
          manage: [],
          nogo: [],
          mind: [],
          review: [],
          screenshots: [],
        ),
      );
      expect(strat, isNotNull);
      expect(backend.strategies.length, 1);
      expect(backend.strategies.single.name, 'Opening range');

      final watch = await controller.saveWatchItem(sampleWatch(), announce: false);
      expect(watch, isNotNull);
      expect(backend.watchlist.single.symbol, 'NVDA');

      await controller.setTheme('dark');
      expect(backend.settings.theme, 'dark');
      await controller.setCurrency('EUR');
      expect(backend.settings.currency, 'EUR');

      final removed = await controller.deleteTrade(backend.trades.single.id);
      expect(removed, isNotNull);
      expect(backend.trades, isEmpty);
      await controller.restoreTrade(removed!);
      expect(backend.trades.length, 1);
    });

    test('load sample vault fills every section and is idempotent', () async {
      final backend = FakeBackend(trades: [sampleTrade(id: 'mine', symbol: 'IBM', result: 12)]);
      final controller = VaultController(backend);
      await controller.init();
      addTearDown(controller.dispose);

      await controller.loadDemoData();
      final trades = controller.trades.length;
      final strategies = controller.strategies.length;
      final watch = controller.watchlist.length;
      expect(trades, greaterThan(30));
      expect(backend.trades.length, trades);
      expect(strategies, 3);
      expect(backend.strategies.length, 3);
      expect(watch, 6);
      expect(backend.watchlist.length, 6);
      expect(controller.trades.any((t) => t.id == 'mine'), isTrue, reason: 'existing rows are kept');
      expect(controller.trades.any((t) => t.date == todayKey()), isTrue, reason: 'today has sample trades');
      final now = DateTime.now();
      expect(tradesForMonth(controller.trades, now.year, now.month), isNotEmpty);
      final model = analyzeTrades(controller.trades, AnalysisRange.d30, now, controller.fmt);
      expect(model.count, greaterThan(0));
      expect(controller.strategies.every((s) => s.thesis.isNotEmpty && s.entry.isNotEmpty), isTrue);
      expect(controller.watchlist.every((w) => w.symbol.isNotEmpty && w.triggers.isNotEmpty), isTrue);

      // Loading again must not duplicate anything.
      await controller.loadDemoData();
      expect(controller.trades.length, trades);
      expect(controller.strategies.length, strategies);
      expect(controller.watchlist.length, watch);
      expect(backend.trades.length, trades);
    });

    test('failed saves roll back in-memory state', () async {
      final backend = FakeBackend();
      final controller = VaultController(backend);
      await controller.init();
      addTearDown(controller.dispose);

      expect(await controller.saveTrade(sampleTrade(id: 'keep')), isTrue);
      final updatedAt = controller.updatedAt;
      backend.failSaves = true;

      expect(await controller.saveTrade(sampleTrade(id: 'lost')), isFalse);
      expect(controller.trades.map((t) => t.id).toList(), ['keep']);
      expect(backend.trades.map((t) => t.id).toList(), ['keep']);
      expect(controller.updatedAt, updatedAt);

      expect(await controller.saveStrategy(blankStrategy('Nope')), isNull);
      expect(controller.strategies, isEmpty);
      expect(backend.strategies, isEmpty);

      expect(await controller.saveWatchItem(sampleWatch(), announce: false), isNull);
      expect(controller.watchlist, isEmpty);
      expect(backend.watchlist, isEmpty);

      expect(await controller.deleteTrade('keep'), isNull);
      expect(controller.trades.length, 1);

      await controller.setTheme('dark');
      expect(controller.settings.theme, 'light');
      expect(backend.settings.theme, 'light');

      backend.failSaves = false;
      expect(await controller.saveTrade(sampleTrade(id: 'works')), isTrue);
      expect(controller.trades.map((t) => t.id).toSet(), {'keep', 'works'});
    });

    test('importVaultBytes merges a backup ZIP into the vault', () async {
      final backend = FakeBackend();
      final controller = VaultController(backend);
      await controller.init();
      addTearDown(controller.dispose);

      final files = await buildVaultBackup(
        journal: JournalData(trades: [sampleTrade(id: 'from_backup')], updatedAt: '2026-12-19T10:00:00.000Z'),
        settings: const Settings(),
        strategies: const [],
        watchlist: const [],
        readScreenshot: (url) async => null,
        appVersion: '3.0.0',
        now: DateTime.utc(2026, 12, 19),
      );
      await controller.importVaultBytes('vault-backup.zip', encodeZip(files));
      expect(controller.importing, isFalse);
      expect(controller.trades.single.id, 'from_backup');
      expect(backend.trades.single.id, 'from_backup');
    });
  });
}
