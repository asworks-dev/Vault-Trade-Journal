// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/calendar.dart';
import '../logic/defaults.dart';
import '../logic/format.dart';
import '../logic/metrics.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/ui.dart';

/// Consistency: year and month P&L heat maps with summary stats, legend and a
/// day sheet that jumps straight into the journal for that date.
class ConsistencyScreen extends StatefulWidget {
  const ConsistencyScreen({super.key, required this.controller});
  final VaultController controller;

  @override
  State<ConsistencyScreen> createState() => _ConsistencyScreenState();
}

class _ConsistencyScreenState extends State<ConsistencyScreen> {
  String _view = 'year';
  late int _year;
  late DateTime _month;

  VaultController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = DateTime(now.year, now.month);
  }

  Map<String, DayStats> get _allDays => byDay(controller.trades);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final fmt = controller.fmt;
        final allDays = _allDays;
        final days = _view == 'year'
            ? {
                for (final e in allDays.entries)
                  if (e.key.startsWith('$_year-')) e.key: e.value,
              }
            : {
                for (final e in allDays.entries)
                  if (e.key.startsWith('${_month.year}-${_month.month.toString().padLeft(2, '0')}')) e.key: e.value,
              };
        final sortedDays = days.values.toList()..sort((a, b) => a.date.compareTo(b.date));
        final net = sortedDays.fold<double>(0, (s, d) => s + d.net);
        final green = sortedDays.where((d) => d.net > 0.004).length;
        final trades = sortedDays.fold<int>(0, (s, d) => s + d.count);
        final wins = sortedDays.fold<int>(0, (s, d) => s + d.wins);
        final losses = sortedDays.fold<int>(0, (s, d) => s + d.losses);
        DayStats? best;
        DayStats? worst;
        for (final d in sortedDays) {
          if (best == null || d.net > best.net) best = d;
          if (worst == null || d.net < worst.net) worst = d;
        }
        var streak = 0;
        var longest = 0;
        for (final d in sortedDays) {
          if (d.net > 0.004) {
            streak++;
            if (streak > longest) longest = streak;
          } else {
            streak = 0;
          }
        }
        final maxAbs = sortedDays.fold<double>(1, (m, d) => d.net.abs() > m ? d.net.abs() : m);
        final winRate = wins + losses == 0 ? 0.0 : wins / (wins + losses) * 100;

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 118),
          children: [
            SegmentedControl(
              semanticLabel: 'Consistency view',
              value: _view,
              height: 38,
              options: const [SegmentOption('Year map', 'year'), SegmentOption('Month map', 'month')],
              onChanged: (value) => setState(() => _view = value),
            ),
            const SizedBox(height: 9),
            _ConsistencyHero(
              year: _year,
              month: _month,
              fmt: fmt,
              isYear: _view == 'year',
              net: net,
              days: sortedDays.length,
              green: green,
              trades: trades,
              maxAbs: maxAbs,
              allDays: allDays,
              onPrev: () => setState(() {
                if (_view == 'year') {
                  _year -= 1;
                } else {
                  _month = DateTime(_month.year, _month.month - 1);
                }
              }),
              onNext: () => setState(() {
                if (_view == 'year') {
                  _year += 1;
                } else {
                  _month = DateTime(_month.year, _month.month + 1);
                }
              }),
              onToday: () => setState(() {
                final now = DateTime.now();
                _year = now.year;
                _month = DateTime(now.year, now.month);
              }),
            ),
            const SizedBox(height: 10),
            VaultCard(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              radius: 12,
              shadow: false,
              child: _view == 'year'
                  ? _YearMap(year: _year, allDays: allDays, maxAbs: maxAbs, fmt: fmt, onTapDay: (date) => _openDay(context, date, allDays))
                  : _MonthMap(month: _month, allDays: allDays, maxAbs: maxAbs, fmt: fmt, onTapDay: (date) => _openDay(context, date, allDays)),
            ),
            const SizedBox(height: 8),
            _HeatLegend(maxAbs: maxAbs),
            const SizedBox(height: 12),
            SectionHeader('Summary', subtitle: _view == 'year' ? 'All activity in $_year' : monthTitle(_month)),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = (constraints.maxWidth - 8) / 2;
                final items = <({String label, String value, String sub, Color? color})>[
                  (label: 'Net P&L', value: fmt.money(net), sub: '$trades trade${trades == 1 ? '' : 's'}', color: net.abs() <= 0.004 ? null : pnlColor(context, net)),
                  (label: 'Trading days', value: '${sortedDays.length}', sub: 'Days with at least one trade', color: null),
                  (label: 'Green days', value: green == 0 && sortedDays.isEmpty ? '—' : '$green / ${sortedDays.length}', sub: sortedDays.isEmpty ? 'No sessions yet' : '${(green / sortedDays.length * 100).round()}% of sessions', color: green > 0 ? p.green : null),
                  (label: 'Win rate', value: wins + losses == 0 ? '—' : percent(winRate), sub: '$wins W · $losses L', color: null),
                  (label: 'Best day', value: best == null ? '—' : fmt.money(best.net, decimals: 0), sub: best == null ? '—' : shortDate(best.date), color: best == null ? null : pnlColor(context, best.net)),
                  (label: 'Worst day', value: worst == null ? '—' : fmt.money(worst.net, decimals: 0), sub: worst == null ? '—' : shortDate(worst.date), color: worst == null ? null : pnlColor(context, worst.net)),
                  (label: 'Green streak', value: '$longest day${longest == 1 ? '' : 's'}', sub: 'Most green days in a row', color: longest > 0 ? p.green : null),
                  (label: 'Avg day', value: sortedDays.isEmpty ? '—' : fmt.money(net / sortedDays.length, decimals: 0), sub: 'Net per trading day', color: sortedDays.isEmpty ? null : pnlColor(context, net)),
                ];
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in items)
                      SizedBox(
                        width: width,
                        child: VaultCard(
                          padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                          radius: 12,
                          shadow: false,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.label.toUpperCase(), style: context.eyebrow(size: 8, color: p.muted)),
                              const SizedBox(height: 5),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(item.value, style: context.mono(size: 15.5, weight: FontWeight.w800, color: item.color ?? p.ink)),
                              ),
                              const SizedBox(height: 3),
                              Text(item.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10, weight: FontWeight.w500, color: p.muted)),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.touch_app_rounded, size: 14, color: p.muted),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Tap any day for its result, or open it straight in the Journal to review the tickets.',
                      style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  void _openDay(BuildContext context, String date, Map<String, DayStats> days) {
    final trades = controller.tradesForDay(date);
    showVaultSheet<void>(
      context: context,
      builder: (ctx) => _DaySheet(controller: controller, date: date, trades: trades, stats: days[date]),
    );
  }
}

