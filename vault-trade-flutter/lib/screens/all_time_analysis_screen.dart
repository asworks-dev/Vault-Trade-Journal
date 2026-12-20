// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/all_time_analysis.dart';
import '../logic/defaults.dart';
import '../logic/format.dart';
import '../logic/metrics.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/ledger.dart';
import '../widgets/top_bar.dart';
import '../widgets/trade_peek_card.dart';
import '../widgets/ui.dart';
import 'trade_detail_screen.dart';
import 'trade_form_screen.dart';

const List<String> _rangeShortLabels = ['All', '12M', '90D', '30D'];
const List<String> _lensLabels = ['Overview', 'Timing', 'Edge', 'Symbols'];

class _SymbolRow {
  const _SymbolRow({required this.symbol, required this.count, required this.winRate, required this.net, required this.barPct, required this.sharePct, required this.trades});
  final String symbol;
  final int count;
  final double winRate;
  final double net;
  final double barPct;
  final double sharePct;
  final List<Trade> trades;
}

/// All-Time Analysis (page 2): hero with range switcher, dual equity and
/// drawdown chart, quiet stat strip, and four underline lenses (Overview,
/// Timing, Edge, Symbols) with a symbol snapshot sheet.
class AllTimeAnalysisScreen extends StatefulWidget {
  const AllTimeAnalysisScreen({super.key, required this.controller});
  final VaultController controller;

  @override
  State<AllTimeAnalysisScreen> createState() => _AllTimeAnalysisScreenState();
}

class _AllTimeAnalysisScreenState extends State<AllTimeAnalysisScreen> {
  int _lens = 0;
  int? _inspect;
  String? _monthKey;
  int? _streakIdx;

  VaultController get controller => widget.controller;

  void _resetInspect() => setState(() {
        _inspect = null;
        _monthKey = null;
        _streakIdx = null;
      });

