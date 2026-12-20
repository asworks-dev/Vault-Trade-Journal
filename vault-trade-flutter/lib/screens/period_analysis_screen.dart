// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/format.dart';
import '../logic/metrics.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/trade_peek_card.dart';
import '../widgets/ui.dart';
import 'trade_detail_screen.dart';

enum PeriodAnalysisKind { week, month, day, period }

/// What the deep-analysis screen shows: one week, one month, one day or a
/// custom period, with the same sections as the desktop period analysis.
class PeriodAnalysisTarget {
  const PeriodAnalysisTarget({
    required this.title,
    required this.kind,
    required this.subtitle,
    required this.trades,
    this.dayKey,
  });

  final String title;
  final PeriodAnalysisKind kind;
  final String subtitle;
  final List<Trade> trades;
  final String? dayKey;

  String get badge => switch (kind) {
        PeriodAnalysisKind.week => 'Week analysis',
        PeriodAnalysisKind.month => 'Month analysis',
        PeriodAnalysisKind.day => 'Day log',
        PeriodAnalysisKind.period => 'Period report',
      };
}

class _RiskRow {
  const _RiskRow({required this.trade, required this.targetR, required this.capture});
  final Trade trade;
  final double targetR;
  final double? capture;
}

double? _rrMultiple(String? rr) {
  final match = RegExp(r'^(\d+(?:\.\d+)?):(\d+(?:\.\d+)?)$').firstMatch(rr ?? '');
  if (match == null) return null;
  final risk = double.tryParse(match.group(1)!) ?? 0;
  final reward = double.tryParse(match.group(2)!) ?? 0;
  return risk > 0 ? reward / risk : null;
}

String _rLabel(double? value) => value == null ? '—' : '${value.toStringAsFixed(2)}R';

/// Deep report for one week, month, day or custom period: six KPIs, an
/// interactive cumulative P&L chart, win/loss split, day-by-day bars,
/// risk/reward stats, symbol breakdown and period facts. Mirrors the desktop
/// period analysis and exports the same trading-journal sheet as a PDF.
class PeriodAnalysisScreen extends StatefulWidget {
  const PeriodAnalysisScreen({super.key, required this.controller, required this.target});

  final VaultController controller;
  final PeriodAnalysisTarget target;

  @override
  State<PeriodAnalysisScreen> createState() => _PeriodAnalysisScreenState();
}