class _ConsistencyHero extends StatelessWidget {
  const _ConsistencyHero({
    required this.year,
    required this.month,
    required this.fmt,
    required this.isYear,
    required this.net,
    required this.days,
    required this.green,
    required this.trades,
    required this.maxAbs,
    required this.allDays,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
  });

  final int year;
  final DateTime month;
  final Fmt fmt;
  final bool isYear;
  final double net;
  final int days;
  final int green;
  final int trades;
  final double maxAbs;
  final Map<String, DayStats> allDays;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final title = isYear ? '$year' : monthTitle(month);
    final subtitle = isYear ? 'CONSISTENCY MAP' : 'MONTH BY MONTH';
    final netColor = trades == 0 ? p.muted : pnlColor(context, net);
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      radius: 12,
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _HeroArrow(icon: Icons.chevron_left_rounded, label: isYear ? 'Previous year' : 'Previous month', onTap: onPrev),
              Expanded(
                child: Column(
                  children: [
                    Text(subtitle, style: context.eyebrow(size: 8.4, color: p.muted)),
                    const SizedBox(height: 2),
                    Text(title, textAlign: TextAlign.center, style: context.sans(size: 16, weight: FontWeight.w800, height: 1.1)),
                  ],
                ),
              ),
              _HeroArrow(icon: Icons.chevron_right_rounded, label: isYear ? 'Next year' : 'Next month', onTap: onNext),
            ],
          ),
          const SizedBox(height: 6),
          Container(height: 1, color: p.border),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('NET RESULT', style: context.eyebrow(size: 8, color: p.muted)),
                    const SizedBox(height: 3),
                    Text(
                      trades == 0 ? 'No trades yet' : fmt.money(net, decimals: 0),
                      style: context.mono(size: 22, weight: FontWeight.w800, color: netColor, height: 1.05, letterSpacing: -0.6),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$days trading day${days == 1 ? '' : 's'} · $green green · $trades trade${trades == 1 ? '' : 's'}',
                      style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted),
                    ),
                  ],
                ),
              ),
              Pressable(
                onTap: onToday,
                semanticLabel: 'Jump to today',
                excludeSemantics: true,
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: p.border)),
                  alignment: Alignment.center,
                  child: Text('Today', style: context.sans(size: 10.8, weight: FontWeight.w700, color: p.accent)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroArrow extends StatelessWidget {
  const _HeroArrow({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      excludeSemantics: true,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: context.vp.border)),
        alignment: Alignment.center,
        child: Icon(icon, size: 18, color: context.vp.muted),
      ),
    );
  }
}