  void _openTrade(Trade trade) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TradeDetailScreen(controller: controller, trade: trade)));
  }

  Future<void> _openSymbol(String symbol, List<Trade> ordered) {
    return showVaultSheet<void>(
      context: context,
      builder: (sheetCtx) => _SymbolSheet(
        controller: controller,
        symbol: symbol,
        trades: ordered,
        onOpenTrade: (trade) {
          Navigator.of(sheetCtx).pop();
          _openTrade(trade);
        },
      ),
    );
  }

  List<_SymbolRow> _symbolRows(List<Trade> ordered) {
    final map = <String, ({int count, int wins, int losses, double net, List<Trade> trades})>{};
    for (final t in ordered) {
      final pnl = tradePnl(t);
      final prev = map[t.symbol] ?? (count: 0, wins: 0, losses: 0, net: 0.0, trades: <Trade>[]);
      map[t.symbol] = (
        count: prev.count + 1,
        wins: prev.wins + (pnl > 0.004 ? 1 : 0),
        losses: prev.losses + (pnl < -0.004 ? 1 : 0),
        net: prev.net + pnl,
        trades: [...prev.trades, t],
      );
    }
    final maxCount = map.values.fold<int>(1, (m, v) => v.count > m ? v.count : m);
    final total = math.max(ordered.length, 1);
    final rows = [
      for (final e in map.entries)
        _SymbolRow(
          symbol: e.key,
          count: e.value.count,
          winRate: e.value.wins + e.value.losses == 0 ? 0 : e.value.wins / (e.value.wins + e.value.losses) * 100,
          net: e.value.net,
          barPct: e.value.count / maxCount * 100,
          sharePct: e.value.count / total * 100,
          trades: e.value.trades,
        ),
    ]..sort((a, b) => b.net != a.net ? b.net.compareTo(a.net) : (b.count != a.count ? b.count.compareTo(a.count) : a.symbol.compareTo(b.symbol)));
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final reduce = context.reduceMotion;
        final fmt = controller.fmt;
        final rangeIdx = controller.analysisRangeIndex.clamp(0, AnalysisRange.values.length - 1);
        final range = AnalysisRange.values[rangeIdx];
        final model = analyzeTrades(controller.trades, range, DateTime.now(), fmt);
        final stats = model.stats;
        final ordered = model.ordered;
        final count = model.count;
        final pf = stats.profitFactor;
        final pfLabel = count == 0 ? '—' : (pf == null ? (stats.grossWin > 0 ? '∞' : '—') : pf.toStringAsFixed(2));
        final expectancy = count > 0 ? stats.net / count : 0.0;
        final payoff = stats.avgLoss > 0.004 ? stats.avgWin / stats.avgLoss : null;
        final recoveryFactor = model.kpis[8].value;
        final edgeVerdict = count == 0
            ? 'No trades'
            : pf == null
                ? (stats.grossWin > 0 ? 'Positive edge' : 'No edge yet')
                : pf >= 1.5
                    ? 'Solid positive edge'
                    : pf >= 1
                        ? 'Positive edge'
                        : 'Negative edge';
        final edgeColor = count == 0 ? p.muted : ((pf == null && stats.grossWin > 0) || (pf != null && pf >= 1) ? p.green : p.red);
        final periodLabel = count == 0 ? range.label : '${shortDate(ordered.first.date)} – ${shortDate(ordered.last.date)}';
        final inspected = _inspect != null && _inspect! > 0 && _inspect! - 1 < ordered.length ? ordered[_inspect! - 1] : null;
        final inspectedPoint = _inspect != null && _inspect! < model.equity.length ? model.equity[_inspect!] : null;
        final months = model.months;
        final bestMonth = months.where((m) => m.best).firstOrNull;
        final selectedMonth = months.where((m) => m.key == _monthKey).firstOrNull ?? bestMonth ?? (months.isEmpty ? null : months.last);
        final last20 = ordered.length > 20 ? ordered.sublist(ordered.length - 20) : ordered;
        final peekIndex = _streakIdx != null && _streakIdx! < last20.length ? _streakIdx : null;
        final symbolRows = _symbolRows(ordered);
        final chartDotLabels = [
          for (var i = 0; i < ordered.length; i++) 'Chart dot ${i + 1} of $count, ${ordered[i].symbol}, ${fmt.money(tradePnl(ordered[i]))}',
        ];

        return Column(
          children: [
            PageTopBar(
              controller: controller,
              title: 'Analysis',
              actions: [
                IconBtn(
                  icon: Icons.file_download_outlined,
                  semanticLabel: 'Export analysis as PDF',
                  size: 40,
                  iconSize: 19,
                  onTap: controller.pdfBusy || count == 0 ? null : () => controller.shareAnalysisPdf(range),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 12, bottom: 132),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SegmentedControl(
                      options: [for (var i = 0; i < _rangeShortLabels.length; i++) SegmentOption(_rangeShortLabels[i], '$i')],
                      value: '$rangeIdx',
                      height: 40,
                      semanticLabel: 'Analysis range',
                      onChanged: (value) {
                        controller.setAnalysisRange(int.tryParse(value) ?? 0);
                        _resetInspect();
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            count == 0 ? fmt.money(0, signed: false) : fmt.money(model.equityEnd),
                            style: context.mono(size: 36, weight: FontWeight.w700, letterSpacing: -1.4, height: 1.05, color: count == 0 ? p.muted : pnlColor(context, model.equityEnd)),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text.rich(
                          TextSpan(
                            style: context.sans(size: 13, weight: FontWeight.w500, color: p.muted),
                            children: [
                              TextSpan(text: '$periodLabel · $count tr · '),
                              TextSpan(text: count == 0 ? edgeVerdict : '$edgeVerdict ($pfLabel)', style: TextStyle(color: edgeColor)),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: count == 0
                        ? Container(
                            height: 120,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(border: Border.all(color: p.border), borderRadius: BorderRadius.circular(14)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              child: Text(
                                'No trades in this range. Widen to All time or log a trade in Journal.',
                                textAlign: TextAlign.center,
                                style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted, height: 1.45),
                              ),
                            ),
                          )
                        : Column(
                            children: [
                              SizedBox(
                                height: 176,
                                child: _EquityDrawdownChart(
                                  points: model.equity,
                                  dotLabels: chartDotLabels,
                                  selected: _inspect,
                                  onSelect: (index) => setState(() => _inspect = _inspect == index ? null : index),
                                ),
                              ),
                              const SizedBox(height: 6),
                              AnimatedSize(
                                duration: reduce ? Duration.zero : const Duration(milliseconds: 240),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.topCenter,
                                child: AnimatedSwitcher(
                                  duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, animation) => FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(animation),
                                      child: child,
                                    ),
                                  ),
                                  child: inspected == null || inspectedPoint == null
                                      ? Align(
                                          key: const ValueKey('chart-hint'),
                                          alignment: Alignment.centerLeft,
                                          child: Padding(
                                            padding: const EdgeInsets.only(top: 2, bottom: 2),
                                            child: Text('Tap a dot to inspect a trade and its drawdown.', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.faint)),
                                          ),
                                        )
                                      : Padding(
                                          key: ValueKey('inspect-${inspected.id}'),
                                          padding: const EdgeInsets.only(top: 4),
                                          child: TradePeekCard(
                                            index: _inspect!,
                                            total: count,
                                            trade: inspected,
                                            pnl: tradePnl(inspected),
                                            fmt: fmt,
                                            caption: 'Peak drop ${fmt.compactMoney(inspectedPoint.drawdown)} at this point on the curve',
                                            onOpen: () => _openTrade(inspected),
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: StatStrip(
                      items: [
                        StatItem('Win rate', count == 0 ? '—' : percent(stats.winRate, 0)),
                        StatItem('Factor', pfLabel),
                        StatItem('Expectancy', count == 0 ? '—' : fmt.compactMoney(expectancy), tone: count == 0 ? p.muted : pnlColor(context, expectancy)),
                        StatItem('Max DD', model.maxDrawdown < -0.004 ? fmt.compactMoney(model.maxDrawdown) : fmt.money(0, signed: false), tone: model.maxDrawdown < -0.004 ? p.red : p.muted),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Underline lens bar.
                  Container(
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border), bottom: BorderSide(color: p.border))),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      children: [
                        for (var i = 0; i < _lensLabels.length; i++)
                          Expanded(
                            child: Pressable(
                              onTap: () => setState(() {
                                _lens = i;
                                _inspect = null;
                              }),
                              semanticLabel: _lensLabels[i],
                              selected: _lens == i,
                              excludeSemantics: true,
                              pressedScale: 0.98,
                              child: SizedBox(
                                height: 44,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Text(
                                      _lensLabels[i],
                                      style: context.sans(size: 12.5, weight: _lens == i ? FontWeight.w700 : FontWeight.w600, color: _lens == i ? p.ink : p.muted, height: 1.1),
                                    ),
                                    if (_lens == i)
                                      Positioned(
                                        left: 12,
                                        right: 12,
                                        bottom: 0,
                                        child: Container(height: 2, decoration: BoxDecoration(color: p.accent, borderRadius: const BorderRadius.vertical(top: Radius.circular(2)))),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  if (count == 0)
                    EmptyBlock(
                      icon: Icons.bar_chart_rounded,
                      title: 'No trades in ${range.label.toLowerCase()}',
                      body: 'Widen the range to see your equity curve, weekday edge, streaks, and symbol leaderboard.',
                      actions: [
                        PillButton(
                          label: rangeIdx == 0 ? 'Log trade' : 'View all time',
                          primary: true,
                          height: 40,
                          padding: 16,
                          onTap: rangeIdx == 0
                              ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TradeFormScreen(controller: controller, initialDate: todayKey())))
                              : () {
                                  controller.setAnalysisRange(0);
                                  _resetInspect();
                                },
                        ),
                      ],
                    )
                  else if (_lens == 0)
                    ..._overview(context, model, fmt, pfLabel, payoff, recoveryFactor, selectedMonth, bestMonth, count, stats, inspected)
                  else if (_lens == 1)
                    ..._timing(context, model, fmt, bestMonth)
                  else if (_lens == 2)
                    ..._edge(context, model, fmt, payoff, expectancy, recoveryFactor, stats, peekIndex, last20.length, reduce)
                  else
                    ..._symbols(context, symbolRows, ordered),

                  if (count > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                      child: Center(
                        child: Text('${range.label} · $count trade${count == 1 ? '' : 's'} · ${percent(stats.winRate, 0)} win rate', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.faint)),
                      ),
                    ),
                  const AppSignature(padding: EdgeInsets.fromLTRB(20, 10, 20, 4)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _overview(BuildContext context, AnalysisModel model, Fmt fmt, String pfLabel, double? payoff, String recoveryFactor, MonthlyBar? selectedMonth, MonthlyBar? bestMonth, int count, AggregateStats stats, Trade? inspected) {
    final p = context.vp;
    final pf = stats.profitFactor;
    final verdict = pf == null ? (stats.grossWin > 0 ? 'positive edge' : 'no edge yet') : (pf >= 1.5 ? 'solid positive edge' : (pf >= 1 ? 'positive edge' : 'negative edge'));
    final maxAbs = model.months.fold<double>(1, (m, b) => b.net.abs() > m ? b.net.abs() : m);
    final total = math.max(count, 1);
    final winShare = stats.wins / total;
    final lossShare = stats.losses / total;
    final beShare = stats.breakeven / total;
    final k = model.kpis;
    return [
      _Section(
        title: 'Scorecard',
        subtitle: '${stats.wins}W · ${stats.losses}L · ${stats.breakeven}BE',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FactGrid(
              items: [
                FactItem('Avg win', stats.wins == 0 ? '—' : fmt.compactMoney(stats.avgWin, signed: false), sub: payoff != null ? 'Payoff ${payoff.toStringAsFixed(2)}×' : 'No losses yet'),
                FactItem('Avg loss', stats.losses == 0 ? '—' : fmt.compactMoney(stats.avgLoss, signed: false), sub: stats.losses == 0 ? 'No losing trades yet' : 'Per losing trade'),
                FactItem('Total trades', '$count', sub: k[5].sub),
                FactItem('Recovery factor', recoveryFactor, sub: k[7].sub),
                FactItem('Best day', k[9].value, sub: k[9].sub, tone: _toneColor(p, k[9].tone)),
                FactItem('Worst day', k[10].value, sub: k[10].sub, tone: _toneColor(p, k[10].tone)),
                FactItem('Green days', k[11].value, sub: k[11].sub),
                FactItem('Gross W / L', fmt.compactMoney(stats.grossWin, signed: false), sub: 'Loss ${fmt.compactMoney(stats.grossLoss, signed: false)}', tone: p.green),
              ],
            ),
            const SizedBox(height: 10),
            Text('Profit factor $pfLabel — $verdict.', style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.45)),
          ],
        ),
      ),
      _Section(
        title: 'Month by month',
        subtitle: model.monthSubtitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 122,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final m in model.months)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Pressable(
                          onTap: () => setState(() => _monthKey = m.key),
                          semanticLabel: '${m.label} ${m.key.substring(0, 4)}, ${fmt.money(m.net)}, ${m.count} trades',
                          excludeSemantics: true,
                          button: false,
                          pressedScale: 0.96,
                          child: SizedBox(
                            width: 42,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: FractionallySizedBox(
                                      heightFactor: m.net == 0 ? 0.02 : math.max(0.1, (m.net.abs() / maxAbs) * 0.92),
                                      child: Container(
                                        width: 16,
                                        decoration: BoxDecoration(
                                          color: m.net < -0.004 ? p.red.withValues(alpha: 0.75) : (m.best ? p.accent : p.green.withValues(alpha: 0.65)),
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(m.label, style: context.mono(size: 10, weight: FontWeight.w600, color: selectedMonth?.key == m.key ? p.ink : p.muted)),
                                const SizedBox(height: 3),
                                Container(width: 4, height: 4, decoration: BoxDecoration(color: selectedMonth?.key == m.key ? p.accent : Colors.transparent, shape: BoxShape.circle)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (selectedMonth != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${selectedMonth.label} ${selectedMonth.key.substring(0, 4)} · ${selectedMonth.count} trade${selectedMonth.count == 1 ? '' : 's'}${selectedMonth.best ? ' · Best month' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.muted),
                      ),
                    ),
                    Text(fmt.money(selectedMonth.net), style: context.mono(size: 12, weight: FontWeight.w800, color: pnlColor(context, selectedMonth.net))),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      _Section(
        title: 'Outcome mix',
        subtitle: '$count closed',
        child: Row(
          children: [
            SizedBox(
              width: 96,
              height: 96,
              child: CustomPaint(
                painter: _DonutPainter(win: winShare, loss: lossShare, breakeven: beShare, winColor: p.green, lossColor: p.red, evenColor: p.gold, emptyColor: p.surfaceAlt),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(percent(stats.winRate, 0), style: context.mono(size: 16, weight: FontWeight.w800, height: 1.05)),
                      const SizedBox(height: 1),
                      Text('win rate', style: context.sans(size: 8.6, weight: FontWeight.w600, color: p.muted, letterSpacing: 0.3)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                children: [
                  _LegendRow(color: p.green, label: 'Wins', value: '${stats.wins}', valueTone: p.green),
                  const SizedBox(height: 9),
                  _LegendRow(color: p.red, label: 'Losses', value: '${stats.losses}', valueTone: p.red),
                  const SizedBox(height: 9),
                  _LegendRow(color: p.gold, label: 'Breakeven', value: '${stats.breakeven}'),
                ],
              ),
            ),
          ],
        ),
      ),
      _Section(
        title: 'Edge notes',
        subtitle: 'From your data',
        last: true,
        child: Column(
          children: [
            for (var i = 0; i < model.insights.length; i++)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.border))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ToneTag(label: model.insights[i].tag, color: _insightTone(p, model.insights[i].tone)),
                    const SizedBox(height: 7),
                    Text(model.insights[i].title, style: context.sans(size: 12.8, weight: FontWeight.w700, height: 1.3)),
                    const SizedBox(height: 4),
                    Text(model.insights[i].body, style: context.sans(size: 11.8, weight: FontWeight.w500, color: p.muted, height: 1.5)),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _timing(BuildContext context, AnalysisModel model, Fmt fmt, MonthlyBar? bestMonth) {
    final p = context.vp;
    final greenSessions = model.kpis[11].value.split(' / ').first;
    final greenSessionsTotal = model.kpis[11].value.split(' / ').last;
    return [
      _Section(
        title: 'Day of week',
        subtitle: 'Net P&L per weekday',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final row in model.weekdays) _BarRow(row: row, fmt: fmt),
            const SizedBox(height: 4),
            _Takeaway(text: model.weekdayNote),
          ],
        ),
      ),
      _Section(
        title: 'Time of day',
        subtitle: 'By entry window',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final row in model.timeRows) _BarRow(row: row, fmt: fmt),
            const SizedBox(height: 4),
            _Takeaway(text: model.timeNote),
          ],
        ),
      ),
      _Section(
        title: 'Session highlights',
        subtitle: 'Period extremes',
        last: true,
        child: FactGrid(
          items: [
            FactItem('Best day', model.kpis[9].value, sub: model.kpis[9].sub, tone: _toneColor(p, model.kpis[9].tone)),
            FactItem('Worst day', model.kpis[10].value, sub: model.kpis[10].sub, tone: _toneColor(p, model.kpis[10].tone)),
            FactItem('Green sessions', greenSessions, sub: '$greenSessionsTotal sessions'),
            FactItem('Best month', bestMonth != null && bestMonth.net > 0.004 ? fmt.compactMoney(bestMonth.net) : '—', sub: bestMonth != null ? '${bestMonth.label} ${bestMonth.key.substring(0, 4)}' : 'No green month', tone: bestMonth != null && bestMonth.net > 0.004 ? p.green : null),
          ],
        ),
      ),
    ];
  }

  List<Widget> _edge(BuildContext context, AnalysisModel model, Fmt fmt, double? payoff, double expectancy, String recoveryFactor, AggregateStats stats, int? peekIndex, int peekTotal, bool reduce) {
    final p = context.vp;
    final ordered = model.ordered;
    final last20 = ordered.length > 20 ? ordered.sublist(ordered.length - 20) : ordered;
    final peekTrade = peekIndex != null && peekIndex < last20.length ? last20[peekIndex] : null;
    final streak = model.streaks;
    final maxBucket = model.rBuckets.fold<int>(1, (m, b) => b.count > m ? b.count : m);
    final covered = model.rBuckets.fold<int>(0, (a, b) => a + b.count);
    final grossTotal = math.max(stats.grossWin + stats.grossLoss, 1.0);
    final winFlex = stats.grossWin <= 0.004 ? 0 : math.max(1, (stats.grossWin / grossTotal * 1000).round());
    final lossFlex = stats.grossLoss <= 0.004 ? 0 : math.max(1, (stats.grossLoss / grossTotal * 1000).round());
    final recoveryTrades = () {
      if (model.maxDrawdown >= -0.004) return 'None';
      final m = RegExp(r'Recovered in (\d+)').firstMatch(model.kpis[7].sub);
      if (m == null) return 'Open';
      final n = m.group(1)!;
      return '$n trade${n == '1' ? '' : 's'}';
    }();
    return [
      _Section(
        title: 'Streaks & rhythm',
        subtitle: 'Last ${streak.outcomes.length} trades',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (var i = 0; i < streak.outcomes.length; i++)
                  Builder(builder: (context) {
                    final out = streak.outcomes[i];
                    final tone = out == 'win' ? p.green : (out == 'loss' ? p.red : p.gold);
                    final selected = _streakIdx == i;
                    final trade = i < last20.length ? last20[i] : null;
                    return Pressable(
                      onTap: () => setState(() => _streakIdx = selected ? null : i),
                      semanticLabel: 'Trade ${i + 1}, $out${trade == null ? '' : ', ${trade.symbol}, ${fmt.money(tradePnl(trade))}'}',
                      excludeSemantics: true,
                      button: false,
                      pressedScale: 0.92,
                      child: Container(
                        width: 23,
                        height: 23,
                        decoration: BoxDecoration(
                          color: tone.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: selected ? p.accent : tone.withValues(alpha: 0.42), width: selected ? 2 : 1),
                        ),
                      ),
                    );
                  }),
              ],
            ),
            AnimatedSize(
              duration: reduce ? Duration.zero : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(animation),
                    child: child,
                  ),
                ),
                child: peekTrade == null
                    ? const SizedBox(width: double.infinity, key: ValueKey('no-streak-trade'))
                    : Padding(
                        key: ValueKey('streak-${peekTrade.id}'),
                        padding: const EdgeInsets.only(top: 10),
                        child: TradePeekCard(
                          index: peekIndex! + 1,
                          total: peekTotal,
                          trade: peekTrade,
                          pnl: tradePnl(peekTrade),
                          fmt: fmt,
                          onOpen: () => _openTrade(peekTrade),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            StatStrip(
              items: [
                StatItem('Best win', '${streak.bestWin}', tone: p.green),
                StatItem('Worst loss', '${streak.worstLoss}', tone: p.red),
                StatItem('Current', streak.currentLabel, tone: streak.currentTone == 'pos' ? p.green : (streak.currentTone == 'neg' ? p.red : null)),
                StatItem('Avg win run', streak.avgWin),
              ],
            ),
          ],
        ),
      ),
      _Section(
        title: 'R-multiple distribution',
        subtitle: '$covered / ${model.count} covered',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 96,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < model.rBuckets.length; i++)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(model.rBuckets[i].count > 0 ? '${model.rBuckets[i].count}' : '', style: context.mono(size: 11, weight: FontWeight.w700, color: p.inkDim)),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: model.rBuckets[i].count == 0 ? 0.0 : math.max(0.1, model.rBuckets[i].count / maxBucket * 0.94),
                                child: Container(
                                  width: 24,
                                  decoration: BoxDecoration(
                                    color: i < 2 ? p.red.withValues(alpha: 0.78) : p.green.withValues(alpha: 0.78),
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(model.rBuckets[i].label, style: context.mono(size: 9.5, weight: FontWeight.w600, color: p.muted)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _Takeaway(text: model.rNote),
          ],
        ),
      ),
      _Section(
        title: 'Risk & recovery',
        subtitle: 'Win vs loss dollars',
        last: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 8,
                child: winFlex + lossFlex == 0
                    ? Container(color: p.surfaceAlt)
                    : Row(
                        children: [
                          if (winFlex > 0) Expanded(flex: winFlex, child: Container(color: p.green)),
                          if (lossFlex > 0) Expanded(flex: lossFlex, child: Container(color: p.red)),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Text('Win ${fmt.compactMoney(stats.grossWin, signed: false)}', style: context.mono(size: 11, weight: FontWeight.w700, color: p.green)),
                const Spacer(),
                Text('Loss ${fmt.compactMoney(stats.grossLoss, signed: false)}', style: context.mono(size: 11, weight: FontWeight.w700, color: p.red)),
              ],
            ),
            const SizedBox(height: 8),
            _KvRow(label: 'Payoff ratio (Avg W ÷ Avg L)', value: payoff != null ? '${payoff.toStringAsFixed(2)}×' : '—'),
            _KvRow(label: 'Expectancy per trade', value: fmt.money(expectancy), tone: pnlColor(context, expectancy)),
            _KvRow(label: 'Max drawdown', value: model.maxDrawdown < -0.004 ? fmt.money(model.maxDrawdown) : fmt.money(0, signed: false), tone: model.maxDrawdown < -0.004 ? p.red : p.muted),
            _KvRow(label: 'Recovery trades', value: recoveryTrades),
            _KvRow(label: 'Recovery factor', value: recoveryFactor, last: true),
          ],
        ),
      ),
    ];
  }

  List<Widget> _symbols(BuildContext context, List<_SymbolRow> rows, List<Trade> ordered) {
    final p = context.vp;
    final fmt = controller.fmt;
    return [
      _Section(
        title: 'Symbol leaderboard',
        subtitle: '${rows.length} ticker${rows.length == 1 ? '' : 's'} · tap any',
        last: true,
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++)
              Pressable(
                onTap: () => _openSymbol(rows[i].symbol, ordered),
                semanticLabel: '${rows[i].symbol}, ${rows[i].count} trades, ${fmt.money(rows[i].net)}, open snapshot',
                excludeSemantics: true,
                button: false,
                pressedScale: 0.99,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(0, 11, 0, 11),
                  decoration: BoxDecoration(border: i == rows.length - 1 ? null : Border(bottom: BorderSide(color: p.border))),
                  child: Row(
                    children: [
                      SizedBox(width: 22, child: Text('${i + 1}', style: context.mono(size: 10.5, weight: FontWeight.w700, color: p.faint))),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(rows[i].symbol, style: context.mono(size: 13, weight: FontWeight.w800, color: p.ink)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${rows[i].count} tr · ${rows[i].winRate.round()}% WR · ${rows[i].sharePct.round()}% share',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: (rows[i].barPct / 100).clamp(0.0, 1.0),
                                minHeight: 4,
                                backgroundColor: p.surfaceAlt,
                                color: rows[i].net >= -0.004 ? p.green : p.red,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(fmt.money(rows[i].net), style: context.mono(size: 12.5, weight: FontWeight.w800, color: pnlColor(context, rows[i].net))),
                          const SizedBox(height: 3),
                          Icon(Icons.chevron_right_rounded, size: 14, color: p.faint),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }
}

Color _toneColor(VaultPalette p, String tone) => tone == 'pos' ? p.green : (tone == 'neg' ? p.red : null) ?? p.ink;

Color _insightTone(VaultPalette p, String tone) => switch (tone) {
      'pos' || 'green' => p.green,
      'neg' || 'red' => p.red,
      'gold' => p.gold,
      'accent' => p.accent,
      _ => p.muted,
    };

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.subtitle, required this.child, this.last = false});
  final String title, subtitle;
  final Widget child;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      decoration: BoxDecoration(border: Border(bottom: last ? BorderSide.none : BorderSide(color: p.border))),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(title, style: context.sans(size: 15, weight: FontWeight.w700, letterSpacing: -0.3, height: 1.15)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _Takeaway extends StatelessWidget {
  const _Takeaway({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(width: 2, height: 14, margin: const EdgeInsets.only(top: 2), decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.5))),
      ],
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({required this.row, required this.fmt});
  final BucketRow row;
  final Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final tone = row.count == 0 ? p.faint : (row.net > 0.004 ? p.green : (row.net < -0.004 ? p.red : p.gold));
    final valueTone = row.count == 0 ? p.faint : pnlColor(context, row.net);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Row(
            children: [
              Text(row.label, style: context.sans(size: 12.5, weight: FontWeight.w700, color: p.inkDim)),
              const SizedBox(width: 8),
              Text('${row.count} tr · ${row.count == 0 ? '—' : '${row.winRate.round()}%'}', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted)),
              const Spacer(),
              Text(row.count == 0 ? '—' : fmt.compactMoney(row.net), style: context.mono(size: 11.5, weight: FontWeight.w800, color: valueTone)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: row.count == 0 ? 0 : (math.max(4, row.barPct) / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: p.surfaceAlt,
              color: tone,
            ),
          ),
        ],
      ),
    );
  }
}

class _KvRow extends StatelessWidget {
  const _KvRow({required this.label, required this.value, this.tone, this.last = false});
  final String label, value;
  final Color? tone;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border), bottom: last ? BorderSide(color: p.border) : BorderSide.none)),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted))),
          Text(value, style: context.mono(size: 12, weight: FontWeight.w800, color: tone ?? p.ink)),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.color, required this.label, required this.value, this.valueTone});
  final Color color;
  final String label, value;
  final Color? valueTone;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2.5))),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: context.sans(size: 12.5, weight: FontWeight.w600, color: p.inkDim))),
        Text(value, style: context.mono(size: 13.5, weight: FontWeight.w800, color: valueTone ?? p.ink)),
      ],
    );
  }
}