class _PeriodAnalysisScreenState extends State<PeriodAnalysisScreen> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant PeriodAnalysisScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.title != widget.target.title || oldWidget.target.trades.length != widget.target.trades.length) {
      _selectedIndex = null;
    }
  }

  void _share() {
    final target = widget.target;
    widget.controller.sharePeriodPdf(
      target.dayKey != null ? shortDate(target.dayKey!) : '${target.title} Report',
      List<Trade>.of(target.trades),
      dayKey: target.dayKey,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final reduce = context.reduceMotion;
    final controller = widget.controller;
    final target = widget.target;
    final fmt = controller.fmt;
    final trades = target.trades;
    final stats = aggregate(trades);
    final pf = stats.profitFactor;
    final pfLabel = pf == null ? (stats.grossWin > 0 ? '∞' : '—') : pf.toStringAsFixed(2);

    final ordered = [...trades]..sort((a, b) => '${a.date} ${a.entryTime ?? ''}'.compareTo('${b.date} ${b.entryTime ?? ''}'));
    final priced = [for (final t in ordered) (trade: t, pnl: tradePnl(t))];
    final cumulative = <double>[0];
    for (final item in priced) {
      cumulative.add(cumulative.last + item.pnl);
    }
    final curveLabels = [
      for (var i = 0; i < priced.length; i++) 'Chart dot ${i + 1} of ${priced.length}, ${priced[i].trade.symbol}, ${fmt.money(priced[i].pnl)}',
    ];
    final finalPnl = cumulative.last;
    var peak = 0.0;
    var maxDrawdown = 0.0;
    for (final value in cumulative) {
      if (value > peak) peak = value;
      if (value - peak < maxDrawdown) maxDrawdown = value - peak;
    }

    final days = byDay(trades).values.toList()..sort((a, b) => a.date.compareTo(b.date));
    DayStats? bestDay;
    DayStats? worstDay;
    for (final d in days) {
      if (bestDay == null || d.net > bestDay.net) bestDay = d;
      if (worstDay == null || d.net < worstDay.net) worstDay = d;
    }
    final bestTrade = priced.isEmpty ? null : priced.reduce((a, b) => a.pnl >= b.pnl ? a : b);
    final worstTrade = priced.isEmpty ? null : priced.reduce((a, b) => a.pnl <= b.pnl ? a : b);
    final greenDays = days.where((d) => d.net > 0.004).length;
    final redDays = days.where((d) => d.net < -0.004).length;
    final expectancy = stats.count == 0 ? 0.0 : stats.net / stats.count;
    final winRate = stats.winRate;

    // Risk / reward rows: trades with a stop under entry and a target over entry.
    final riskRows = <_RiskRow>[];
    for (final item in priced) {
      final trade = item.trade;
      final stop = trade.stopLoss;
      if (stop == null || !stop.isFinite || stop <= 0 || stop >= trade.entryPrice) continue;
      final targets = (trade.takeProfits ?? const <double>[]).where((v) => v.isFinite && v > trade.entryPrice).toList();
      if (targets.isEmpty) continue;
      final risk = trade.entryPrice - stop;
      final targetR = (targets.reduce(math.max) - trade.entryPrice) / risk;
      riskRows.add(_RiskRow(trade: trade, targetR: targetR, capture: trade.percentage));
    }
    double? average(Iterable<double> values) {
      final list = values.toList();
      return list.isEmpty ? null : list.reduce((a, b) => a + b) / list.length;
    }

    final avgTargetR = average(riskRows.map((r) => r.targetR));
    final avgPlannedR = average(riskRows.map((r) => _rrMultiple(r.trade.rr) ?? r.targetR));
    final captures = [for (final r in riskRows) if (r.capture != null) r.capture!];
    final avgCapture = average(captures);
    final oneRRate = riskRows.isEmpty ? 0.0 : riskRows.where((r) => r.targetR >= 1).length / riskRows.length * 100;
    final buckets = <({String label, bool positive, int count})>[
      (label: '< -1R', positive: false, count: riskRows.where((r) => r.targetR < -1).length),
      (label: '-1R – 0', positive: false, count: riskRows.where((r) => r.targetR >= -1 && r.targetR < 0).length),
      (label: '0 – 1R', positive: true, count: riskRows.where((r) => r.targetR >= 0 && r.targetR < 1).length),
      (label: '1R – 2R', positive: true, count: riskRows.where((r) => r.targetR >= 1 && r.targetR < 2).length),
      (label: '2R+', positive: true, count: riskRows.where((r) => r.targetR >= 2).length),
    ];

    // Symbol breakdown.
    final symbolMap = <String, ({int count, double net, int wins, int losses, List<String> dates})>{};
    for (final item in priced) {
      final prev = symbolMap[item.trade.symbol] ?? (count: 0, net: 0.0, wins: 0, losses: 0, dates: <String>[]);
      final wins = prev.wins + (item.pnl > 0.004 ? 1 : 0);
      final losses = prev.losses + (item.pnl < -0.004 ? 1 : 0);
      symbolMap[item.trade.symbol] = (
        count: prev.count + 1,
        net: prev.net + item.pnl,
        wins: wins,
        losses: losses,
        dates: [...prev.dates, item.trade.date]..sort(),
      );
    }
    final symbols = [
      for (final e in symbolMap.entries)
        (
          symbol: e.key,
          count: e.value.count,
          net: e.value.net,
          dates: e.value.dates,
          winRate: e.value.wins + e.value.losses == 0 ? 0.0 : e.value.wins / (e.value.wins + e.value.losses) * 100,
        ),
    ]..sort((a, b) => b.count != a.count ? b.count.compareTo(a.count) : b.net.compareTo(a.net));
    final maxSymbolCount = symbols.isEmpty ? 1 : symbols.map((s) => s.count).reduce(math.max);
    final maxDayAbs = days.isEmpty ? 1.0 : days.map((d) => d.net.abs()).reduce(math.max).clamp(1.0, double.infinity);

    final selected = _selectedIndex != null && _selectedIndex! >= 0 && _selectedIndex! < priced.length ? priced[_selectedIndex!] : null;
    final totalForDonut = math.max(stats.count, 1);
    final winShare = stats.wins / totalForDonut;
    final lossShare = stats.losses / totalForDonut;
    final beShare = stats.breakeven / totalForDonut;

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Container(
              height: 54,
              padding: const EdgeInsets.fromLTRB(6, 0, 10, 0),
              decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border))),
              child: Row(
                children: [
                  IconBtn(icon: Icons.arrow_back_ios_new_rounded, semanticLabel: 'Back', size: 38, iconSize: 16, onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(target.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 15, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1)),
                        const SizedBox(height: 1),
                        Text(
                          '${target.badge}${target.subtitle.isEmpty ? '' : ' · ${target.subtitle}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted, height: 1.2),
                        ),
                      ],
                    ),
                  ),
                  IconBtn(
                    icon: Icons.file_download_outlined,
                    semanticLabel: 'Share period report as PDF',
                    size: 38,
                    iconSize: 18,
                    onTap: controller.pdfBusy ? null : _share,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 30),
                children: [
                  // Six desktop KPIs.
                  VaultCard(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                    radius: 16,
                    shadow: false,
                    child: Column(
                      children: [
                        Row(children: [
                          _Kpi(label: 'Net P&L', value: stats.count == 0 ? '—' : fmt.money(stats.net), color: stats.count == 0 ? p.muted : pnlColor(context, stats.net)),
                          _Kpi(label: 'Win rate', value: stats.count == 0 ? '—' : percent(winRate)),
                          _Kpi(label: 'Profit factor', value: pfLabel),
                        ]),
                        const SizedBox(height: 9),
                        Row(children: [
                          _Kpi(label: 'Avg win', value: stats.wins == 0 ? '—' : fmt.money(stats.avgWin, signed: false, decimals: 0)),
                          _Kpi(label: 'Avg loss', value: stats.losses == 0 ? '—' : fmt.money(stats.avgLoss, signed: false, decimals: 0)),
                          _Kpi(label: 'Trades', value: '${stats.count}'),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Cumulative P&L with tap-to-inspect.
                  _Panel(
                    title: 'Cumulative P&L',
                    subtitle: priced.isEmpty ? 'No trades in this period' : 'Tap a dot to inspect a trade',
                    child: priced.isEmpty
                        ? _empty(context, 'No trades in this period.')
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height: 132,
                                child: _EquityCurve(
                                  values: cumulative,
                                  dotLabels: curveLabels,
                                  selectedIndex: _selectedIndex,
                                  onSelect: (index) => setState(() => _selectedIndex = index),
                                ),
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
                                  child: selected == null
                                      ? const SizedBox(width: double.infinity, key: ValueKey('no-trade'))
                                      : Padding(
                                          key: ValueKey('trade-${selected.trade.id}'),
                                          padding: const EdgeInsets.only(top: 10),
                                          child: TradePeekCard(
                                            index: _selectedIndex! + 1,
                                            total: priced.length,
                                            trade: selected.trade,
                                            pnl: selected.pnl,
                                            fmt: fmt,
                                            onOpen: () => Navigator.of(context).push(
                                              MaterialPageRoute<void>(builder: (_) => TradeDetailScreen(controller: controller, trade: selected.trade)),
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Text('${priced.length} closed trade${priced.length == 1 ? '' : 's'}', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.muted)),
                                  const Spacer(),
                                  Text('Ends at ${fmt.money(finalPnl)}', style: context.mono(size: 10.5, weight: FontWeight.w700, color: pnlColor(context, finalPnl))),
                                ],
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 10),

                  // Win / loss donut.
                  _Panel(
                    title: 'Win / loss',
                    subtitle: 'Excludes breakeven',
                    child: Row(
                      children: [
                        SizedBox(
                          width: 86,
                          height: 86,
                          child: CustomPaint(
                            painter: _DonutPainter(
                              win: winShare,
                              loss: lossShare,
                              breakeven: beShare,
                              winColor: p.green,
                              lossColor: p.red,
                              evenColor: p.gold,
                              emptyColor: p.surfaceAlt,
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(percent(winRate), style: context.mono(size: 14, weight: FontWeight.w800, height: 1.1)),
                                  Text('WIN RATE', style: context.eyebrow(size: 6.4, color: p.muted)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            children: [
                              _LegendRow(color: p.green, label: 'Wins', value: stats.wins),
                              const SizedBox(height: 7),
                              _LegendRow(color: p.red, label: 'Losses', value: stats.losses),
                              const SizedBox(height: 7),
                              _LegendRow(color: p.gold, label: 'Breakeven', value: stats.breakeven),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Day by day bars.
                  _Panel(
                    title: 'Day by day',
                    subtitle: 'Net P&L per session',
                    child: days.isEmpty
                        ? _empty(context, 'No sessions to chart.')
                        : Column(
                            children: [
                              SizedBox(
                                height: 104,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    for (var i = 0; i < days.length; i++)
                                      Expanded(
                                        child: _DayBar(
                                          day: days[i],
                                          maxAbs: maxDayAbs,
                                          label: days.length <= 9 || i.isEven ? shortDate(days[i].date) : '',
                                          fmt: fmt,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text('$greenDays green day${greenDays == 1 ? '' : 's'}', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.green)),
                                  const Spacer(),
                                  Text('$redDays red day${redDays == 1 ? '' : 's'}', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.red)),
                                ],
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 10),

                  // Risk / reward.
                  _Panel(
                    title: 'Risk / reward',
                    subtitle: riskRows.isEmpty
                        ? 'Needs stops and targets'
                        : '${riskRows.length} trade${riskRows.length == 1 ? '' : 's'} with stops and targets',
                    child: riskRows.isEmpty
                        ? _empty(context, 'Add a stop loss and take profit to unlock R-multiple analysis.')
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                _MiniKpi(label: 'Avg planned R', value: _rLabel(avgPlannedR)),
                                _MiniKpi(label: 'Avg target R', value: _rLabel(avgTargetR), color: avgTargetR == null ? null : pnlColor(context, avgTargetR)),
                                _MiniKpi(label: '1R+ rate', value: percent(oneRRate)),
                              ]),
                              const SizedBox(height: 9),
                              Row(children: [
                                _MiniKpi(label: 'Avg captured', value: avgCapture == null ? '—' : percent(avgCapture)),
                                const Expanded(child: SizedBox.shrink()),
                                const Expanded(child: SizedBox.shrink()),
                              ]),
                              const SizedBox(height: 12),
                              Text('Target R distribution', style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted)),
                              const SizedBox(height: 7),
                              for (final bucket in buckets) ...[
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    children: [
                                      SizedBox(width: 52, child: Text(bucket.label, style: context.mono(size: 9.5, weight: FontWeight.w600, color: p.inkDim))),
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(99),
                                          child: LinearProgressIndicator(
                                            value: riskRows.isEmpty ? 0 : (bucket.count / riskRows.length).clamp(0.0, 1.0),
                                            minHeight: 6,
                                            backgroundColor: p.surfaceAlt,
                                            color: bucket.positive ? p.green : p.red,
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: 24, child: Text('${bucket.count}', textAlign: TextAlign.right, style: context.mono(size: 10, weight: FontWeight.w700, color: p.inkDim))),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: 10),

                  // Symbol breakdown.
                  _Panel(
                    title: 'Symbol breakdown',
                    subtitle: 'Trade count, win rate and net by ticker',
                    child: symbols.isEmpty
                        ? _empty(context, 'No symbols traded.')
                        : Column(
                            children: [
                              for (var i = 0; i < symbols.length; i++) ...[
                                if (i > 0) VaultDivider(opacity: 0.6),
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 66,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(symbols[i].symbol, style: context.mono(size: 12, weight: FontWeight.w800)),
                                            Text(
                                              symbols[i].dates.map(shortDate).join(' · '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: context.sans(size: 8.8, weight: FontWeight.w500, color: p.muted),
                                            ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(width: 26, child: Text('${symbols[i].count}×', style: context.mono(size: 10, weight: FontWeight.w700, color: p.muted))),
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(99),
                                          child: LinearProgressIndicator(
                                            value: (symbols[i].count / maxSymbolCount).clamp(0.0, 1.0),
                                            minHeight: 5,
                                            backgroundColor: p.surfaceAlt,
                                            color: pnlColor(context, symbols[i].net),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      SizedBox(width: 36, child: Text(percent(symbols[i].winRate), textAlign: TextAlign.right, style: context.mono(size: 9.8, weight: FontWeight.w600, color: p.muted))),
                                      SizedBox(
                                        width: 66,
                                        child: Text(fmt.money(symbols[i].net), textAlign: TextAlign.right, style: context.mono(size: 10.5, weight: FontWeight.w700, color: pnlColor(context, symbols[i].net))),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: 10),

                  // Period facts. The outer border is painted by the decoration so
                  // clipping the rounded corners cannot hide the side lines.
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                    ),
                    child: Column(
                      children: [
                        IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            _Fact(label: 'Best day', value: bestDay == null ? '—' : '${fmt.money(bestDay.net)} · ${shortDate(bestDay.date)}', color: bestDay == null ? null : pnlColor(context, bestDay.net)),
                            Container(width: 1, color: p.border),
                            _Fact(label: 'Worst day', value: worstDay == null ? '—' : '${fmt.money(worstDay.net)} · ${shortDate(worstDay.date)}', color: worstDay == null ? null : pnlColor(context, worstDay.net)),
                          ]),
                        ),
                        Container(height: 1, color: p.border),
                        IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            _Fact(label: 'Best trade', value: bestTrade == null ? '—' : '${bestTrade.trade.symbol} · ${fmt.money(bestTrade.pnl)}', color: bestTrade == null ? null : pnlColor(context, bestTrade.pnl)),
                            Container(width: 1, color: p.border),
                            _Fact(label: 'Worst trade', value: worstTrade == null ? '—' : '${worstTrade.trade.symbol} · ${fmt.money(worstTrade.pnl)}', color: worstTrade == null ? null : pnlColor(context, worstTrade.pnl)),
                          ]),
                        ),
                        Container(height: 1, color: p.border),
                        IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            _Fact(label: 'Green days', value: '$greenDays'),
                            Container(width: 1, color: p.border),
                            _Fact(label: 'Red days', value: '$redDays', color: redDays > 0 ? p.red : null),
                          ]),
                        ),
                        Container(height: 1, color: p.border),
                        IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            _Fact(label: 'Expectancy', value: fmt.money(expectancy), color: pnlColor(context, expectancy)),
                            Container(width: 1, color: p.border),
                            _Fact(label: 'Max drawdown', value: fmt.money(maxDrawdown), color: maxDrawdown < -0.004 ? p.red : p.muted),
                          ]),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  VaultButton(
                    label: controller.pdfBusy ? 'Preparing PDF…' : 'Share this report as PDF',
                    icon: Icons.file_download_outlined,
                    variant: VaultButtonVariant.primary,
                    expand: true,
                    busy: controller.pdfBusy,
                    onTap: controller.pdfBusy ? null : _share,
                  ),
                  const AppSignature(padding: EdgeInsets.fromLTRB(0, 16, 0, 0)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _empty(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(text, style: context.sans(size: 11.5, weight: FontWeight.w500, color: context.vp.muted)),
    );

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.subtitle, required this.child});
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
      radius: 16,
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(title, style: context.sans(size: 13, weight: FontWeight.w800, letterSpacing: -0.1)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: context.sans(size: 9.8, weight: FontWeight.w500, color: p.muted)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value, this.color});
  final String label, value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted, height: 1.2)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: context.mono(size: 16, weight: FontWeight.w700, color: color ?? p.ink, letterSpacing: -0.3)),
          ),
        ],
      ),
    );
  }
}

class _MiniKpi extends StatelessWidget {
  const _MiniKpi({required this.label, required this.value, this.color});
  final String label, value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.2, weight: FontWeight.w500, color: p.muted, height: 1.2)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: context.mono(size: 13.5, weight: FontWeight.w700, color: color ?? p.ink, letterSpacing: -0.2)),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.color});
  final String label, value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 9, 10, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted, height: 1.2)),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, maxLines: 1, style: context.mono(size: 15, weight: FontWeight.w700, color: color ?? p.ink, letterSpacing: -0.2)),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.color, required this.label, required this.value});
  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.inkDim))),
        Text('$value', style: context.mono(size: 12, weight: FontWeight.w800)),
      ],
    );
  }
}

