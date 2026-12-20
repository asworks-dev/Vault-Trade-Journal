// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/calendar.dart';
import '../logic/defaults.dart';
import '../logic/format.dart';
import '../logic/metrics.dart';
import '../theme/tokens.dart';
import '../widgets/ledger.dart';
import '../widgets/top_bar.dart';
import '../widgets/ui.dart';

const List<String> _weekdayRail = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
const List<String> _weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const double _yearCell = 13;
const double _yearGap = 3;
const double _yearStep = _yearCell + _yearGap;

String _toneOf(double net) => net > 0.004 ? 'win' : (net < -0.004 ? 'loss' : 'even');

int _levelOf(double net, double maxAbs) {
  if (maxAbs <= 0) return 1;
  final ratio = math.min(1.0, net.abs() / maxAbs);
  if (ratio > 0.72) return 4;
  if (ratio > 0.42) return 3;
  if (ratio > 0.16) return 2;
  return 1;
}

/// Builds Monday-first weeks covering [year] from Jan 1 to Dec 31.
List<List<DateTime>> _yearWeeks(int year) {
  final first = DateTime(year, 1, 1);
  final start = DateTime(year, 1, 1 - (first.weekday - DateTime.monday));
  final last = DateTime(year, 12, 31);
  final finish = DateTime(year, 12, 31 + (DateTime.sunday - last.weekday));
  final weeks = <List<DateTime>>[];
  for (var offset = 0;; offset += 7) {
    final weekStart = DateTime(start.year, start.month, start.day + offset);
    if (weekStart.isAfter(finish)) break;
    weeks.add([for (var i = 0; i < 7; i++) DateTime(weekStart.year, weekStart.month, weekStart.day + i)]);
  }
  return weeks;
}

/// One month day cell for the Monday-first Consistency month map.
class _MonthDay {
  const _MonthDay(this.date, this.key, this.inMonth);
  final DateTime date;
  final String key;
  final bool inMonth;
}

List<List<_MonthDay>> _monthWeeksMonday(int year, int month) {
  final first = DateTime(year, month, 1);
  final lead = first.weekday - DateTime.monday;
  final start = DateTime(year, month, 1 - lead);
  final total = lead + DateTime(year, month + 1, 0).day;
  final rows = (total / 7).ceil();
  return [
    for (var r = 0; r < rows; r++)
      [
        for (var c = 0; c < 7; c++)
          () {
            final d = DateTime(start.year, start.month, start.day + r * 7 + c);
            return _MonthDay(d, dateKey(d), d.month == month);
          }(),
      ],
  ];
}