/// Geometry shared by the chart painter, the hit-test and the animated marker
/// overlay so the marker lands on the exact trade point after resizing.
class _EquityChartLayout {
  _EquityChartLayout(this.size, this.points);
  final Size size;
  final List<EquityPoint> points;
  static const double padX = 12;
  static const double padTop = 10;
  static const double tickH = 16;
  static const double gap = 8;
  static const double ddH = 28;

  int get n => math.max(points.length - 1, 1);
  double get eqBottom => size.height - tickH - gap - ddH;
  double get eqH => eqBottom - padTop;
  double get ddTop => eqBottom + gap;
  double get maxValue => points.isEmpty ? 0 : math.max(0.0, points.fold<double>(0, (m, pt) => pt.value > m ? pt.value : m));
  double get minValue => points.isEmpty ? 0 : math.min(0.0, points.fold<double>(0, (m, pt) => pt.value < m ? pt.value : m));
  double get span => math.max(maxValue - minValue, 0.01);
  double get minDd => points.fold<double>(0, (m, pt) => pt.drawdown < m ? pt.drawdown : m);
  double get ddSpan => minDd < -0.004 ? -minDd : 1.0;

  double xAt(int i) => padX + (i / n) * math.max(size.width - padX * 2, 1);
  double yAt(double v) => padTop + ((maxValue - v) / span) * eqH;
  double ddY(double dd) => ddTop + (dd.abs() / ddSpan) * ddH;
}