class _DayBar extends StatelessWidget {
  const _DayBar({required this.day, required this.maxAbs, required this.label, required this.fmt});
  final DayStats day;
  final double maxAbs;
  final String label;
  final Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final tone = pnlColor(context, day.net);
    final ratio = (day.net.abs() / maxAbs).clamp(0.03, 1.0);
    return Tooltip(
      message: '${shortDate(day.date)} · ${fmt.money(day.net)} · ${day.count} trade${day.count == 1 ? '' : 's'}',
      child: Column(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: day.net >= 0
                              ? FractionallySizedBox(heightFactor: ratio, child: Container(margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(color: tone, borderRadius: const BorderRadius.vertical(top: Radius.circular(2)))))
                              : const SizedBox.shrink(),
                        ),
                      ),
                      Container(height: 1, color: p.border),
                      Expanded(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: day.net < 0
                              ? FractionallySizedBox(heightFactor: ratio, child: Container(margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(color: tone, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(2)))))
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(height: 11, child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: context.mono(size: 7.4, weight: FontWeight.w600, color: p.muted)))),
        ],
      ),
    );
  }
}

class _EquityCurve extends StatefulWidget {
  const _EquityCurve({required this.values, required this.dotLabels, required this.selectedIndex, required this.onSelect});
  final List<double> values;

