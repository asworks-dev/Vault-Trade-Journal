// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../data/vault_controller.dart';
import '../logic/calendar.dart';
import '../logic/defaults.dart';
import '../logic/format.dart';
import '../logic/metrics.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/ledger.dart';
import '../widgets/top_bar.dart';
import '../widgets/ui.dart';
import 'period_analysis_screen.dart';
import 'trade_detail_screen.dart';
import 'trade_form_screen.dart';

const List<String> _weekdayLetters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
const List<String> _weekdayShort = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

/// Trading Journal (page 1): period hero with report button and full-bleed
/// sparkline, quiet stat strip, month/week calendar with W/L tallies, pinned
/// month + weekly report rollups, day-only hairline trade rows and a quick-log
/// FAB.
class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key, required this.controller});
  final VaultController controller;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  final ScrollController _scroll = ScrollController();
  late int _seenJump;
  String _calMode = 'month';
  String? _selectedDay;
  late DateTime _weekStart;

  VaultController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _seenJump = controller.jumpNonce;
    _selectedDay = controller.selectedDayKey;
    _weekStart = weekStartOf(dateFromKey(_weekAnchor(controller.cursorMonth)));
    controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    controller.removeListener(_onChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (controller.jumpNonce == _seenJump) return;
    _seenJump = controller.jumpNonce;
    if (!mounted) return;
    final day = controller.selectedDayKey;
    setState(() {
      _selectedDay = day;
      _calMode = 'month';
      if (day != null) _weekStart = weekStartOf(dateFromKey(day));
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  /// Latest trade day inside [month], today when in that month, else day 1.
  String _weekAnchor(DateTime month) {
    final now = DateTime.now();
    final keys = tradesForMonth(controller.trades, month.year, month.month).map((t) => t.date).toList()..sort();
    if (keys.isNotEmpty) return keys.last;
    if (now.year == month.year && now.month == month.month) return dateKey(now);
    return '${month.year}-${month.month.toString().padLeft(2, '0')}-01';
  }

  Future<void> _addTradeOn(String date) async {
    final offset = dateFromKey(date).difference(dateFromKey(todayKey())).inDays;
    if (offset > 0 || offset < -1) {
      final future = offset > 0;
      final ok = await showConfirmDialog(
        context: context,
        title: future ? 'Add a trade for a future day?' : 'Add a trade for a past day?',
        message: future
            ? "This day hasn't happened yet. Add this trade anyway? It will be filed on this future date."
            : 'This day has already passed. Add this trade for the record anyway? It will be filed on this past date.',
        confirmLabel: 'Add trade',
        cancelLabel: 'Cancel',
      );
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TradeFormScreen(controller: controller, initialDate: date)));
  }

  void _openTrade(Trade trade) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TradeDetailScreen(controller: controller, trade: trade)));
  }

  String _tally(List<Trade> trades) {
    final agg = aggregate(trades);
    return '${trades.length} trade${trades.length == 1 ? '' : 's'} · ${agg.wins}W / ${agg.losses}L';
  }

  PeriodAnalysisTarget _monthTarget(DateTime month) {
    final trades = tradesForMonth(controller.trades, month.year, month.month);
    return PeriodAnalysisTarget(title: monthTitle(month), kind: PeriodAnalysisKind.month, subtitle: _tally(trades), trades: trades);
  }

  PeriodAnalysisTarget _weekTarget(DateTime month, MonthWeek week) {
    final trades = controller.tradesForWeekInMonth(month, week.startKey);
    return PeriodAnalysisTarget(
      title: 'Week ${week.index}',
      kind: PeriodAnalysisKind.week,
      subtitle: '${week.range} · ${monthTitle(month)} · ${_tally(trades)}',
      trades: trades,
    );
  }

  PeriodAnalysisTarget _scopeTarget() {
    final trades = controller.scopedTrades;
    final option = controller.scopeOption;
    if (option == 'month') return _monthTarget(controller.cursorMonth);
    if (option == 'week') {
      final key = controller.weekFocusKey;
      final week = monthWeekRollups(controller.cursorMonth.year, controller.cursorMonth.month)
          .where((w) => key.compareTo(w.startKey) >= 0 && key.compareTo(w.endKey) <= 0)
          .firstOrNull;
      return PeriodAnalysisTarget(
        title: controller.scopePeriodLabel.split(' · ').first,
        kind: PeriodAnalysisKind.week,
        subtitle: '${week?.range ?? weekRangeLabel(dateFromKey(key))} · ${monthTitle(controller.cursorMonth)} · ${_tally(trades)}',
        trades: trades,
      );
    }
    if (option == 'day') {
      final day = controller.selectedDayKey ?? _selectedDay ?? todayKey();
      return PeriodAnalysisTarget(
        title: shortDate(day),
        kind: PeriodAnalysisKind.day,
        subtitle: '${dayTitle(day)} · ${_tally(trades)}',
        trades: trades,
        dayKey: day,
      );
    }
    return PeriodAnalysisTarget(
      title: 'All time',
      kind: PeriodAnalysisKind.period,
      subtitle: '${controller.scopePeriodLabel} · ${_tally(trades)}',
      trades: trades,
    );
  }

  void _openAnalysis(PeriodAnalysisTarget target) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PeriodAnalysisScreen(controller: controller, target: target)));
  }

  void _onRange(String value) {
    if (value == 'day') {
      final day = _selectedDay ?? todayKey();
      setState(() {
        _selectedDay = day;
        _weekStart = weekStartOf(dateFromKey(day));
      });
      controller.focusDay(day);
      return;
    }
    setState(() => _selectedDay = null);
    controller.setScopeOption(value);
    if (value == 'week') _weekStart = weekStartOf(dateFromKey(_weekAnchor(controller.cursorMonth)));
  }

  void _onSelectDay(String key) {
    if (_selectedDay == key) {
      _clearDay();
      return;
    }
    setState(() {
      _selectedDay = key;
      _weekStart = weekStartOf(dateFromKey(key));
    });
    if (controller.scopeOption == 'day') controller.focusDay(key);
  }

  void _clearDay() {
    setState(() => _selectedDay = null);
    if (controller.scopeOption == 'day') controller.setScopeOption('month');
  }

  void _shiftMonth(int delta) {
    controller.shiftMonth(delta);
    setState(() {
      _selectedDay = null;
      _weekStart = weekStartOf(dateFromKey(_weekAnchor(controller.cursorMonth)));
    });
  }

  void _today() {
    final now = DateTime.now();
    controller.goToToday();
    controller.focusDay(todayKey());
    setState(() {
      _selectedDay = todayKey();
      _calMode = 'month';
      _weekStart = weekStartOf(now);
    });
  }

  void _toggleCalMode() {
    setState(() {
      if (_calMode == 'month') {
        final anchor = _selectedDay ?? _weekAnchor(controller.cursorMonth);
        _weekStart = weekStartOf(dateFromKey(anchor));
        _calMode = 'week';
      } else {
        _calMode = 'month';
      }
    });
  }

  void _shiftWeek(int days) {
    final next = _weekStart.add(Duration(days: days));
    setState(() {
      _weekStart = next;
      _calMode = 'week';
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final fmt = controller.fmt;
        final option = controller.scopeOption;
        final trades = controller.scopedTrades;
        final stats = aggregate(trades);
        final month = controller.cursorMonth;
        final monthTrades = tradesForMonth(controller.trades, month.year, month.month);
        final monthStats = aggregate(monthTrades);
        final weekRollups = [
          for (final w in monthWeekRollups(month.year, month.month))
            (week: w, trades: controller.tradesForWeekInMonth(month, w.startKey)),
        ];
        final monthKeys = monthTrades.map((t) => t.date).toList()..sort();
        final latestMonthDay = monthKeys.isEmpty ? null : monthKeys.last;
        final selectedDay = _selectedDay;
        final dayTrades = selectedDay == null ? const <Trade>[] : (controller.tradesForDay(selectedDay)..sort((a, b) => (a.entryTime ?? '').compareTo(b.entryTime ?? '')));
        final dayStats = selectedDay == null ? null : byDay(dayTrades)[selectedDay];
        final dayById = byDay(controller.trades);

        final ordered = [...trades]..sort((a, b) => '${a.date} ${a.entryTime ?? ''}'.compareTo('${b.date} ${b.entryTime ?? ''}'));
        final cum = <double>[0];
        for (final t in ordered) {
          cum.add(cum.last + tradePnl(t));
        }
        final sparkColor = stats.count == 0 ? p.muted : pnlColor(context, stats.net);
        final pf = stats.profitFactor;
        final pfLabel = stats.count == 0 ? '—' : (pf == null ? (stats.grossWin > 0 ? '∞' : '—') : pf.toStringAsFixed(2));

        String scopeLabel() {
          if (option == 'day') return dayTitle(selectedDay ?? todayKey());
          if (option == 'week') return weekRangeLabel(dateFromKey(controller.weekFocusKey));
          if (option == 'all') return 'All time';
          return monthTitle(month);
        }

        final subtitle = '${scopeLabel()} · ${trades.length} tr${trades.isEmpty ? '' : ' · ${stats.wins}W/${stats.losses}L'}';

        return Column(
          children: [
            PageTopBar(controller: controller, title: 'Journal', eyebrow: kAppName),
            Expanded(
              child: Stack(
                children: [
                  ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.only(top: 12, bottom: 132),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: SegmentedControl(
                          options: const [
                            SegmentOption('Day', 'day'),
                            SegmentOption('Week', 'week'),
                            SegmentOption('Month', 'month'),
                            SegmentOption('All', 'all'),
                          ],
                          value: option,
                          height: 40,
                          semanticLabel: 'Period scope',
                          onChanged: _onRange,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      stats.count == 0 ? fmt.money(0, signed: false) : fmt.money(stats.net),
                                      style: context.mono(
                                        size: 36,
                                        weight: FontWeight.w700,
                                        letterSpacing: -1.4,
                                        height: 1.05,
                                        color: stats.count == 0 ? p.muted : pnlColor(context, stats.net),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 13, weight: FontWeight.w500, color: p.muted)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: PillButton(
                                label: 'Report',
                                icon: Icons.arrow_outward_rounded,
                                soft: true,
                                height: 36,
                                fontSize: 12,
                                padding: 12,
                                onTap: () => _openAnalysis(_scopeTarget()),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 64,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Sparkline(values: cum, color: sparkColor, height: 64, strokeWidth: 2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: StatStrip(
                          dividerTop: stats.count > 0,
                          items: [
                            StatItem('Win rate', stats.count == 0 ? '—' : percent(stats.winRate, 0)),
                            StatItem('Factor', pfLabel),
                            StatItem('Avg win', stats.wins == 0 ? '—' : fmt.money(stats.avgWin, signed: false, decimals: 0)),
                            StatItem('Avg loss', stats.losses == 0 ? '—' : fmt.money(stats.avgLoss, signed: false, decimals: 0)),
                          ],
                        ),
                      ),

                      // Calendar + rollups.
                      Container(
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                        margin: const EdgeInsets.only(top: 2),
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 0, 4, 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Pressable(
                                        onTap: _toggleCalMode,
                                        semanticLabel: 'Toggle month and week calendar view',
                                        excludeSemantics: true,
                                        pressedScale: 0.97,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(child: Text(monthTitle(month), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 15.5, weight: FontWeight.w700, letterSpacing: -0.2, height: 1.1))),
                                            const SizedBox(width: 4),
                                            Icon(_calMode == 'month' ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 17, color: p.muted),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Pressable(
                                    onTap: _today,
                                    semanticLabel: 'Go to today',
                                    excludeSemantics: true,
                                    pressedScale: 0.95,
                                    child: Container(
                                      height: 32,
                                      padding: const EdgeInsets.symmetric(horizontal: 9),
                                      alignment: Alignment.center,
                                      child: Text('Today', style: context.sans(size: 12.5, weight: FontWeight.w700, color: p.accent)),
                                    ),
                                  ),
                                  IconBtn(
                                    icon: Icons.chevron_left_rounded,
                                    semanticLabel: _calMode == 'month' ? 'Previous month' : 'Previous week',
                                    size: 34,
                                    iconSize: 20,
                                    tone: p.muted,
                                    onTap: () => _calMode == 'month' ? _shiftMonth(-1) : _shiftWeek(-7),
                                  ),
                                  IconBtn(
                                    icon: Icons.chevron_right_rounded,
                                    semanticLabel: _calMode == 'month' ? 'Next month' : 'Next week',
                                    size: 34,
                                    iconSize: 20,
                                    tone: p.muted,
                                    onTap: () => _calMode == 'month' ? _shiftMonth(1) : _shiftWeek(7),
                                  ),
                                ],
                              ),
                            ),
                            if (_calMode == 'month') ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 2),
                                child: Row(
                                  children: [
                                    for (final d in _weekdayShort)
                                      Expanded(child: Center(child: Text(d, style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.faint)))),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              for (final row in monthWeeks(month.year, month.month))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    children: [
                                      for (var i = 0; i < row.length; i++) ...[
                                        if (i > 0) const SizedBox(width: 4),
                                        Expanded(
                                          child: _DayCell(
                                            cell: row[i],
                                            stats: dayById[row[i].key],
                                            selected: selectedDay == row[i].key,
                                            fmt: fmt,
                                            onTap: row[i].inMonth ? () => _onSelectDay(row[i].key) : null,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                            ] else
                              Row(
                                children: [
                                  for (var i = 0; i < 7; i++) ...[
                                    if (i > 0) const SizedBox(width: 4),
                                    Expanded(
                                      child: _WeekDayCell(
                                        date: _weekStart.add(Duration(days: i)),
                                        stats: dayById[dateKey(_weekStart.add(Duration(days: i)))],
                                        selected: selectedDay == dateKey(_weekStart.add(Duration(days: i))),
                                        fmt: fmt,
                                        onTap: () => _onSelectDay(dateKey(_weekStart.add(Duration(days: i)))),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            const SizedBox(height: 6),
                            Container(
                              margin: const EdgeInsets.only(top: 12),
                              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                              child: SizedBox(
                                height: 72,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _RollupCard(
                                      width: 108,
                                      topLabel: kMonthShort[month.month - 1].toUpperCase(),
                                      value: monthStats.count == 0 ? '—' : fmt.compactMoney(monthStats.net),
                                      valueTone: monthStats.count == 0 ? p.muted : pnlColor(context, monthStats.net),
                                      sub: monthStats.count == 0 ? 'Month' : '${monthStats.count} tr · ${percent(monthStats.winRate, 0)}',
                                      focused: option == 'month',
                                      strong: true,
                                      onTap: () => _openAnalysis(_monthTarget(month)),
                                    ),
                                    Container(width: 1, margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 2), color: p.border),
                                    Expanded(
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        padding: const EdgeInsets.only(right: 4, bottom: 2),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            for (var i = 0; i < weekRollups.length; i++) ...[
                                              if (i > 0) const SizedBox(width: 8),
                                              Builder(builder: (context) {
                                                final w = weekRollups[i];
                                                final s = aggregate(w.trades);
                                                final active = option == 'week' && controller.weekFocusKey.compareTo(w.week.startKey) >= 0 && controller.weekFocusKey.compareTo(w.week.endKey) <= 0;
                                                return _RollupCard(
                                                  width: 102,
                                                  topLabel: 'W${w.week.index}',
                                                  value: s.count == 0 ? '—' : fmt.compactMoney(s.net),
                                                  valueTone: s.count == 0 ? p.muted : pnlColor(context, s.net),
                                                  sub: s.count == 0 ? 'No trades' : '${s.count} tr · ${percent(s.winRate, 0)}',
                                                  focused: active,
                                                  onTap: () => _openAnalysis(_weekTarget(month, w.week)),
                                                );
                                              }),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Day prompt or selected day trades.
                      Container(
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                        padding: const EdgeInsets.only(top: 14),
                        child: selectedDay == null
                            ? Padding(
                                padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(13), border: Border.all(color: p.border)),
                                      alignment: Alignment.center,
                                      child: Icon(Icons.calendar_today_rounded, size: 19, color: p.accent),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(trades.isEmpty && controller.trades.isEmpty ? 'Your first trade starts here' : 'Select a day', style: context.sans(size: 14.5, weight: FontWeight.w700)),
                                    const SizedBox(height: 6),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 250),
                                      child: Text(
                                        trades.isEmpty && controller.trades.isEmpty
                                            ? 'Tap + to log your first entry. Metrics, the calendar, and reports update automatically.'
                                            : 'Tap any date on the calendar above to view its trades, add a session, or edit details.',
                                        textAlign: TextAlign.center,
                                        style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.5),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (controller.trades.isEmpty) ...[
                                      PillButton(
                                        label: 'Log trade',
                                        icon: Icons.add_rounded,
                                        primary: true,
                                        height: 40,
                                        padding: 16,
                                        onTap: () => _addTradeOn(todayKey()),
                                      ),
                                      const SizedBox(height: 8),
                                      PillButton(
                                        label: controller.importing ? 'Loading sample…' : 'Load sample vault',
                                        icon: Icons.auto_awesome_outlined,
                                        height: 38,
                                        onTap: controller.importing ? null : controller.loadDemoData,
                                      ),
                                    ] else if (latestMonthDay != null)
                                      PillButton(
                                        label: 'Open latest session · ${shortDate(latestMonthDay)}',
                                        icon: Icons.chevron_right_rounded,
                                        height: 38,
                                        onTap: () {
                                          setState(() {
                                            _selectedDay = latestMonthDay;
                                            _weekStart = weekStartOf(dateFromKey(latestMonthDay));
                                          });
                                          controller.focusDay(latestMonthDay);
                                        },
                                      ),
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                                      decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.accent.withValues(alpha: 0.22))),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(dayTitle(selectedDay), style: context.sans(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.1)),
                                                const SizedBox(height: 2),
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        dayStats == null || dayStats.count == 0 ? 'No trades logged' : '${dayStats.count} tr · ${dayStats.wins}W / ${dayStats.losses}L · ',
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted),
                                                      ),
                                                    ),
                                                    if (dayStats != null && dayStats.count > 0)
                                                      Text(fmt.compactMoney(dayStats.net), style: context.mono(size: 11.5, weight: FontWeight.w700, color: pnlColor(context, dayStats.net))),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          PillButton(label: '+ Log', primary: true, height: 30, fontSize: 11.5, padding: 10, onTap: () => _addTradeOn(selectedDay)),
                                          const SizedBox(width: 2),
                                          IconBtn(icon: Icons.close_rounded, semanticLabel: 'Clear selected day', size: 32, iconSize: 16, onTap: _clearDay),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (dayTrades.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                                      child: Column(
                                        children: [
                                          Text('No trades logged on ${shortDate(selectedDay)}.', style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted)),
                                          const SizedBox(height: 10),
                                          PillButton(label: 'Add trade on ${shortDate(selectedDay)}', icon: Icons.add_rounded, height: 36, onTap: () => _addTradeOn(selectedDay)),
                                        ],
                                      ),
                                    )
                                  else
                                    for (var i = 0; i < dayTrades.length; i++)
                                      _TradeRow(trade: dayTrades[i], fmt: fmt, last: i == dayTrades.length - 1, onTap: () => _openTrade(dayTrades[i])),
                                ],
                              ),
                      ),
                      const AppSignature(padding: EdgeInsets.fromLTRB(20, 16, 20, 4)),
                    ],
                  ),
                  Positioned(
                    right: 16,
                    // The floating nav capsule is max(10, inset) + 56 tall; keep
                    // the quick-log button 8px above its top edge on every phone.
                    bottom: (MediaQuery.paddingOf(context).bottom < 10 ? 10.0 : MediaQuery.paddingOf(context).bottom) + 64,
                    child: Pressable(
                      onTap: () => _addTradeOn(selectedDay ?? todayKey()),
                      semanticLabel: 'Log new trade',
                      excludeSemantics: true,
                      pressedScale: 0.94,
                      haptic: true,
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: p.isDark ? const Color(0x4700F0FF) : const Color(0x331D4ED8),
                                blurRadius: p.isDark ? 26 : 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Icon(Icons.add_rounded, size: 26, color: p.onAccent),
                        ),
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
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.cell, required this.stats, required this.selected, required this.fmt, this.onTap});
  final CalendarCell cell;
  final DayStats? stats;
  final bool selected;
  final Fmt fmt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final day = stats;
    final has = day != null && cell.inMonth && day.count > 0;
    final net = day?.net ?? 0.0;
    final tone = has ? (net > 0.004 ? p.green : (net < -0.004 ? p.red : p.gold)) : null;
    final soft = has ? (net > 0.004 ? p.greenSoft : (net < -0.004 ? p.redSoft : p.goldSoft)) : null;

    Widget number() => Text(
          '${cell.date.day}',
          style: context.sans(
            size: 11.5,
            weight: cell.isToday ? FontWeight.w800 : FontWeight.w600,
            color: cell.isToday ? p.accent : p.inkDim,
            height: 1,
          ),
        );

    // Every day of the month is a visible block, so the grid reads even on
    // days without trades. Today gets the accent tint; traded days keep their
    // win/loss shade.
    final isToday = cell.isToday;
    final fill = !cell.inMonth ? null : (soft ?? (isToday ? p.accentSoft : p.surface));
    final line = selected
        ? p.accent
        : (!cell.inMonth ? Colors.transparent : (isToday ? p.accent.withValues(alpha: 0.5) : p.border));

    final content = has
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  number(),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _WlTally(wins: stats!.wins, losses: stats!.losses, breakeven: stats!.breakeven, size: 8.5),
                      ),
                    ),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(fmt.compactMoney(net), maxLines: 1, style: context.mono(size: 10.5, weight: FontWeight.w700, color: tone, letterSpacing: -0.3, height: 1)),
              ),
              Text('${stats!.count} tr', textAlign: TextAlign.center, style: context.sans(size: 8, weight: FontWeight.w600, color: p.muted, height: 1)),
            ],
          )
        : Center(child: number());

    return Semantics(
      button: onTap != null,
      selected: selected,
      label: cell.inMonth
          ? '${shortDate(cell.key)}${has ? ', ${fmt.money(net)}, ${stats!.wins} wins ${stats!.losses} losses' : ', no trades'}'
          : null,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Opacity(
          opacity: cell.inMonth ? 1 : 0.22,
          child: Pressable(
            onTap: onTap,
            button: false,
            pressedScale: 0.94,
            child: Container(
              height: 60,
              padding: const EdgeInsets.fromLTRB(5, 6, 5, 7),
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: line, width: selected ? 1.8 : 1),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekDayCell extends StatelessWidget {
  const _WeekDayCell({required this.date, required this.stats, required this.selected, required this.fmt, required this.onTap});
  final DateTime date;
  final DayStats? stats;
  final bool selected;
  final Fmt fmt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final day = stats;
    final has = day != null && day.count > 0;
    final net = day?.net ?? 0.0;
    final key = dateKey(date);
    final tone = has ? (net > 0.004 ? p.green : (net < -0.004 ? p.red : p.gold)) : p.muted;
    final soft = has ? (net > 0.004 ? p.greenSoft : (net < -0.004 ? p.redSoft : p.goldSoft)) : null;
    final isToday = key == todayKey();
    return Semantics(
      button: true,
      selected: selected,
      label: '${shortDate(key)}${has ? ', ${fmt.money(net)}, ${stats!.wins} wins ${stats!.losses} losses' : ', no trades'}',
      onTap: onTap,
      child: ExcludeSemantics(
        child: Pressable(
          onTap: onTap,
          button: false,
          pressedScale: 0.94,
          child: Container(
            height: 74,
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
            decoration: BoxDecoration(
              color: soft ?? (isToday ? p.accentSoft : p.surface),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected ? p.accent : (isToday ? p.accent.withValues(alpha: 0.5) : p.border),
                width: selected ? 1.8 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(_weekdayLetters[date.weekday % 7], style: context.sans(size: 10, weight: FontWeight.w600, color: p.faint, height: 1)),
                const SizedBox(height: 3),
                Text('${date.day}', style: context.sans(size: 14, weight: FontWeight.w700, color: isToday ? p.accent : (has ? p.ink : p.inkDim), height: 1)),
                const SizedBox(height: 4),
                if (has) ...[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(fmt.compactMoney(net), style: context.mono(size: 8.8, weight: FontWeight.w700, color: tone, height: 1)),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _WlTally(wins: stats!.wins, losses: stats!.losses, breakeven: stats!.breakeven, size: 8.5),
                  ),
                ] else
                  const SizedBox(height: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WlTally extends StatelessWidget {
  const _WlTally({required this.wins, required this.losses, required this.breakeven, this.size = 8.5});
  final int wins, losses, breakeven;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final style = context.mono(size: size, weight: FontWeight.w800, height: 1, letterSpacing: -0.2);
    final spans = <InlineSpan>[];
    void add(String text, Color color) {
      if (spans.isNotEmpty) spans.add(TextSpan(text: '/', style: style.copyWith(color: p.faint)));
      spans.add(TextSpan(text: text, style: style.copyWith(color: color)));
    }

    if (wins > 0) add('${wins}W', p.green);
    if (losses > 0) add('${losses}L', p.red);
    if (breakeven > 0) add('${breakeven}BE', p.gold);
    return Text.rich(TextSpan(children: spans));
  }
}

class _RollupCard extends StatelessWidget {
  const _RollupCard({
    required this.width,
    required this.topLabel,
    required this.value,
    required this.valueTone,
    required this.sub,
    required this.focused,
    required this.onTap,
    this.strong = false,
  });
  final double width;
  final String topLabel, value, sub;
  final Color valueTone;
  final bool focused;
  final bool strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Semantics(
      button: true,
      label: '$topLabel report, $value, $sub',
      onTap: onTap,
      child: ExcludeSemantics(
        child: Pressable(
          onTap: onTap,
          button: false,
          pressedScale: 0.97,
          child: Container(
            width: width,
            padding: const EdgeInsets.fromLTRB(11, 10, 10, 10),
            decoration: BoxDecoration(
              color: focused ? p.accentSoft : p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: focused ? p.accent : (strong ? p.borderStrong : p.border), width: strong || focused ? 1.4 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(topLabel, style: context.sans(size: 11, weight: FontWeight.w700, color: p.muted, height: 1)),
                    const Spacer(),
                    Icon(Icons.chevron_right_rounded, size: 13, color: p.faint),
                  ],
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: context.mono(size: 13.5, weight: FontWeight.w700, color: valueTone, letterSpacing: -0.3, height: 1.1)),
                ),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10, weight: FontWeight.w500, color: p.faint, height: 1)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TradeRow extends StatelessWidget {
  const _TradeRow({required this.trade, required this.fmt, required this.last, required this.onTap});
  final Trade trade;
  final Fmt fmt;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final pnl = tradePnl(trade);
    final outcome = tradeOutcome(trade);
    final move = tradeMovePct(trade);
    final tone = outcome == TradeOutcome.win ? p.green : (outcome == TradeOutcome.loss ? p.red : p.gold);
    final soft = outcome == TradeOutcome.win ? p.greenSoft : (outcome == TradeOutcome.loss ? p.redSoft : p.goldSoft);
    final sub = [
      'Long',
      if (trade.shares != null) '${trade.shares} sh',
      if ((trade.entryTime ?? '').isNotEmpty) trade.entryTime!,
      if ((trade.rr ?? '').isNotEmpty) 'R:R ${trade.rr}',
    ].join(' · ');
    final shots = trade.screenshots?.length ?? 0;
    return Pressable(
      onTap: onTap,
      semanticLabel: '${trade.symbol} trade, ${fmt.money(pnl)}, $sub',
      excludeSemantics: true,
      pressedScale: 0.99,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: p.border)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
              alignment: Alignment.center,
              child: Text(trade.symbol.isEmpty ? '—' : trade.symbol.substring(0, trade.symbol.length >= 2 ? 2 : trade.symbol.length), style: context.mono(size: 12, weight: FontWeight.w800, color: tone)),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(trade.symbol, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono(size: 14, weight: FontWeight.w700, color: p.ink, letterSpacing: -0.2))),
                      if (shots > 0) ...[const SizedBox(width: 6), Icon(Icons.image_outlined, size: 12, color: p.faint)],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(fmt.money(pnl), style: context.mono(size: 14, weight: FontWeight.w800, color: tone, letterSpacing: -0.3)),
                const SizedBox(height: 3),
                Text('${move >= 0 ? '+' : ''}${move.toStringAsFixed(1)}%', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