/// Dual-track equity curve and drawdown ribbon with tap/drag inspection and
/// non-overlapping month ticks. The selected trade marker glides between dots
/// in an overlay instead of snapping in the painter.
class _EquityDrawdownChart extends StatefulWidget {
  const _EquityDrawdownChart({required this.points, required this.dotLabels, required this.selected, required this.onSelect});
  final List<EquityPoint> points;

  /// Accessible name for each trade dot, in trade order.
  final List<String> dotLabels;
  final int? selected;
  final ValueChanged<int> onSelect;

  @override
  State<_EquityDrawdownChart> createState() => _EquityDrawdownChartState();
}

class _EquityDrawdownChartState extends State<_EquityDrawdownChart> {
  static const double _height = 176;

  void _pick(Offset local, double width) {
    final count = widget.points.length - 1;
    if (count <= 0) return;
    final x = ((local.dx - _EquityChartLayout.padX) / math.max(width - _EquityChartLayout.padX * 2, 1)).clamp(0.0, 1.0);
    final nearest = (x * count).round().clamp(1, count);
    widget.onSelect(nearest);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final reduce = context.reduceMotion;
    final last = widget.points.isEmpty ? 0.0 : widget.points.last.value;
    final selected = widget.selected != null && widget.selected! > 0 && widget.selected! < widget.points.length ? widget.selected : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final layout = _EquityChartLayout(Size(width, _height), widget.points);
        final marker = selected == null ? null : Offset(layout.xAt(selected), layout.yAt(widget.points[selected].value));
        // Semantic buttons cover the dots that are actually painted: every
        // trade while the range is short, the end dot only on long ranges.
        // The chart itself is not a button, so pointer taps still reach the
        // gesture detector instead of a page-wide accessibility overlay.
        final tradeCount = math.max(widget.points.length - 1, 0);
        final showEveryDot = tradeCount <= 32;
        final spacing = tradeCount > 0 ? math.max(width - _EquityChartLayout.padX * 2, 1) / tradeCount : 32.0;
        final dotBox = spacing.clamp(14.0, 32.0);
        final dots = <Widget>[
          for (var i = 1; i < widget.points.length; i++)
            if (showEveryDot || i == widget.points.length - 1)
              Builder(builder: (context) {
                final dx = layout.xAt(i);
                final dy = layout.yAt(widget.points[i].value);
                return Positioned(
                  left: (dx - dotBox / 2).clamp(0.0, math.max(width - dotBox, 0.0)),
                  top: (dy - dotBox / 2).clamp(0.0, math.max(_height - dotBox, 0.0)),
                  width: dotBox,
                  height: dotBox,
                  child: Semantics(
                    container: true,
                    button: true,
                    selected: selected == i,
                    label: i - 1 < widget.dotLabels.length ? widget.dotLabels[i - 1] : null,
                    onTap: () => widget.onSelect(i),
                    child: const SizedBox.expand(),
                  ),
                );
              }),
        ];
        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Equity curve and drawdown chart. Tap a dot to inspect a trade.',
          child: SizedBox(
            width: width,
            height: _height,
            child: Stack(
              children: [
                // Pointer surface only: kept out of the semantics tree so the
                // browser never overlays an unlabeled tappable layer on the
                // chart. The dot buttons below are the accessible controls.
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _pick(d.localPosition, width),
                      onHorizontalDragUpdate: (d) => _pick(d.localPosition, width),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _EquityPainter(
                        layout: layout,
                        points: widget.points,
                        lineColor: count0Tone(p, last),
                        accent: p.accent,
                        border: p.borderStrong,
                        faint: p.faint,
                        red: p.red,
                        surface: p.surface,
                        labelStyle: context.mono(size: 9, weight: FontWeight.w600, color: p.faint),
                      ),
                    ),
                  ),
                ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: marker == null
                          ? const SizedBox.shrink()
                          : TweenAnimationBuilder<Offset>(
                              tween: Tween<Offset>(begin: marker, end: marker),
                              duration: reduce ? Duration.zero : const Duration(milliseconds: 300),
                              curve: Curves.easeOutCubic,
                              builder: (context, pos, _) => Stack(
                                children: [
                                  Positioned(
                                    left: pos.dx - 0.5,
                                    top: 4,
                                    width: 1,
                                    height: _height - _EquityChartLayout.tickH - _EquityChartLayout.gap - 4,
                                    child: ColoredBox(color: p.accent.withValues(alpha: 0.45)),
                                  ),
                                  Positioned(
                                    left: pos.dx - 9,
                                    top: pos.dy - 9,
                                    width: 18,
                                    height: 18,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.22), shape: BoxShape.circle),
                                      child: Center(
                                        child: Container(
                                          width: 9,
                                          height: 9,
                                          decoration: BoxDecoration(
                                            color: p.accent,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: p.surface, width: 1.5),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ...dots,
              ],
            ),
          ),
        );
      },
    );
  }
}