  /// Accessible name for each trade dot, in trade order.
  final List<String> dotLabels;
  final int? selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  State<_EquityCurve> createState() => _EquityCurveState();
}

class _EquityCurveState extends State<_EquityCurve> {
  static const double _height = 132;
  static const double _padX = 12;
  static const double _padY = 12;

  List<Offset> _pointsFor(double width) {
    final values = widget.values;
    if (values.isEmpty) return const [];
    final min = math.min(0.0, values.reduce(math.min));
    final max = math.max(0.0, values.reduce(math.max));
    final span = math.max(max - min, 0.01);
    final count = math.max(values.length - 1, 1);
    return [
      for (var i = 0; i < values.length; i++)
        Offset(
          _padX + (i / count) * math.max(width - _padX * 2, 1),
          _padY + ((max - values[i]) / span) * (_height - _padY * 2),
        ),
    ];
  }

  void _pick(Offset local, double width) {
    final count = widget.values.length - 1;
    if (count <= 0) return;
    final x = ((local.dx - _padX) / math.max(width - _padX * 2, 1)).clamp(0.0, 1.0);
    final nearest = (x * count).round().clamp(1, count);
    widget.onSelect(nearest - 1);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final reduce = context.reduceMotion;
    final last = widget.values.isEmpty ? 0.0 : widget.values.last;
    final selectedPoint = widget.selectedIndex == null || widget.selectedIndex! < 0 || widget.selectedIndex! + 1 >= widget.values.length
        ? null
        : widget.selectedIndex! + 1;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final points = _pointsFor(width);
        final marker = selectedPoint == null ? null : points[selectedPoint];
        final count = math.max(points.length - 1, 0);
        // One semantic button per dot: screen readers and browsers with
        // accessibility on can select an exact trade. The chart itself is not
        // a button, so pointer taps still reach the gesture detector below.
        final spacing = count > 0 ? math.max(width - _padX * 2, 1) / count : 32.0;
        final dotBox = spacing.clamp(14.0, 32.0);
        final dots = <Widget>[
          for (var i = 1; i < points.length; i++)
            Positioned(
              left: (points[i].dx - dotBox / 2).clamp(0.0, math.max(width - dotBox, 0.0)),
              top: (points[i].dy - dotBox / 2).clamp(0.0, math.max(_height - dotBox, 0.0)),
              width: dotBox,
              height: dotBox,
              child: Semantics(
                container: true,
                button: true,
                selected: widget.selectedIndex == i - 1,
                label: i - 1 < widget.dotLabels.length ? widget.dotLabels[i - 1] : null,
                onTap: () => widget.onSelect(i - 1),
                child: const SizedBox.expand(),
              ),
            ),
        ];
        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Cumulative P&L by trade. Tap a dot to inspect a trade.',
          child: SizedBox(
            height: _height,
            width: width,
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
                        values: widget.values,
                        points: points,
                        lineColor: pnlColor(context, last),
                        gridColor: p.border,
                        surface: p.surface,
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
                              duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                              builder: (context, pos, _) => Stack(
                                children: [
                                  Positioned(
                                    left: pos.dx - 0.5,
                                    top: 6,
                                    width: 1,
                                    height: _height - 12,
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

class _EquityPainter extends CustomPainter {
  _EquityPainter({required this.values, required this.points, required this.lineColor, required this.gridColor, required this.surface});
  final List<double> values;
  final List<Offset> points;
  final Color lineColor, gridColor, surface;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || points.isEmpty) return;
    const padX = _EquityCurveState._padX;
    const padY = _EquityCurveState._padY;
    final min = math.min(0.0, values.reduce(math.min));
    final max = math.max(0.0, values.reduce(math.max));
    final span = math.max(max - min, 0.01);
    final zeroY = padY + ((max - 0) / span) * (size.height - padY * 2);

    canvas.drawLine(Offset(padX, zeroY), Offset(size.width - padX, zeroY), Paint()..color = gridColor..strokeWidth = 0.8);

    final area = Path()..moveTo(points.first.dx, size.height - padY);
    for (final pt in points) {
      area.lineTo(pt.dx, pt.dy);
    }
    area.lineTo(points.last.dx, size.height - padY);
    area.close();
    canvas.drawPath(area, Paint()..color = lineColor.withValues(alpha: 0.12));

    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final pt in points.skip(1)) {
      line.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // Every trade is a visible dot so it reads as a tap target. A surface ring
    // keeps the dot readable where the line passes through it.
    for (var i = 1; i < points.length; i++) {
      final pt = points[i];
      final last = i == points.length - 1;
      canvas.drawCircle(pt, last ? 3.6 : 3.0, Paint()..color = surface);
      canvas.drawCircle(pt, last ? 3.0 : 2.4, Paint()..color = lineColor);
    }
  }

  @override
  bool shouldRepaint(covariant _EquityPainter old) =>
      old.values != values || old.points != points || old.lineColor != lineColor || old.surface != surface || old.gridColor != gridColor;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.win,
    required this.loss,
    required this.breakeven,
    required this.winColor,
    required this.lossColor,
    required this.evenColor,
    required this.emptyColor,
  });
  final double win, loss, breakeven;
  final Color winColor, lossColor, evenColor, emptyColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 6;
    const stroke = 10.0;
    final total = win + loss + breakeven;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = emptyColor,
    );
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final seg in [(win, winColor), (loss, lossColor), (breakeven, evenColor)]) {
      if (seg.$1 <= 0) continue;
      final sweep = seg.$1 / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start,
        math.max(sweep - 0.035, 0.001),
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
