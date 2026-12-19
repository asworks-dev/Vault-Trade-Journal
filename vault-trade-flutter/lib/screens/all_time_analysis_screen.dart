// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/all_time_analysis.dart';
import '../logic/format.dart';
import '../theme/tokens.dart';
import '../widgets/ui.dart';

/// All-Time Analysis: 12 KPIs, equity + drawdown, outcome donut, month /
/// weekday / time bars, streaks, R buckets, leaders and insight cards.
class AllTimeAnalysisScreen extends StatelessWidget {
  const AllTimeAnalysisScreen({super.key, required this.controller});
  final VaultController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final fmt = controller.fmt;
        final ranges = AnalysisRange.values;
        final range = ranges[controller.analysisRangeIndex.clamp(0, ranges.length - 1)];
        final model = analyzeTrades(controller.trades, range, DateTime.now(), fmt);

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 118),
          children: [
            SegmentedControl(
              semanticLabel: 'Analysis range',
              value: '${controller.analysisRangeIndex}',
              options: const [
                SegmentOption('All time', '0'),
                SegmentOption('12 mo', '1'),
                SegmentOption('90 days', '2'),
                SegmentOption('30 days', '3'),
              ],
              onChanged: (value) => controller.setAnalysisRange(int.tryParse(value) ?? 0),
            ),
            const SizedBox(height: 9),
            _AnalysisHero(model: model, fmt: fmt),
            if (model.count == 0) ...[
              const SizedBox(height: 10),
              VaultCard(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                child: Column(
                  children: [
                    Icon(Icons.query_stats_rounded, size: 32, color: p.muted),
                    const SizedBox(height: 10),
                    Text('No trades in this range', style: context.display(size: 26)),
                    const SizedBox(height: 5),
                    Text(
                      controller.trades.isEmpty
                          ? 'Record trades in the Journal and this page fills with your equity curve, streaks and edge patterns.'
                          : 'Widen the range to include older trades, or add new tickets to the Journal.',
                      textAlign: TextAlign.center,
                      style: context.sans(size: 13, color: p.muted, weight: FontWeight.w500, height: 1.5),
                    ),
                    if (controller.trades.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      VaultButton(label: 'View all time', icon: Icons.all_inclusive_rounded, expand: true, onTap: () => controller.setAnalysisRange(0)),
                    ],
                  ],
                ),
              ),
            ],
            if (model.count > 0) ...[
              const SizedBox(height: 12),
              const SectionHeader('Read on your edge', subtitle: 'Swipe for strengths, leaks and momentum'),
              const SizedBox(height: 8),
              SizedBox(
                height: 128,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: model.insights.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final insight = model.insights[i];
                    final tone = _insightColor(p, insight.tone);
                    return Container(
                      width: 256,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(width: 8, height: 8, decoration: BoxDecoration(color: tone, shape: BoxShape.circle)),
                              const SizedBox(width: 6),
                              Text(insight.tag.toUpperCase(), style: context.eyebrow(size: 9.5, color: tone)),
                              const Spacer(),
                              Text('${i + 1}/${model.insights.length}', style: context.mono(size: 9.5, weight: FontWeight.w600, color: p.faint)),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(insight.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.sans(size: 13.5, weight: FontWeight.w800, height: 1.25)),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Text(insight.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.38)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              const SectionHeader('Twelve numbers', subtitle: 'The complete scorecard for this range'),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = (constraints.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final kpi in model.kpis) SizedBox(width: width, child: _KpiTile(kpi: kpi)),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              VaultCard(
                padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
                radius: 12,
                shadow: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader('Equity & drawdown', subtitle: 'Running net P&L plus the fall from each peak'),
                    const SizedBox(height: 10),
                    Sparkline(values: [for (final e in model.equity) e.value], color: model.equityEnd >= 0 ? p.accent : p.red, height: 92, strokeWidth: 2.2),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        MiniStat(label: 'Equity end', value: fmt.money(model.equityEnd), color: pnlColor(context, model.equityEnd)),
                        const Spacer(),
                        MiniStat(label: 'Max drawdown', value: fmt.money(model.maxDrawdown <= -0.004 ? model.maxDrawdown : 0, signed: model.maxDrawdown <= -0.004), color: model.maxDrawdown <= -0.004 ? p.red : p.muted, alignEnd: true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('DRAWDOWN FROM PEAK', style: context.eyebrow(size: 8.4, color: p.muted)),
                    const SizedBox(height: 4),
                    Sparkline(values: [for (final e in model.equity) e.drawdown], color: p.red, height: 34, strokeWidth: 1.6),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              VaultCard(
                padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
                radius: 12,
                shadow: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader('Outcome split', subtitle: 'Every closed trade in this range'),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        SizedBox(
                          width: 112,
                          height: 112,
                          child: CustomPaint(
                            painter: _DonutPainter(win: model.stats.wins.toDouble(), loss: model.stats.losses.toDouble(), breakeven: model.stats.breakeven.toDouble(), winColor: p.green, lossColor: p.red, evenColor: p.gold, emptyColor: p.heat.empty),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(percent(model.stats.winRate), style: context.mono(size: 16.5, weight: FontWeight.w800)),
                                  Text('WIN RATE', style: context.eyebrow(size: 7.8, color: p.muted)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            children: [
                              _LegendRow(color: p.green, label: 'Wins', value: '${model.stats.wins}', pct: model.count == 0 ? 0 : model.stats.wins / model.count),
                              const SizedBox(height: 8),
                              _LegendRow(color: p.red, label: 'Losses', value: '${model.stats.losses}', pct: model.count == 0 ? 0 : model.stats.losses / model.count),
                              const SizedBox(height: 8),
                              _LegendRow(color: p.gold, label: 'Breakeven', value: '${model.stats.breakeven}', pct: model.count == 0 ? 0 : model.stats.breakeven / model.count),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _BarSectionCard(
                title: 'Month by month',
                subtitle: model.monthSubtitle,
                footer: model.monthSubtitle == 'Net P&L per month' ? null : model.bestMonthLabel,
                child: model.months.isEmpty
                    ? _emptyNote(context, 'No months with trades in this range.')
                    : _MonthBars(months: model.months, fmt: fmt),
              ),
              const SizedBox(height: 10),
              _BarSectionCard(
                title: 'Weekday rhythm',
                subtitle: 'How each day of the week treats you',
                footer: model.weekdayNote,
                child: Column(children: [for (final row in model.weekdays) _BucketBarRow(row: row, fmt: fmt)]),
              ),
              const SizedBox(height: 10),
              _BarSectionCard(
                title: 'Time of day',
                subtitle: 'Entry-time buckets (exchange local time)',
                footer: model.timeNote,
                child: Column(children: [for (final row in model.timeRows) _BucketBarRow(row: row, fmt: fmt)]),
              ),
              const SizedBox(height: 10),
              VaultCard(
                padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
                radius: 12,
                shadow: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader('Streaks', subtitle: 'Last 20 trades, oldest to newest'),
                    const SizedBox(height: 10),
                    if (model.streaks.outcomes.isEmpty)
                      _emptyNote(context, 'No streak data yet.')
                    else
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final o in model.streaks.outcomes)
                            Container(
                              width: 11.5,
                              height: 11.5,
                              decoration: BoxDecoration(
                                color: o == 'win' ? p.green : (o == 'loss' ? p.red : p.gold),
                                borderRadius: BorderRadius.circular(3.5),
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        MiniStat(label: 'Live streak', value: model.streaks.currentLabel, color: _toneColor(p, model.streaks.currentTone)),
                        const Spacer(),
                        MiniStat(label: 'Best win run', value: '${model.streaks.bestWin}', color: p.green, alignEnd: true),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        MiniStat(label: 'Worst loss run', value: '${model.streaks.worstLoss}', color: p.red),
                        const Spacer(),
                        MiniStat(label: 'Avg win streak', value: model.streaks.avgWin, alignEnd: true),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              VaultCard(
                padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
                radius: 12,
                shadow: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader('R multiples', subtitle: 'Result in units of planned risk'),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 108,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final b in model.rBuckets)
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text('${b.count}', style: context.mono(size: 11, weight: FontWeight.w800)),
                                  const SizedBox(height: 4),
                                  Container(
                                    height: 60 * (b.pct.clamp(0.0, 1.0) == 0 ? 0.03 : b.pct.clamp(0.03, 1.0)).toDouble(),
                                    margin: const EdgeInsets.symmetric(horizontal: 6),
                                    decoration: BoxDecoration(
                                      color: b.label.contains('< 0') ? p.red : (b.label.contains('3R') ? p.accent : p.accent.withValues(alpha: 0.55)),
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(b.label, style: context.mono(size: 9.5, weight: FontWeight.w700, color: p.muted)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(model.rNote, style: context.sans(size: 11, color: p.muted, weight: FontWeight.w500, height: 1.38)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              VaultCard(
                padding: const EdgeInsets.fromLTRB(13, 13, 13, 11),
                radius: 12,
                shadow: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeader('Symbol leaders', subtitle: '${model.totalSymbols} ticker${model.totalSymbols == 1 ? '' : 's'} traded · ranked by activity'),
                    const SizedBox(height: 10),
                    if (model.leaders.isEmpty)
                      _emptyNote(context, 'No symbols in this range.')
                    else
                      for (var i = 0; i < model.leaders.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              SizedBox(width: 22, child: Text('${i + 1}', style: context.display(size: 18, color: i == 0 ? p.accent : p.muted, height: 1))),
                              SizedBox(width: 58, child: Text(model.leaders[i].symbol, style: context.mono(size: 11.8, weight: FontWeight.w800))),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(99),
                                      child: LinearProgressIndicator(
                                        value: (model.leaders[i].barPct / 100).clamp(0.0, 1.0),
                                        minHeight: 5,
                                        backgroundColor: p.surfaceAlt.withValues(alpha: 0.7),
                                        color: pnlColor(context, model.leaders[i].net),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text('${model.leaders[i].count} trades · ${percent(model.leaders[i].winRate)} win', style: context.sans(size: 9.8, weight: FontWeight.w600, color: p.muted)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(fmt.money(model.leaders[i].net, decimals: 0), style: context.mono(size: 11.2, weight: FontWeight.w700, color: pnlColor(context, model.leaders[i].net))),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              VaultButton(
                label: controller.pdfBusy ? 'Preparing PDF…' : 'Share this analysis as PDF',
                icon: Icons.picture_as_pdf_outlined,
                variant: VaultButtonVariant.primary,
                expand: true,
                busy: controller.pdfBusy,
                onTap: controller.pdfBusy ? null : () => controller.shareAnalysisPdf(range),
              ),
            ],
          ],
        );
      },
    );
  }
}

Color _insightColor(VaultPalette p, String tone) => switch (tone) {
      'gold' => p.gold,
      'green' => p.green,
      'accent' => p.accent,
      _ => p.muted,
    };

Color _toneColor(VaultPalette p, String tone) => switch (tone) {
      'pos' => p.green,
      'neg' => p.red,
      _ => p.muted,
    };

class _AnalysisHero extends StatelessWidget {
  const _AnalysisHero({required this.model, required this.fmt});
  final AnalysisModel model;
  final Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final net = model.stats.net;
    final netColor = pnlColor(context, net);
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      radius: 12,
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('NET P&L · ${model.range.label.toUpperCase()}', style: context.eyebrow(size: 8.2, color: p.muted))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(5)),
                child: Text(model.edgeLabel, style: context.mono(size: 8.2, weight: FontWeight.w700, color: p.accent)),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(fmt.money(net), style: context.mono(size: 24, weight: FontWeight.w800, color: netColor, height: 1.05, letterSpacing: -0.7)),
          const SizedBox(height: 3),
          Text(model.showing, style: context.sans(size: 10.6, color: p.muted, weight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.kpi});
  final AnalysisKpi kpi;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final color = _toneColor(p, kpi.tone);
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      radius: 12,
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(kpi.label.toUpperCase(), style: context.eyebrow(size: 8, color: p.muted)),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(kpi.value, style: context.mono(size: 16.5, weight: FontWeight.w800, color: kpi.tone == 'neutral' ? p.ink : color)),
          ),
          const SizedBox(height: 4),
          Text(kpi.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.sans(size: 10, weight: FontWeight.w500, color: p.muted, height: 1.32)),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.win, required this.loss, required this.breakeven, required this.winColor, required this.lossColor, required this.evenColor, required this.emptyColor});
  final double win, loss, breakeven;
  final Color winColor, lossColor, evenColor, emptyColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 8;
    const stroke = 15.0;
    final total = win + loss + breakeven;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = emptyColor;
    canvas.drawCircle(center, radius, bg);
    if (total <= 0) return;
    var start = -math.pi / 2;
    final segments = [(win, winColor), (loss, lossColor), (breakeven, evenColor)];
    for (final seg in segments) {
      if (seg.$1 <= 0) continue;
      final sweep = seg.$1 / total * math.pi * 2;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt
        ..color = seg.$2;
      canvas.drawArc(rect, start, sweep - 0.035, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => old.win != win || old.loss != loss || old.breakeven != breakeven;
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.color, required this.label, required this.value, required this.pct});
  final Color color;
  final String label;
  final String value;
  final double pct;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2.5))),
        const SizedBox(width: 7),
        Expanded(child: Text(label, style: context.sans(size: 11.8, weight: FontWeight.w700, color: p.inkDim))),
        Text(value, style: context.mono(size: 11.8, weight: FontWeight.w800)),
        const SizedBox(width: 6),
        SizedBox(width: 38, child: Text(percent(pct * 100), textAlign: TextAlign.right, style: context.mono(size: 10, weight: FontWeight.w600, color: p.muted))),
      ],
    );
  }
}

class _BarSectionCard extends StatelessWidget {
  const _BarSectionCard({required this.title, required this.subtitle, required this.child, this.footer});
  final String title;
  final String subtitle;
  final String? footer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
      radius: 12,
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title, subtitle: subtitle),
          const SizedBox(height: 10),
          child,
          if (footer != null && footer!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
              decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(8)),
              child: Text(footer!, style: context.sans(size: 11, weight: FontWeight.w600, color: p.inkDim, height: 1.38)),
            ),
          ],
        ],
      ),
    );
  }
}