Color count0Tone(VaultPalette p, double value) => value >= -0.004 ? p.green : p.red;

class _EquityPainter extends CustomPainter {
  _EquityPainter({
    required this.layout,
    required this.points,
    required this.lineColor,
    required this.accent,
    required this.border,
    required this.faint,
    required this.red,
    required this.surface,
    required this.labelStyle,
  });

  final _EquityChartLayout layout;
  final List<EquityPoint> points;
  final Color lineColor, accent, border, faint, red, surface;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const padX = _EquityChartLayout.padX;
    const ddH = _EquityChartLayout.ddH;
    final eqBottom = layout.eqBottom;
    final ddTop = layout.ddTop;
    final n = layout.n;

    // Zero line (dashed).
    final zeroY = layout.yAt(0);
    final dash = Paint()
      ..color = border
      ..strokeWidth = 1;
    for (var x = padX; x < size.width - padX; x += 6) {
      canvas.drawLine(Offset(x, zeroY), Offset(math.min(x + 3, size.width - padX), zeroY), dash);
    }

    // Equity area + line.
    final line = Path()..moveTo(layout.xAt(0), layout.yAt(points[0].value));
    for (var i = 1; i < points.length; i++) {
      line.lineTo(layout.xAt(i), layout.yAt(points[i].value));
    }
    final area = Path.from(line)
      ..lineTo(layout.xAt(n), eqBottom)
      ..lineTo(layout.xAt(0), eqBottom)
      ..close();
    canvas.drawPath(area, Paint()..color = lineColor.withValues(alpha: 0.11));
    canvas.drawPath(
      line,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // One visible dot per trade while the range is small enough to tap; long
    // ranges keep only the end dot so the curve stays clean.
    for (var i = 1; i < points.length; i++) {
      final pt = Offset(layout.xAt(i), layout.yAt(points[i].value));
      final last = i == points.length - 1;
      if (n <= 32) {
        canvas.drawCircle(pt, last ? 3.8 : 3.2, Paint()..color = surface);
        canvas.drawCircle(pt, last ? 3.2 : 2.5, Paint()..color = lineColor);
      } else if (last) {
        canvas.drawCircle(pt, 3.4, Paint()..color = surface);
        canvas.drawCircle(pt, 2.8, Paint()..color = lineColor);
      }
    }

    // Drawdown ribbon at the bottom.
    canvas.drawLine(Offset(padX, ddTop), Offset(size.width - padX, ddTop), Paint()..color = border..strokeWidth = 0.8);
    if (layout.minDd < -0.004) {
      final dd = Path()..moveTo(layout.xAt(0), ddTop);
      for (var i = 0; i < points.length; i++) {
        dd.lineTo(layout.xAt(i), layout.ddY(points[i].drawdown));
      }
      dd.lineTo(layout.xAt(n), ddTop);
      dd.close();
      canvas.drawPath(dd, Paint()..color = red.withValues(alpha: 0.24));
      final ddLine = Path()..moveTo(layout.xAt(0), layout.ddY(points[0].drawdown));
      for (var i = 0; i < points.length; i++) {
        ddLine.lineTo(layout.xAt(i), layout.ddY(points[i].drawdown));
      }
      canvas.drawPath(
        ddLine,
        Paint()
          ..color = red.withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Month ticks: the tick mark sits under the ribbon and the label sits in
    // its own band below it, so the two can never overlap. Labels clamp inside
    // the chart and skip when they would touch the previous label.
    final tickBottom = ddTop + ddH;
    var lastLabelRight = -100.0;
    for (var i = 0; i < points.length; i++) {
      final date = points[i].date;
      if (date.length < 7) continue;
      final ym = date.substring(0, 7);
      final prevYm = i == 0 ? '' : (points[i - 1].date.length >= 7 ? points[i - 1].date.substring(0, 7) : '');
      if (ym == prevYm) continue;
      final month = int.tryParse(ym.substring(5, 7)) ?? 1;
      final painter = TextPainter(
        text: TextSpan(text: kMonthShort[month - 1], style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = layout.xAt(i);
      final dx = (x - painter.width / 2).clamp(padX, size.width - padX - painter.width);
      if (dx < lastLabelRight + 6) continue;
      canvas.drawLine(Offset(x, tickBottom + 1), Offset(x, tickBottom + 5), Paint()..color = faint..strokeWidth = 1);
      painter.paint(canvas, Offset(dx, size.height - _EquityChartLayout.tickH + 5));
      lastLabelRight = dx + painter.width;
    }
  }

  @override
  bool shouldRepaint(covariant _EquityPainter old) =>
      old.points != points || old.layout.size != layout.size || old.lineColor != lineColor || old.border != border || old.faint != faint;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.win, required this.loss, required this.breakeven, required this.winColor, required this.lossColor, required this.evenColor, required this.emptyColor});
  final double win, loss, breakeven;
  final Color winColor, lossColor, evenColor, emptyColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 6;
    const stroke = 9.0;
    final total = math.max(win + loss + breakeven, 0.0001);
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(center, radius, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = emptyColor);
    var start = -math.pi / 2;
    for (final seg in [(win, winColor), (loss, lossColor), (breakeven, evenColor)]) {
      if (seg.$1 <= 0) continue;
      final sweep = seg.$1 / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start,
        math.max(sweep - 0.05, 0.001),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt
          ..color = seg.$2,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => old.win != win || old.loss != loss || old.breakeven != breakeven;
}

/// Symbol Snapshot bottom sheet: net, profit factor, equity curve, 2×2 facts
/// and the trade history for one ticker.
class _SymbolSheet extends StatelessWidget {
  const _SymbolSheet({required this.controller, required this.symbol, required this.trades, required this.onOpenTrade});
  final VaultController controller;
  final String symbol;
  final List<Trade> trades;
  final ValueChanged<Trade> onOpenTrade;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final fmt = controller.fmt;
    final symTrades = trades.where((t) => t.symbol == symbol).toList()..sort((a, b) => '${a.date} ${a.entryTime ?? ''}'.compareTo('${b.date} ${b.entryTime ?? ''}'));
    final stats = aggregate(symTrades);
    final pf = stats.profitFactor;
    final pfLabel = pf == null ? (stats.grossWin > 0 ? '∞' : '—') : pf.toStringAsFixed(2);
    final cum = <double>[0];
    for (final t in symTrades) {
      cum.add(cum.last + tradePnl(t));
    }
    final expectancy = stats.count > 0 ? stats.net / stats.count : 0.0;
    Trade? best;
    Trade? worst;
    for (final t in symTrades) {
      if (best == null || tradePnl(t) > tradePnl(best)) best = t;
      if (worst == null || tradePnl(t) < tradePnl(worst)) worst = t;
    }
    final recentFirst = symTrades.reversed.toList();
    return VaultSheet(
      title: symbol,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${stats.count} trade${stats.count == 1 ? '' : 's'} · ${stats.wins}W / ${stats.losses}L${stats.breakeven > 0 ? ' / ${stats.breakeven}BE' : ''}',
            style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.muted),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(fmt.money(stats.net), style: context.mono(size: 30, weight: FontWeight.w800, letterSpacing: -1.2, color: pnlColor(context, stats.net))),
                ),
              ),
              Text('PF $pfLabel', style: context.mono(size: 12.5, weight: FontWeight.w600, color: p.muted)),
            ],
          ),
          const SizedBox(height: 12),
          Sparkline(values: cum, color: stats.net >= 0 ? p.green : p.red, height: 88, strokeWidth: 2.1),
          const SizedBox(height: 14),
          FactGrid(
            items: [
              FactItem('Win rate', stats.count == 0 ? '—' : percent(stats.winRate, 0), sub: '${stats.wins} wins of ${stats.wins + stats.losses} decided'),
              FactItem('Expectancy', stats.count == 0 ? '—' : fmt.money(expectancy), sub: 'Average per trade', tone: pnlColor(context, expectancy)),
              FactItem('Best trade', best == null ? '—' : fmt.compactMoney(tradePnl(best)), sub: best == null ? '—' : shortDate(best.date), tone: best == null ? null : pnlColor(context, tradePnl(best))),
              FactItem('Worst trade', worst == null ? '—' : fmt.compactMoney(tradePnl(worst)), sub: worst == null ? '—' : shortDate(worst.date), tone: worst == null ? null : pnlColor(context, tradePnl(worst))),
            ],
          ),
          const SizedBox(height: 18),
          Text('Trade history', style: context.sans(size: 13, weight: FontWeight.w800, letterSpacing: -0.1)),
          const SizedBox(height: 4),
          for (var i = 0; i < recentFirst.length; i++)
            Builder(builder: (context) {
              final t = recentFirst[i];
              final pnl = tradePnl(t);
              final out = tradeOutcome(t);
              final outLabel = out == TradeOutcome.win ? 'Win' : (out == TradeOutcome.loss ? 'Loss' : 'BE');
              return Pressable(
                onTap: () => onOpenTrade(t),
                semanticLabel: '${shortDate(t.date)} ${t.symbol}, ${fmt.money(pnl)}, open trade',
                excludeSemantics: true,
                button: false,
                pressedScale: 0.99,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(border: i == recentFirst.length - 1 ? null : Border(bottom: BorderSide(color: p.border))),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(shortDate(t.date), style: context.mono(size: 12.5, weight: FontWeight.w800, color: p.ink)),
                            const SizedBox(height: 2),
                            Text(
                              '${(t.entryTime ?? '').isEmpty ? '—' : t.entryTime} · $outLabel${(t.rr ?? '').isNotEmpty ? ' · R:R ${t.rr}' : ''}',
                              style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted),
                            ),
                          ],
                        ),
                      ),
                      Text(fmt.money(pnl), style: context.mono(size: 13.5, weight: FontWeight.w800, color: pnlColor(context, pnl))),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
