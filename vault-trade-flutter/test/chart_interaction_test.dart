// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
//
// Regression tests for chart dot selection (period and all-time charts) and
// for the responsive app frame.
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trade_flutter/app.dart';
import 'package:vault_trade_flutter/logic/defaults.dart';
import 'package:vault_trade_flutter/models/models.dart';

import 'support/fake_backend.dart';

Trade _t(String id, double result, String symbol, String time) => Trade(
      id: id,
      date: todayKey(),
      symbol: symbol,
      entryPrice: 100,
      exitPrice: result >= 0 ? 105 : 98,
      shares: 10,
      result: result,
      stopLoss: 95,
      takeProfits: const [110],
      entryTime: time,
      notes: '',
    );

List<Trade> _trades() => [
      _t('p1', 40, 'NVDA', '09:00'),
      _t('p2', 5, 'TSLA', '10:00'),
      _t('p3', -12, 'AMD', '11:00'),
    ];

Future<void> _pump(WidgetTester tester, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(VaultTradeApp(backend: FakeBackend(trades: _trades())));
  await tester.pumpAndSettle();
}

Finder _chart() => find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_EquityPainter');

Future<void> _openPeriodReport(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('DEC'), 200, scrollable: find.byType(Scrollable).first);
  await tester.tap(find.text('DEC'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(_chart(), 200, scrollable: find.byType(Scrollable).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('period chart: every dot picks its own trade on direct touch', (tester) async {
    await _pump(tester);
    await _openPeriodReport(tester);
    expect(_chart(), findsOneWidget);
    final r = tester.getRect(_chart());
    for (final i in [1, 3, 2]) {
      final x = r.left + 12 + (i / 3) * (r.width - 24);
      await tester.tapAt(Offset(x, r.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('Trade $i of 3'), findsOneWidget);
      for (final k in [1, 2, 3].where((k) => k != i)) {
        expect(find.text('Trade $k of 3'), findsNothing);
      }
    }
  });

  testWidgets('period chart: per-dot semantic buttons exist and the chart panel is not a button', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    await _openPeriodReport(tester);

    for (final pair in [(r'Chart dot 1 of 3, NVDA, +$40.00', 1), (r'Chart dot 2 of 3, TSLA, +$5.00', 2), (r'Chart dot 3 of 3, AMD, -$12.00', 3)]) {
      final dot = find.bySemanticsLabel(pair.$1);
      expect(dot, findsOneWidget);
      final data = tester.getSemantics(dot).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
    }

    final panel = tester.getSemantics(find.bySemanticsLabel('Cumulative P&L by trade. Tap a dot to inspect a trade.')).getSemanticsData();
    expect(panel.flagsCollection.isButton, isFalse);
    expect(panel.hasAction(SemanticsAction.tap), isFalse);

    // Activating a dot through its semantic action selects that trade.
    tester.semantics.tap(find.semantics.byLabel(r'Chart dot 3 of 3, AMD, -$12.00'));
    await tester.pumpAndSettle();
    expect(find.text('Trade 3 of 3'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('analysis chart: taps and drags pick the nearest trade, dots are semantic buttons', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    await tester.tap(find.byIcon(Icons.bar_chart_rounded).last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_chart(), 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    expect(_chart(), findsOneWidget);
    final r = tester.getRect(_chart());
    for (final i in [1, 3, 2]) {
      final x = r.left + 12 + (i / 3) * (r.width - 24);
      await tester.tapAt(Offset(x, r.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('Trade $i of 3'), findsOneWidget);
      for (final k in [1, 2, 3].where((k) => k != i)) {
        expect(find.text('Trade $k of 3'), findsNothing);
      }
    }

    final dot = find.bySemanticsLabel(r'Chart dot 1 of 3, NVDA, +$40.00');
    expect(dot, findsOneWidget);
    final data = tester.getSemantics(dot).getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    final panel = tester.getSemantics(find.bySemanticsLabel('Equity curve and drawdown chart. Tap a dot to inspect a trade.')).getSemanticsData();
    expect(panel.flagsCollection.isButton, isFalse);
    expect(panel.hasAction(SemanticsAction.tap), isFalse);

    final g = await tester.startGesture(Offset(r.left + 40, r.center.dy));
    await tester.pump(const Duration(milliseconds: 20));
    await g.moveBy(const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await g.moveBy(const Offset(250, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('Trade 3 of 3'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('wide windows keep a centered 600px frame; phones use the full width', (tester) async {
    await _pump(tester, size: const Size(768, 1024));
    final tablet = tester.getRect(find.byType(Scaffold).first);
    expect(tablet.width, kAppFrameMaxWidth);
    expect(tablet.left, closeTo((768 - kAppFrameMaxWidth) / 2, 0.01));

    await _pump(tester, size: const Size(1024, 768));
    final landscape = tester.getRect(find.byType(Scaffold).first);
    expect(landscape.width, kAppFrameMaxWidth);
    expect(landscape.left, closeTo((1024 - kAppFrameMaxWidth) / 2, 0.01));

    await _pump(tester, size: const Size(390, 844));
    final phone = tester.getRect(find.byType(Scaffold).first);
    expect(phone.width, 390);
    expect(phone.left, 0);
  });

  testWidgets('journal day cells and consistency cells have a visible block even without trades', (tester) async {
    await _pump(tester);
    // Calendar day cells are 60px-high rounded blocks; every in-month day of the
    // grid must have a non-transparent fill and a border.
    final cells = find.byWidgetPredicate((w) {
      if (w is! Container) return false;
      final d = w.decoration;
      if (d is! BoxDecoration) return false;
      return d.borderRadius == BorderRadius.circular(11) && w.constraints?.maxHeight == 60;
    });
    expect(cells, findsWidgets);
    var bordered = 0;
    for (final e in cells.evaluate()) {
      final d = (e.widget as Container).decoration as BoxDecoration;
      final border = d.border as Border;
      if (d.color != null && border.top.color != Colors.transparent) bordered++;
    }
    // 3 trades but 31 December days: most blocks have no trade and still show.
    expect(bordered, greaterThanOrEqualTo(28));
  });

  testWidgets('consistency year map labels all seven weekdays', (tester) async {
    await _pump(tester);
    await tester.tap(find.byIcon(Icons.grid_view_rounded).last);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -420));
    await tester.pumpAndSettle();
    for (final day in ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']) {
      expect(find.text(day), findsOneWidget, reason: 'weekday rail label $day');
    }
  });
  testWidgets('bottom menu pill clears a 48dp system navigation bar', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    await _pump(tester);
    final icon = find.byIcon(Icons.grid_view_rounded).last;
    expect(icon, findsOneWidget);
    // Pill gap is 10dp: the icon must end at least 48 + 10 dp above the screen edge.
    expect(tester.getRect(icon).bottom, lessThanOrEqualTo(844 - 48 - 10));
  });

}
