// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trade_flutter/app.dart';
import 'package:vault_trade_flutter/data/vault_controller.dart';
import 'package:vault_trade_flutter/logic/defaults.dart';
import 'package:vault_trade_flutter/models/models.dart';
import 'package:vault_trade_flutter/screens/trade_form_screen.dart';
import 'package:vault_trade_flutter/services/notification_service.dart';

import 'support/fake_backend.dart';

/// In-memory notification service so reminder tests never touch platform channels.
class FakeNotifications extends NotificationService {
  final List<({int id, DateTime at, String title})> scheduled = [];
  final List<int> cancelled = [];
  int cancelAllCount = 0;

  @override
  bool get ready => true;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<String?> launchPayload() async => null;

  @override
  Future<bool> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    required String payload,
  }) async {
    scheduled.add((id: id, at: at, title: title));
    return true;
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCount += 1;
    scheduled.clear();
  }

  @override
  Future<void> dropLegacyChannel() async {}
}

Future<FakeBackend> pumpVault(
  WidgetTester tester, {
  FakeBackend? backend,
  FakeNotifications? notifications,
}) async {
  // A wide surface keeps Flutter's square test font (Ahem) from wrapping test
  // text in ways the real Manrope/JetBrains Mono fonts never do at 390 px.
  tester.view.physicalSize = const Size(560, 1100);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final fake = backend ?? FakeBackend();
  await tester.pumpWidget(
    VaultTradeApp(backend: fake, notifications: notifications ?? FakeNotifications()),
  );
  await tester.pumpAndSettle();
  return fake;
}

Trade sampleTrade({String id = 't1', String symbol = 'MSFT'}) {
  return Trade(
    id: id,
    date: todayKey(),
    symbol: symbol,
    entryPrice: 50,
    exitPrice: 55,
    stopLoss: 48,
    takeProfits: const [55],
    shares: 10,
    result: 50,
    notes: 'Breakout retest',
  );
}

WatchItem sampleWatch({
  String id = 'w1',
  String symbol = 'NVDA',
  bool reminderOn = false,
  String reminderDate = '',
  String reminderTime = '',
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
    thesis: 'Watching the opening range.',
    triggers: const [WatchTrigger(t: 'Holds VWAP')],
    notes: const [],
    screenshots: const [],
    pinned: false,
    reminderOn: reminderOn,
    reminderDate: reminderDate,
    reminderTime: reminderTime,
    reminderNote: '',
    reminderFiredFor: '',
    createdAt: '2026-12-18T10:00:00.000Z',
  );
}

Strategy sampleStrategy() {
  return const Strategy(
    id: 's1',
    name: 'Opening range',
    thesis: 'Trade the first clean break.',
    profile: [],
    checklist: ['Wait for the 5-minute range'],
    entry: ['Break and hold above the range high'],
    exit: ['Take profit at 2R'],
    risk: ['Risk 0.5% per trade'],
    manage: ['Move stop to break-even after 1R'],
    nogo: ['No trades before the open'],
    mind: ['One trade at a time'],
    review: ['Screenshot every setup'],
    screenshots: [],
  );
}

/// The TextField inside the VaultField that owns [label] (rendered uppercase).
Finder fieldFor(String label) {
  final column = find.ancestor(of: find.text(label), matching: find.byType(Column)).first;
  return find.descendant(of: column, matching: find.byType(TextField)).first;
}

/// Every take-profit input currently built (they all share this hint).
Finder tpFields() => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.hintText == 'Take profit price',
    );