class _YearMap extends StatefulWidget {
  const _YearMap({required this.year, required this.allDays, required this.maxAbs, required this.fmt, required this.onTapDay});
  final int year;
  final Map<String, DayStats> allDays;
  final double maxAbs;
  final Fmt fmt;
  final ValueChanged<String> onTapDay;

  @override
  State<_YearMap> createState() => _YearMapState();
}

class _YearMapState extends State<_YearMap> {
  static const double _cell = 14.0;
  static const double _gap = 3.5;
  static const double _step = _cell + _gap;
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController(initialScrollOffset: _startOffset());
  }

  /// Opens the current year near today, so the latest activity is visible
  /// without hunting for December at the far right edge.
  double _startOffset() {
    final now = DateTime.now();
    if (widget.year != now.year) return 0;
    final first = DateTime(widget.year, 1, 1);
    final start = DateTime(widget.year, 1, 1 - (first.weekday % 7));
    final end = DateTime(widget.year, 12, 31 + (6 - (DateTime(widget.year, 12, 31).weekday % 7)));
    final weeks = (end.difference(start).inDays + 1) ~/ 7;
    final week = now.difference(start).inDays ~/ 7;
    final wanted = week * _step - 170;
    final maxOffset = (weeks * _step - 300).clamp(0.0, double.infinity).toDouble();
    return wanted.clamp(0.0, maxOffset).toDouble();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final year = widget.year;
    final allDays = widget.allDays;
    final maxAbs = widget.maxAbs;
    final fmt = widget.fmt;
    final onTapDay = widget.onTapDay;
    final first = DateTime(year, 1, 1);
    final last = DateTime(year, 12, 31);
    final start = DateTime(year, 1, 1 - (first.weekday % 7));
    final end = DateTime(year, 12, 31 + (6 - (last.weekday % 7)));
    final totalDays = end.difference(start).inDays + 1;
    final weeks = totalDays ~/ 7;
    final today = dateKey(DateTime.now());
    const cell = _cell;
    const gap = _gap;
    const step = _step;

    int weekOf(DateTime date) => date.difference(start).inDays ~/ 7;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              // 18 px card offset + 16 px month-label row puts the first
              // weekday label on the same line as the first row of cells.
              padding: const EdgeInsets.only(top: 34),
              child: SizedBox(
                width: 22,
                child: Column(
                  children: [
                    for (var d = 0; d < 7; d++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: gap),
                        child: SizedBox(
                          height: cell,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              kWeekdaysSunFirst[d].substring(0, 2),
                              style: context.sans(size: 8.5, weight: FontWeight.w700, color: p.muted),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.hardEdge,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: weeks * step,
                      height: 16,
                      child: Stack(
                        children: [
                          for (var m = 1; m <= 12; m++)
                            Positioned(
                              left: mathMin(weekOf(DateTime(year, m, 1)) * step, weeks * step - 24),
                              top: 0,
                              child: Text(kMonthShort[m - 1], style: context.sans(size: 9, weight: FontWeight.w700, color: p.muted)),
                            ),
                        ],
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var w = 0; w < weeks; w++)
                          Padding(
                            padding: const EdgeInsets.only(right: gap),
                            child: Column(
                              children: [
                                for (var d = 0; d < 7; d++)
                                  Builder(builder: (context) {
                                    final date = DateTime(start.year, start.month, start.day + w * 7 + d);
                                    final key = dateKey(date);
                                    final inYear = date.year == year;
                                    final inFuture = key.compareTo(today) > 0;
                                    final stats = inYear && !inFuture ? allDays[key] : null;
                                    final color = !inYear || inFuture
                                        ? Colors.transparent
                                        : stats == null
                                            ? p.heat.empty.withValues(alpha: p.isDark ? 0.7 : 0.9)
                                            : stats.net.abs() <= 0.004
                                                ? p.heat.evenAt(0)
                                                : (stats.net > 0 ? p.heat.winAt(_level(stats.net.abs(), maxAbs)) : p.heat.lossAt(_level(stats.net.abs(), maxAbs)));
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: gap),
                                      child: Pressable(
                                        onTap: inYear && !inFuture ? () => onTapDay(key) : null,
                                        semanticLabel: '$key${stats == null ? ', no trades' : ', ${fmt.money(stats.net)}'}',
                                        excludeSemantics: true,
                                        pressedScale: 0.86,
                                        child: Container(
                                          width: cell,
                                          height: cell,
                                          decoration: BoxDecoration(
                                            color: color,
                                            borderRadius: BorderRadius.circular(3),
                                            border: key == today ? Border.all(color: p.accent, width: 1.2) : null,
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text('Week columns run Sunday to Saturday. The map opens near today; scroll sideways for the whole year.', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted)),
      ],
    );
  }
}

double mathMin(double a, double b) => a < b ? a : b;

int _level(double absNet, double maxAbs) {
  if (maxAbs <= 0) return 1;
  final ratio = absNet / maxAbs;
  if (ratio > 0.72) return 3;
  if (ratio > 0.42) return 2;
  if (ratio > 0.16) return 1;
  return 0;
}

class _MonthMap extends StatelessWidget {
  const _MonthMap({required this.month, required this.allDays, required this.maxAbs, required this.fmt, required this.onTapDay});
  final DateTime month;
  final Map<String, DayStats> allDays;
  final double maxAbs;
  final Fmt fmt;
  final ValueChanged<String> onTapDay;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final weeks = monthWeeks(month.year, month.month);
    final today = todayKey();
    return Column(
      children: [
        Row(
          children: [
            for (final label in kWeekdaysSunFirst)
              Expanded(child: Center(child: Text(label.substring(0, 3).toUpperCase(), style: context.eyebrow(size: 7.8, color: p.faint).copyWith(letterSpacing: 0.7)))),
          ],
        ),
        const SizedBox(height: 6),
        for (final week in weeks)
          Row(
            children: [
              for (final cell in week)
                Expanded(
                  child: Builder(builder: (context) {
                    final stats = cell.inMonth ? allDays[cell.key] : null;
                    final future = cell.key.compareTo(today) > 0;
                    Color? bg;
                    if (cell.inMonth && !future) {
                      if (stats == null) {
                        bg = p.heat.empty.withValues(alpha: p.isDark ? 0.65 : 0.8);
                      } else if (stats.net.abs() <= 0.004) {
                        bg = p.heat.evenAt(1);
                      } else {
                        bg = stats.net > 0 ? p.heat.winAt(_level(stats.net.abs(), maxAbs) + 1 > 3 ? 3 : _level(stats.net.abs(), maxAbs) + 1) : p.heat.lossAt(_level(stats.net.abs(), maxAbs) + 1 > 3 ? 3 : _level(stats.net.abs(), maxAbs) + 1);
                        bg = bg.withValues(alpha: p.isDark ? 0.78 : 0.82);
                      }
                    }
                    final fg = stats == null || stats.net.abs() <= 0.004
                        ? (cell.inMonth ? p.inkDim : p.faint)
                        : (stats.net > 0
                            ? (p.isDark ? p.ink : const Color(0xFF0E3D2D))
                            : (p.isDark ? p.ink : const Color(0xFF641D25)));
                    return Padding(
                      padding: const EdgeInsets.all(1.8),
                      child: Pressable(
                        onTap: cell.inMonth && !future ? () => onTapDay(cell.key) : null,
                        semanticLabel: '${dayTitle(cell.key)}${stats == null ? ', no trades' : ', ${fmt.money(stats.net)}'}',
                        excludeSemantics: true,
                        pressedScale: 0.95,
                        child: Container(
                          height: 54,
                          padding: const EdgeInsets.fromLTRB(5, 4, 5, 4),
                          decoration: BoxDecoration(
                            color: cell.inMonth ? bg : Colors.transparent,
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: cell.isToday ? p.accent : (cell.inMonth ? p.border : Colors.transparent),
                              width: cell.isToday ? 1.3 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${cell.date.day}', style: context.mono(size: 9.5, weight: FontWeight.w700, color: cell.inMonth ? fg.withValues(alpha: 0.85) : p.faint.withValues(alpha: 0.4))),
                              if (stats != null)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(fmt.compactMoney(stats.net), style: context.mono(size: 10, weight: FontWeight.w800, color: fg)),
                                )
                              else
                                const SizedBox(height: 12),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
            ],
          ),
        if (month.year == DateTime.now().year && month.month == DateTime.now().month) const SizedBox(height: 2),
      ],
    );
  }
}

class _HeatLegend extends StatelessWidget {
  const _HeatLegend({required this.maxAbs});
  final double maxAbs;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    Widget swatch(Color color) => Container(width: 13, height: 13, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)));
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            swatch(p.heat.empty),
            const SizedBox(width: 4),
            swatch(p.heat.winAt(1)),
            const SizedBox(width: 4),
            swatch(p.heat.winAt(3)),
            const SizedBox(width: 6),
            Text('Green day', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.muted)),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            swatch(p.heat.evenAt(1)),
            const SizedBox(width: 6),
            Text('Flat', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.muted)),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            swatch(p.heat.lossAt(1)),
            const SizedBox(width: 4),
            swatch(p.heat.lossAt(3)),
            const SizedBox(width: 6),
            Text('Red day', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.muted)),
          ],
        ),
      ],
    );
  }
}

class _DaySheet extends StatelessWidget {
  const _DaySheet({required this.controller, required this.date, required this.trades, required this.stats});
  final VaultController controller;
  final String date;
  final List<Trade> trades;
  final DayStats? stats;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final fmt = controller.fmt;
    final net = stats?.net ?? 0;
    return VaultSheet(
      title: shortDate(date),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(dayTitle(date).toUpperCase(), style: context.eyebrow(size: 9.5, color: p.accent)),
          const SizedBox(height: 6),
          Text(
            trades.isEmpty ? 'No trades' : fmt.money(net),
            style: context.display(size: 40, color: trades.isEmpty ? p.muted : pnlColor(context, net), height: 1),
          ),
          const SizedBox(height: 4),
          Text(
            trades.isEmpty ? 'Nothing was logged on this date.' : '${trades.length} trade${trades.length == 1 ? '' : 's'} · ${stats?.wins ?? 0}W ${stats?.losses ?? 0}L ${stats?.breakeven ?? 0}BE',
            style: context.sans(size: 12.5, weight: FontWeight.w600, color: p.muted),
          ),
          const SizedBox(height: 14),
          for (final t in trades) ...[
            VaultCard(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              radius: 12,
              shadow: false,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.symbol, style: context.mono(size: 14, weight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(
                          '${fmt.money(t.entryPrice, signed: false)} → ${fmt.money(t.exitPrice, signed: false)}${t.entryTime == null ? '' : ' · ${t.entryTime}'}',
                          style: context.mono(size: 10.5, weight: FontWeight.w600, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  Text(fmt.money(tradePnl(t)), style: context.mono(size: 14, weight: FontWeight.w800, color: pnlColor(context, tradePnl(t)))),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          VaultButton(
            label: 'Open in Journal',
            icon: Icons.receipt_long_rounded,
            variant: VaultButtonVariant.primary,
            expand: true,
            onTap: () {
              Navigator.of(context).pop();
              controller.jumpToDay(date);
            },
          ),
          if (trades.isNotEmpty) ...[
            const SizedBox(height: 8),
            VaultButton(
              label: 'Share day as PDF',
              icon: Icons.picture_as_pdf_outlined,
              variant: VaultButtonVariant.secondary,
              expand: true,
              onTap: controller.pdfBusy
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      controller.sharePeriodPdf(shortDate(date), List<Trade>.of(trades), dayKey: date);
                    },
            ),
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