Widget _emptyNote(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text, style: context.sans(size: 11.5, weight: FontWeight.w500, color: context.vp.muted)),
    );

class _MonthBars extends StatelessWidget {
  const _MonthBars({required this.months, required this.fmt});
  final List<MonthlyBar> months;
  final Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final maxAbs = months.fold<double>(1, (m, b) => b.net.abs() > m ? b.net.abs() : m);
    return Column(
      children: [
        for (final m in months)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              children: [
                SizedBox(width: 74, child: Text('${m.label} ${m.key.substring(2, 4)}', style: context.mono(size: 10.5, weight: FontWeight.w700, color: p.muted))),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: (m.net.abs() / maxAbs).clamp(m.net.abs() > 0 ? 0.03 : 0.0, 1.0),
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          color: m.net.abs() <= 0.004 ? p.heat.evenAt(1) : pnlColor(context, m.net),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 74,
                  child: Text(fmt.compactMoney(m.net), textAlign: TextAlign.right, style: context.mono(size: 11, weight: FontWeight.w700, color: m.net.abs() <= 0.004 ? p.muted : pnlColor(context, m.net))),
                ),
                const SizedBox(width: 6),
                SizedBox(width: 24, child: m.best ? Icon(Icons.star_rounded, size: 15, color: p.gold) : null),
              ],
            ),
          ),
      ],
    );
  }
}

class _BucketBarRow extends StatelessWidget {
  const _BucketBarRow({required this.row, required this.fmt});
  final BucketRow row;
  final Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final tone = row.count == 0 ? p.muted : pnlColor(context, row.net);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(width: 86, child: Text(row.label, style: context.sans(size: 12, weight: FontWeight.w700))),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: (row.barPct / 100).clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: p.surfaceAlt.withValues(alpha: 0.65),
                    color: tone,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 70,
                child: Text(fmt.money(row.net, decimals: 0), textAlign: TextAlign.right, style: context.mono(size: 10.5, weight: FontWeight.w700, color: tone)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 86, top: 3),
            child: Text(
              row.count == 0 ? 'No trades' : '${row.count} trade${row.count == 1 ? '' : 's'} · ${percent(row.winRate)} win rate',
              style: context.sans(size: 10, weight: FontWeight.w500, color: p.muted),
            ),
          ),
        ],
      ),
    );
  }
}