void main() {
  testWidgets('new trade shows a take-profit field by default, has no exit price and computes R:R from targets',
      (tester) async {
    final backend = await pumpVault(tester);
    await tester.tap(find.bySemanticsLabel('Log new trade'));
    await tester.pumpAndSettle();

    expect(find.text('New ticket'), findsOneWidget);
    expect(find.text('Exit price'), findsNothing);

    // Saving an empty ticket explains what is missing, and the toast text has no underline.
    await tester.tap(find.bySemanticsLabel('Done'));
    await tester.pumpAndSettle();
    final toast = find.text('Add a symbol, entry price and take profit.');
    expect(toast, findsOneWidget);
    final toastRich = tester.widget<RichText>(find.descendant(of: toast, matching: find.byType(RichText)));
    expect(toastRich.text.style?.decoration, TextDecoration.none);
    await tester.tap(toast);
    await tester.pumpAndSettle();
    expect(find.text('Add a symbol, entry price and take profit.'), findsNothing);

    final scrollable = find.byType(Scrollable).first;

    // Fill the top fields while they are on screen.
    await tester.enterText(fieldFor('SYMBOL'), 'nvda');
    await tester.enterText(fieldFor('ENTRY PRICE'), '100');
    await tester.enterText(fieldFor('STOP LOSS'), '95');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('SHARES'), 100, scrollable: scrollable);
    await tester.enterText(fieldFor('SHARES'), '10');
    await tester.pumpAndSettle();

    // The first take-profit field is there without tapping Add target.
    await tester.scrollUntilVisible(tpFields(), 100, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(tpFields(), findsOneWidget);
    expect(find.bySemanticsLabel('Remove target 1'), findsNothing);

    // Add target adds a second take-profit field.
    await tester.scrollUntilVisible(find.text('Add target'), 100, scrollable: scrollable);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add target'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('The highest take profit is the exit and drives planned R:R.'),
      100,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(tpFields(), findsNWidgets(2));
    expect(find.text('Take profit price'), findsNWidgets(2));
    expect(find.bySemanticsLabel('Remove target 2'), findsOneWidget);

    await tester.enterText(tpFields().at(0), '110');
    await tester.enterText(tpFields().at(1), '120');
    await tester.pumpAndSettle();

    // R:R comes from the highest take profit: risk 5, reward 20 -> 1:4.
    await tester.scrollUntilVisible(find.text('R:R'), 100, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fieldFor('R:R')).controller?.text, '1:4');

    await tester.tap(find.bySemanticsLabel('Done'));
    await tester.pumpAndSettle();

    expect(backend.trades.single.symbol, 'NVDA');
    expect(backend.trades.single.takeProfits, [110, 120]);
    expect(backend.trades.single.exitPrice, 120);
    expect(backend.trades.single.rr, '1:4');
    expect(backend.trades.single.result, 200);
  });

  testWidgets('editing an old trade with only an exit price shows it as the first take profit', (tester) async {
    final legacy = Trade(
      id: 'legacy1',
      date: todayKey(),
      symbol: 'AAPL',
      entryPrice: 50,
      exitPrice: 58,
      stopLoss: 47,
      result: 80,
      rr: '1:2.67',
      notes: '',
    );
    final controller = VaultController(FakeBackend(trades: [legacy]), notifications: FakeNotifications());
    addTearDown(controller.dispose);

    tester.view.physicalSize = const Size(560, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: TradeFormScreen(controller: controller, trade: legacy)));
    await tester.pumpAndSettle();

    expect(find.text('Edit ticket'), findsOneWidget);
    expect(find.text('Exit price'), findsNothing);

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(tpFields(), 100, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(tpFields(), findsOneWidget);
    expect(tester.widget<TextField>(tpFields()).controller?.text, '58');
    expect(find.bySemanticsLabel('Remove target 1'), findsNothing);
  });

  testWidgets('settings Delete all data asks first and then wipes the whole vault', (tester) async {
    final notifications = FakeNotifications();
    final backend = FakeBackend(
      trades: [sampleTrade()],
      strategies: [sampleStrategy()],
      watchlist: [sampleWatch()],
      settings: const Settings(theme: 'dark', currency: 'EUR', watchlist: true),
    );
    await pumpVault(tester, backend: backend, notifications: notifications);

    await tester.tap(find.byIcon(Icons.settings_rounded));
    await tester.pumpAndSettle();
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Start fresh'), 250, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(find.text('Start fresh'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Delete all data'), 100, scrollable: scrollable);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all data'));
    await tester.pumpAndSettle();

    expect(find.text('Delete all data?'), findsOneWidget);
    // Cancel keeps everything.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(backend.deleteAllCount, 0);
    expect(backend.trades, isNotEmpty);
    expect(backend.watchlist, isNotEmpty);
    expect(backend.strategies, isNotEmpty);

    await tester.tap(find.text('Delete all data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete everything'));
    await tester.pumpAndSettle();

    expect(backend.deleteAllCount, 1);
    expect(backend.trades, isEmpty);
    expect(backend.strategies, isEmpty);
    expect(backend.watchlist, isEmpty);
    expect(backend.files, isEmpty);
    expect(backend.settings.theme, 'light');
    expect(backend.settings.currency, 'USD');
    expect(backend.settings.watchlist, isTrue);
    expect(notifications.cancelAllCount, 1);
    expect(notifications.scheduled, isEmpty);
    expect(find.text('All data deleted. You are starting fresh.'), findsOneWidget);
  });

  testWidgets('tapping the reminder time opens the date picker, then the time picker, and saves', (tester) async {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final tomorrowKey = dateKey(tomorrow);
    final notifications = FakeNotifications();
    final backend = FakeBackend(
      watchlist: [sampleWatch(reminderOn: true, reminderDate: tomorrowKey, reminderTime: '09:30')],
    );
    await pumpVault(tester, backend: backend, notifications: notifications);

    await tester.tap(find.byIcon(Icons.star_outline_rounded).last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('NVDA').first);
    await tester.pumpAndSettle();

    final timeRow = find.bySemanticsLabel(RegExp(r'Edit reminder time'));
    expect(timeRow, findsOneWidget);
    await tester.ensureVisible(timeRow);
    await tester.pumpAndSettle();
    await tester.tap(timeRow);
    await tester.pumpAndSettle();

    // Date picker first.
    expect(find.text('Reminder date'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Then the time picker.
    expect(find.text('Reminder time'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final saved = backend.watchlist.single;
    expect(saved.reminderOn, isTrue);
    expect(saved.reminderDate, tomorrowKey);
    expect(saved.reminderTime, '09:30');
    expect(notifications.scheduled, isNotEmpty);
    expect(find.textContaining('Reminder set for'), findsOneWidget);
  });

  testWidgets('saving a symbol keeps it in settings and the saved-symbol picker fills the ticket', (tester) async {
    final backend = await pumpVault(tester);
    await tester.tap(find.bySemanticsLabel('Log new trade'));
    await tester.pumpAndSettle();

    // Empty symbol: the Save button is present but does nothing yet.
    expect(find.bySemanticsLabel('Save symbol'), findsOneWidget);

    await tester.enterText(fieldFor('SYMBOL'), 'nvda');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Save symbol'));
    await tester.pumpAndSettle();
    expect(backend.settings.savedSymbols, ['NVDA']);
    expect(find.bySemanticsLabel('Symbol saved'), findsOneWidget);
    expect(find.text('NVDA saved.'), findsOneWidget);
    await tester.tap(find.text('NVDA saved.'));
    await tester.pumpAndSettle();

    // Save a second symbol, then pick the first one from the dropdown sheet.
    await tester.enterText(fieldFor('SYMBOL'), 'aapl');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Save symbol'));
    await tester.pumpAndSettle();
    expect(backend.settings.savedSymbols, ['AAPL', 'NVDA']);
    await tester.tap(find.text('AAPL saved.'));
    await tester.pumpAndSettle();

    await tester.enterText(fieldFor('SYMBOL'), '');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Pick a saved symbol, 2 saved'));
    await tester.pumpAndSettle();
    expect(find.text('Saved symbols'), findsOneWidget);
    expect(find.bySemanticsLabel('Use saved symbol AAPL'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Use saved symbol NVDA'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fieldFor('SYMBOL')).controller?.text, 'NVDA');
    expect(find.bySemanticsLabel('Symbol saved'), findsOneWidget);
    expect(find.text('Saved symbols'), findsNothing);
  });

  testWidgets('holding a saved symbol selects several and Remove deletes them from settings', (tester) async {
    final backend = await pumpVault(tester);
    await tester.tap(find.bySemanticsLabel('Log new trade'));
    await tester.pumpAndSettle();

    for (final symbol in ['nvda', 'aapl', 'msft']) {
      await tester.enterText(fieldFor('SYMBOL'), symbol);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Save symbol'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${symbol.toUpperCase()} saved.'));
      await tester.pumpAndSettle();
    }
    expect(backend.settings.savedSymbols, ['AAPL', 'MSFT', 'NVDA']);

    await tester.enterText(fieldFor('SYMBOL'), '');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Pick a saved symbol, 3 saved'));
    await tester.pumpAndSettle();
    expect(find.text('Tap a symbol to put it in the ticket. Hold a symbol to remove it.'), findsOneWidget);

    // A long press enters selection mode with the held symbol already checked.
    await tester.longPress(find.bySemanticsLabel('Use saved symbol AAPL'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.bySemanticsLabel('Deselect AAPL'), findsOneWidget);
    expect(find.bySemanticsLabel('Select NVDA'), findsOneWidget);
    expect(find.text('Remove 1'), findsOneWidget);

    // Tap another row to add it to the selection.
    await tester.tap(find.bySemanticsLabel('Select NVDA'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Remove 2'), findsOneWidget);

    await tester.tap(find.text('Remove 2'));
    await tester.pumpAndSettle();
    expect(backend.settings.savedSymbols, ['MSFT']);
    // One confirmation is the toast; the sheet shows the same notice in place.
    expect(find.text('2 symbols removed.'), findsNWidgets(2));
    expect(find.text('Saved symbols'), findsOneWidget);
    expect(find.bySemanticsLabel('Use saved symbol MSFT'), findsOneWidget);
    expect(find.bySemanticsLabel('Use saved symbol AAPL'), findsNothing);
    expect(find.text('Remove 2'), findsNothing);
  });
}