/// Consistency (page 3): year and month P&L heat maps with a period stepper,
/// quiet summary strip, 4-step legend, 2×2 facts and jump-to-Journal taps.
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
  String? _selectedDay;
  final ScrollController _yearScroll = ScrollController();
  String? _scrolledFor;

  VaultController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = DateTime(now.year, now.month);
  }

  @override
  void dispose() {
    _yearScroll.dispose();
    super.dispose();
  }

  void _scrollYearToEdge() {
    final now = DateTime.now();
    final token = '$_view-$_year';
    if (_scrolledFor == token) return;
    _scrolledFor = token;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_yearScroll.hasClients) return;
      final target = _year == now.year ? _snapOffset() : 0.0;
      _yearScroll.jumpTo(target);
    });
  }

  /// Latest month-tick start that is fully inside the right edge window. Snapping
  /// there keeps the leading month label whole instead of clipping it.
  double _snapOffset() {
    final maxExtent = _yearScroll.position.maxScrollExtent;
    final weeks = _yearWeeks(_year);
    final totalWidth = weeks.length * _yearStep - _yearGap;
    var snapped = 0.0;
    for (final tick in _monthTicks(weeks, totalWidth)) {
      if (tick.left <= maxExtent + 0.5 && tick.left > snapped) snapped = tick.left;
    }
    return snapped.clamp(0.0, maxExtent);
  }

  List<({String label, double left})> _monthTicks(List<List<DateTime>> weeks, double totalWidth) {
    final ticks = <({String label, double left})>[];
    var lastMonth = -1;
    var lastLeft = -100.0;
    for (var w = 0; w < weeks.length; w++) {
      final firstInYear = weeks[w].where((d) => d.year == _year).firstOrNull;
      if (firstInYear == null) continue;
      final m = firstInYear.month;
      if (m == lastMonth) continue;
      lastMonth = m;
      final left = math.min(w * _yearStep + 2, math.max(0.0, totalWidth - 24));
      if (left - lastLeft >= 28 || w == 0) {
        ticks.add((label: kMonthShort[m - 1], left: left));
        lastLeft = left;
      }
    }
    return ticks;
  }

  void _shiftPeriod(int delta) {
    setState(() {
      if (_view == 'year') {
        _year += delta;
        _month = DateTime(_year, _month.month, 1);
      } else {
        _month = DateTime(_month.year, _month.month + delta, 1);
        _year = _month.year;
      }
      _selectedDay = null;
    });
  }

  void _jumpToToday() {
    final now = DateTime.now();
    setState(() {
      _year = now.year;
      _month = DateTime(now.year, now.month);
      _selectedDay = todayKey();
    });
  }

  void _openDay(String key, DayStats? stat) {
    if (stat != null) {
      controller.jumpToDay(key);
    } else {
      setState(() => _selectedDay = key);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final fmt = controller.fmt;
        final today = todayKey();
        final now = DateTime.now();
        final dayMap = byDay(controller.trades);
        final maxAbs = math.max(dayMap.values.fold<double>(0, (m, d) => math.max(m, d.net.abs())), 1.0);
        final prefix = _view == 'year' ? '$_year-' : '${_month.year}-${_month.month.toString().padLeft(2, '0')}-';

        final active = dayMap.values.where((d) => d.date.startsWith(prefix) && d.date.compareTo(today) <= 0).toList()..sort((a, b) => a.date.compareTo(b.date));
        var net = 0.0;
        var totalTrades = 0;
        var greenDays = 0;
        var redDays = 0;
        var flatDays = 0;
        var tradeWins = 0;
        var tradeLosses = 0;
        DayStats? best;
        DayStats? worst;
        var run = 0;
        var longestStreak = 0;
        for (final d in active) {
          net += d.net;
          totalTrades += d.count;
          tradeWins += d.wins;
          tradeLosses += d.losses;
          if (d.net > 0.004) {
            greenDays += 1;
            run += 1;
            if (run > longestStreak) longestStreak = run;
          } else if (d.net < -0.004) {
            redDays += 1;
            run = 0;
          } else {
            flatDays += 1;
            run = 0;
          }
          if (best == null || d.net > best.net) best = d;
          if (worst == null || d.net < worst.net) worst = d;
        }
        final tradeWr = tradeWins + tradeLosses == 0 ? 0.0 : tradeWins / (tradeWins + tradeLosses) * 100;
        final periodDays = _view == 'year' ? daysInYear(_year) : DateTime(_month.year, _month.month + 1, 0).day;
        final isCurrent = _view == 'year' ? _year == now.year : (_month.year == now.year && _month.month == now.month);
        final previewDay = _selectedDay ?? (active.isEmpty ? null : active.last.date);
        final previewStat = previewDay == null ? null : dayMap[previewDay];

        return Column(
          children: [
            PageTopBar(controller: controller, title: 'Consistency'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 12, bottom: 132),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SegmentedControl(
                          options: const [SegmentOption('Year', 'year'), SegmentOption('Month', 'month')],
                          value: _view,
                          height: 40,
                          semanticLabel: 'Heat map range',
                          onChanged: (value) => setState(() {
                            if (value == 'year') {
                              _year = _month.year;
                              _view = 'year';
                            } else {
                              _view = 'month';
                            }
                            _selectedDay = null;
                          }),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            IconBtn(
                              icon: Icons.chevron_left_rounded,
                              semanticLabel: _view == 'year' ? 'Previous year' : 'Previous month',
                              size: 34,
                              iconSize: 19,
                              tone: p.muted,
                              onTap: () => _shiftPeriod(-1),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _view == 'year' ? '$_year' : monthTitle(_month),
                              style: context.sans(size: 15.5, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1),
                            ),
                            const SizedBox(width: 4),
                            IconBtn(
                              icon: Icons.chevron_right_rounded,
                              semanticLabel: _view == 'year' ? 'Next year' : 'Next month',
                              size: 34,
                              iconSize: 19,
                              tone: p.muted,
                              onTap: () => _shiftPeriod(1),
                            ),
                            const Spacer(),
                            if (!isCurrent)
                              PillButton(
                                label: _view == 'year' ? 'This year' : 'This month',
                                height: 34,
                                fontSize: 12,
                                padding: 12,
                                onTap: _jumpToToday,
                              )
                            else
                              Container(
                                height: 30,
                                padding: const EdgeInsets.symmetric(horizontal: 11),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: p.border), color: p.surface),
                                child: Text('$periodDays days', style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            totalTrades > 0 ? fmt.money(net) : fmt.money(0, signed: false),
                            style: context.mono(size: 36, weight: FontWeight.w700, letterSpacing: -1.4, height: 1.05, color: totalTrades > 0 ? pnlColor(context, net) : p.muted),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$totalTrades trade${totalTrades == 1 ? '' : 's'} · ${active.length} trading day${active.length == 1 ? '' : 's'}',
                          style: context.sans(size: 13, weight: FontWeight.w500, color: p.muted),
                        ),
                        const SizedBox(height: 16),
                        StatStrip(
                          items: [
                            StatItem('Trading days', '${active.length}'),
                            StatItem('Green', '$greenDays', tone: greenDays > 0 ? p.green : null),
                            StatItem('Red', '$redDays', tone: redDays > 0 ? p.red : null),
                            StatItem('Breakeven', '$flatDays', tone: flatDays > 0 ? p.gold : null),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Heat map.
                  if (_view == 'year') _buildYearMap(context, p, dayMap, maxAbs, today) else _buildMonthMap(context, p, dayMap, maxAbs, today, previewDay),

                  // Legend + hint.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    child: Column(
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final legend = Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Less', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted)),
                                const SizedBox(width: 5),
                                _swatch(p.heat.empty, p, outline: true),
                                const SizedBox(width: 5),
                                _swatch(p.heat.evenAt(2), p),
                                const SizedBox(width: 5),
                                _swatch(p.heat.lossAt(2), p),
                                const SizedBox(width: 5),
                                _swatch(p.heat.winAt(2), p),
                                const SizedBox(width: 5),
                                Text('More', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted)),
                              ],
                            );
                            final hint = Text('Tap a day to open in Journal', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted));
                            if (constraints.maxWidth < 340) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Align(alignment: Alignment.centerLeft, child: legend),
                                  const SizedBox(height: 6),
                                  Align(alignment: Alignment.centerRight, child: hint),
                                ],
                              );
                            }
                            return Row(
                              children: [
                                legend,
                                const SizedBox(width: 8),
                                Expanded(child: Align(alignment: Alignment.centerRight, child: FittedBox(fit: BoxFit.scaleDown, child: hint))),
                              ],
                            );
                          },
                        ),
                        if (_view == 'year' && previewDay != null) ...[
                          const SizedBox(height: 14),
                          Semantics(
                            button: previewStat != null,
                            label: previewStat != null
                                ? '${shortDate(previewDay)}, ${previewStat.count} trades, ${fmt.money(previewStat.net)}. Open in Journal.'
                                : '${shortDate(previewDay)}, no trades',
                            onTap: previewStat != null ? () => _openDay(previewDay, previewStat) : null,
                            child: Pressable(
                              onTap: previewStat != null ? () => _openDay(previewDay, previewStat) : null,
                              excludeSemantics: true,
                              pressedScale: 0.985,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(13, 11, 11, 11),
                                decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(shortDate(previewDay), style: context.sans(size: 13, weight: FontWeight.w700, height: 1.15)),
                                          const SizedBox(height: 2),
                                          Text(
                                            previewStat != null ? '${previewStat.count} trade${previewStat.count == 1 ? '' : 's'} · Open in journal' : 'No trades',
                                            style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (previewStat != null) ...[
                                      Text(fmt.compactMoney(previewStat.net), style: context.mono(size: 13.5, weight: FontWeight.w700, color: pnlColor(context, previewStat.net))),
                                      const SizedBox(width: 5),
                                      Icon(Icons.chevron_right_rounded, size: 15, color: p.faint),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (active.isEmpty)
                    EmptyBlock(
                      icon: Icons.grid_view_rounded,
                      title: 'No trading days yet',
                      body: 'Log a trade in the Journal and your heat map fills in automatically.',
                      actions: [
                        PillButton(label: 'Open Journal', primary: true, height: 40, padding: 16, onTap: () => controller.setTab(0)),
                      ],
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: FactGrid(
                        items: [
                          FactItem('Win rate', tradeWins + tradeLosses == 0 ? '—' : percent(tradeWr, 0), sub: '$tradeWins W · $tradeLosses L'),
                          FactItem('Green streak', '$longestStreak day${longestStreak == 1 ? '' : 's'}', sub: 'Best consecutive run'),
                          FactItem('Best day', best == null ? '—' : fmt.compactMoney(best.net), sub: best == null ? 'No trades' : shortDate(best.date)),
                          FactItem('Worst day', worst == null ? '—' : fmt.compactMoney(worst.net), sub: worst == null ? 'No trades' : shortDate(worst.date)),
                        ],
                      ),
                    ),
                  const AppSignature(padding: EdgeInsets.fromLTRB(20, 20, 20, 4)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _swatch(Color color, VaultPalette p, {bool outline = false}) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2.5), border: outline ? Border.all(color: p.border) : null),
      );

  Widget _buildYearMap(BuildContext context, VaultPalette p, Map<String, DayStats> dayMap, double maxAbs, String today) {
    _scrollYearToEdge();
    final weeks = _yearWeeks(_year);
    final totalWidth = weeks.length * _yearStep - _yearGap;
    final ticks = _monthTicks(weeks, totalWidth);
    return SizedBox(
      height: 126,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(width: 14),
          SizedBox(
            width: 22,
            child: Column(
              children: [
                const SizedBox(height: 14),
                for (var i = 0; i < 7; i++)
                  SizedBox(
                    height: _yearStep,
                    child: Center(
                      child: Text(
                        _weekdayRail[i],
                        style: context.sans(size: 8.5, weight: FontWeight.w700, color: p.muted, height: 1),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: SingleChildScrollView(
              controller: _yearScroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 14),
              child: SizedBox(
                width: totalWidth,
                height: 123,
                child: Stack(
                  children: [
                    for (final tick in ticks) Positioned(left: tick.left, top: 0, child: Text(tick.label, style: context.sans(size: 9, weight: FontWeight.w700, color: p.muted, height: 1))),
                    Positioned(
                      left: 0,
                      top: 14,
                      child: Row(
                        children: [
                          for (final week in weeks)
                            Padding(
                              padding: const EdgeInsets.only(right: _yearGap),
                              child: Column(
                                children: [
                                  for (final date in week)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: _yearGap),
                                      child: _yearCellWidget(context, p, date, dayMap, maxAbs, today),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _yearCellWidget(BuildContext context, VaultPalette p, DateTime date, Map<String, DayStats> dayMap, double maxAbs, String today) {
    final key = dateKey(date);
    final inView = date.year == _year;
    final inFuture = key.compareTo(today) > 0;
    if (!inView || inFuture) return const SizedBox(width: _yearCell, height: _yearCell);
    final stat = dayMap[key];
    final selected = _selectedDay == key;
    final isToday = key == today;
    Color color = p.heat.empty;
    if (stat != null) {
      final level = _levelOf(stat.net, maxAbs);
      final tone = _toneOf(stat.net);
      color = tone == 'win' ? p.heat.winAt(level - 1) : (tone == 'loss' ? p.heat.lossAt(level - 1) : p.heat.evenAt(level - 1));
    }
    final label = stat != null ? '${shortDate(key)}, ${fmtMoney(stat.net)}, ${stat.count} trades' : '${shortDate(key)}, no trades';
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: () => _openDay(key, stat),
      child: ExcludeSemantics(
        child: Pressable(
          onTap: () => _openDay(key, stat),
          button: false,
          pressedScale: 0.88,
          child: Container(
            width: _yearCell,
            height: _yearCell,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
              border: selected
                  ? Border.all(color: p.accent, width: 1.5)
                  : Border.all(color: isToday ? p.borderStrong : p.border, width: 1),
            ),
          ),
        ),
      ),
    );
  }

  String fmtMoney(double value) => widget.controller.fmt.money(value);

  Widget _buildMonthMap(BuildContext context, VaultPalette p, Map<String, DayStats> dayMap, double maxAbs, String today, String? previewDay) {
    final weeks = _monthWeeksMonday(_month.year, _month.month);
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(child: Center(child: Text(_weekdayShort[i], style: context.sans(size: 10, weight: FontWeight.w600, color: p.faint)))),
            ],
          ),
          const SizedBox(height: 7),
          for (final row in weeks)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(child: _monthCell(context, p, row[i], dayMap, maxAbs, today, todayDate, previewDay)),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _monthCell(
    BuildContext context,
    VaultPalette p,
    _MonthDay cell,
    Map<String, DayStats> dayMap,
    double maxAbs,
    String today,
    DateTime todayDate,
    String? previewDay,
  ) {
    final key = cell.key;
    if (!cell.inMonth) return const SizedBox(height: 42);
    final inFuture = cell.date.isAfter(todayDate);
    final stat = inFuture ? null : dayMap[key];
    final selected = previewDay == key;
    if (inFuture) {
      return DashedBox(
        radius: 8,
        color: p.border,
        strokeWidth: 1,
        child: const SizedBox(height: 42),
      );
    }
    Color color = p.heat.empty;
    if (stat != null) {
      final level = _levelOf(stat.net, maxAbs);
      final tone = _toneOf(stat.net);
      color = tone == 'win' ? p.heat.winAt(level - 1) : (tone == 'loss' ? p.heat.lossAt(level - 1) : p.heat.evenAt(level - 1));
    }
    final label = stat != null ? '${shortDate(key)}, ${stat.count} trade${stat.count == 1 ? '' : 's'}, ${fmtMoney(stat.net)}. Open in journal.' : '${shortDate(key)}, no trades';
    return Semantics(
      button: stat != null,
      selected: selected,
      label: label,
      onTap: stat != null ? () => _openDay(key, stat) : null,
      child: ExcludeSemantics(
        child: Pressable(
          onTap: stat != null ? () => _openDay(key, stat) : null,
          button: false,
          pressedScale: 0.94,
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
              border: selected
                  ? Border.all(color: p.accent, width: 1.5)
                  : Border.all(color: stat == null ? p.borderStrong.withValues(alpha: p.isDark ? 0.55 : 0.85) : p.border, width: 1),
            ),
          ),
        ),
      ),
    );
  }
}
