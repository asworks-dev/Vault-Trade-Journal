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
import 'period_analysis_screen.dart';
import 'trade_detail_screen.dart';
import 'trade_form_screen.dart';

/// Trading Journal: a desktop-style metrics panel with a period dropdown, a
/// clean P&L calendar, and the day-grouped trade log for the chosen period.
class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key, required this.controller});
  final VaultController controller;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  final ScrollController _scroll = ScrollController();
  late int _seenJump;

  VaultController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _seenJump = controller.jumpNonce;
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
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  void _newTrade() => _addTradeOn(todayKey());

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
      final day = controller.selectedDayKey ?? todayKey();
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

  void _openWeek(MonthWeek week) {
    _openAnalysis(_weekTarget(controller.cursorMonth, week));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final fmt = controller.fmt;
        final scoped = controller.scopedTrades;
        final stats = aggregate(scoped);
        final sorted = [...scoped]..sort((a, b) {
            final c = b.date.compareTo(a.date);
            return c != 0 ? c : (b.entryTime ?? '').compareTo(a.entryTime ?? '');
          });
        final pf = stats.profitFactor;
        final pfLabel = pf == null ? (stats.grossWin > 0 ? '∞' : '—') : pf.toStringAsFixed(2);

        final groups = <String, List<Trade>>{};
        for (final trade in sorted) {
          groups.putIfAbsent(trade.date, () => []).add(trade);
        }

        final selectedDay = controller.selectedDayKey;
        return ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 118),
          children: [
            _HeroCard(
              controller: controller,
              stats: stats,
              pfLabel: pfLabel,
              onReport: () => _openAnalysis(_scopeTarget()),
            ),
            const SizedBox(height: 10),
            _CalendarCard(
              controller: controller,
              dayStats: byDay(controller.trades),
              onOpenMonth: () => _openAnalysis(_monthTarget(controller.cursorMonth)),
              onOpenWeek: _openWeek,
              onAddForDay: _addTradeOn,
            ),
            const SizedBox(height: 14),
            SectionHeader(
              'Trade log',
              subtitle: controller.scopePeriodLabel,
              trailing: VaultButton(
                label: 'New trade',
                icon: Icons.add_rounded,
                size: VaultButtonSize.sm,
                variant: VaultButtonVariant.primary,
                onTap: _newTrade,
              ),
            ),
            if (selectedDay != null) ...[
              const SizedBox(height: 8),
              _SelectedDayBar(
                date: selectedDay,
                trades: controller.tradesForDay(selectedDay),
                fmt: fmt,
                onAdd: () => _addTradeOn(selectedDay),
                onClear: () => controller.setScopeOption('month'),
              ),
            ],
            const SizedBox(height: 10),
            if (sorted.isEmpty)
              _EmptyLog(
                controller: controller,
                onNew: selectedDay == null ? _newTrade : () => _addTradeOn(selectedDay),
                onAll: () => controller.setScopeOption('all'),
                addLabel: selectedDay == null ? 'New trade' : 'Add trade on this day',
              )
            else
              for (final entry in groups.entries) ...[
                _DayHeader(date: entry.key, trades: entry.value, fmt: fmt),
                for (final trade in entry.value) ...[
                  _TradeCard(trade: trade, fmt: fmt, onTap: () => _openTrade(trade)),
                  const SizedBox(height: 7),
                ],
                const SizedBox(height: 7),
              ],
            if (sorted.isNotEmpty) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(child: Text('Showing ${controller.scopePeriodLabel}', style: context.sans(size: 11, color: p.muted, weight: FontWeight.w500))),
                  Pressable(
                    onTap: () => _openAnalysis(_scopeTarget()),
                    semanticLabel: 'Open period report',
                    excludeSemantics: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Full report', style: context.sans(size: 11.5, weight: FontWeight.w700, color: p.accent)),
                        const SizedBox(width: 3),
                        Icon(Icons.arrow_forward_rounded, size: 14, color: p.accent),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.controller,
    required this.stats,
    required this.pfLabel,
    required this.onReport,
  });

  final VaultController controller;
  final AggregateStats stats;
  final String pfLabel;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final fmt = controller.fmt;
    final netColor = pnlColor(context, stats.net);
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SHOWING', style: context.eyebrow(size: 8.6, color: p.muted)),
                    const SizedBox(height: 2),
                    Text(
                      controller.scopePeriodLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.sans(size: 12, weight: FontWeight.w700, color: p.ink),
                    ),
                  ],
                ),
              ),
              Pressable(
                onTap: onReport,
                semanticLabel: 'Open the full period report',
                excludeSemantics: true,
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: p.isDark ? p.surfaceAlt : p.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.description_outlined, size: 13, color: p.muted),
                      const SizedBox(width: 4),
                      Text('Report', style: context.sans(size: 11, weight: FontWeight.w700, color: p.inkDim)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _PeriodDropdown(controller: controller),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: p.border),
          const SizedBox(height: 10),
          Row(
            children: [
              _HeroStat(label: 'Net P&L', value: stats.count == 0 ? '—' : fmt.money(stats.net), color: stats.count == 0 ? p.muted : netColor),
              _HeroStat(label: 'Win rate', value: stats.count == 0 ? '—' : percent(stats.winRate)),
              _HeroStat(label: 'Profit factor', value: pfLabel),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              _HeroStat(label: 'Avg win', value: stats.wins == 0 ? '—' : fmt.money(stats.avgWin, signed: false, decimals: 0)),
              _HeroStat(label: 'Avg loss', value: stats.losses == 0 ? '—' : fmt.money(stats.avgLoss, signed: false, decimals: 0)),
              _HeroStat(label: 'Trades', value: '${stats.count}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _PeriodDropdown extends StatelessWidget {
  const _PeriodDropdown({required this.controller});
  final VaultController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Semantics(
      label: 'Metrics period',
      container: true,
      explicitChildNodes: true,
      child: Container(
        height: 32,
        padding: const EdgeInsets.only(left: 9, right: 4),
        decoration: BoxDecoration(
          color: p.isDark ? p.surfaceAlt : p.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: p.border),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: controller.scopeOption,
            isDense: true,
            dropdownColor: p.surface,
            borderRadius: BorderRadius.circular(10),
            icon: Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: p.muted),
            style: context.sans(size: 11.5, weight: FontWeight.w700, color: p.ink),
            items: const [
              DropdownMenuItem(value: 'month', child: Text('Month')),
              DropdownMenuItem(value: 'week', child: Text('Week')),
              DropdownMenuItem(value: 'day', child: Text('Day')),
              DropdownMenuItem(value: 'all', child: Text('All time')),
            ],
            onChanged: (value) {
              if (value != null) controller.setScopeOption(value);
            },
          ),
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(label.toUpperCase(), style: context.eyebrow(size: 7.8, color: p.muted)),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: context.mono(size: 13, weight: FontWeight.w700, color: color ?? p.ink, letterSpacing: -0.4)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.controller,
    required this.dayStats,
    required this.onOpenMonth,
    required this.onOpenWeek,
    required this.onAddForDay,
  });
  final VaultController controller;
  final Map<String, DayStats> dayStats;
  final VoidCallback onOpenMonth;
  final ValueChanged<MonthWeek> onOpenWeek;
  final ValueChanged<String> onAddForDay;

  static const double _weekColumn = 46;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final fmt = controller.fmt;
    final month = controller.cursorMonth;
    final weeks = monthWeekRollups(month.year, month.month);
    final monthTrades = tradesForMonth(controller.trades, month.year, month.month);
    final monthAgg = aggregate(monthTrades);
    final selected = controller.selectedDayKey;
    final focusWeek = controller.scope == 'week' ? controller.weekFocusKey : null;
    final pf = monthAgg.profitFactor;
    final pfLabel = pf == null ? (monthAgg.grossWin > 0 ? '∞' : '—') : pf.toStringAsFixed(2);
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(9, 10, 9, 10),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(monthTitle(month), style: context.sans(size: 15, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1)),
                    const SizedBox(height: 2),
                    Text(
                      monthTrades.isEmpty
                          ? 'No trades this month'
                          : '${monthTrades.length} trade${monthTrades.length == 1 ? '' : 's'} · ${monthAgg.wins}W / ${monthAgg.losses}L',
                      style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted),
                    ),
                  ],
                ),
              ),
              _CalButton(icon: Icons.chevron_left_rounded, label: 'Previous month', onTap: () => controller.shiftMonth(-1)),
              Pressable(
                onTap: controller.goToToday,
                semanticLabel: 'Go to today',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  child: Text('Today', style: context.sans(size: 11, weight: FontWeight.w700, color: p.accent)),
                ),
              ),
              _CalButton(icon: Icons.chevron_right_rounded, label: 'Next month', onTap: () => controller.shiftMonth(1)),
            ],
          ),
          const SizedBox(height: 8),
          Container(height: 1, color: p.border),
          const SizedBox(height: 7),
          Row(
            children: [
              for (final label in kWeekdaysSunFirst)
                Expanded(
                  child: Center(
                    child: Text(
                      label.substring(0, 3).toUpperCase(),
                      style: context.eyebrow(size: 7.6, color: p.faint).copyWith(letterSpacing: 0.6),
                    ),
                  ),
                ),
              SizedBox(
                width: _weekColumn,
                child: Center(child: Text('WEEK', style: context.eyebrow(size: 7.2, color: p.faint).copyWith(letterSpacing: 0.6))),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final week in weeks)
            Row(
              children: [
                for (final cell in week.cells)
                  Expanded(
                    child: _DayCell(
                      cell: cell,
                      stats: dayStats[cell.key],
                      selected: selected == cell.key,
                      fmt: fmt,
                      onTap: () => controller.focusDay(cell.key),
                    ),
                  ),
                SizedBox(
                  width: _weekColumn,
                  child: _WeekCell(
                    week: week,
                    trades: controller.tradesForWeekInMonth(month, week.startKey),
                    selected: focusWeek != null && focusWeek.compareTo(week.startKey) >= 0 && focusWeek.compareTo(week.endKey) <= 0,
                    fmt: fmt,
                    onTap: () => onOpenWeek(week),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 6),
          Pressable(
            onTap: onOpenMonth,
            semanticLabel: 'Open ${monthTitle(month)} deep analysis',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: controller.scope == 'month' ? p.accent.withValues(alpha: 0.45) : p.border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(5)),
                    child: Text('MONTH', style: context.eyebrow(size: 7.6, color: p.accent)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('${monthTitle(month)} summary', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 11.5, weight: FontWeight.w700)),
                  ),
                  _MonthMetric(label: 'Net', value: monthTrades.isEmpty ? '—' : fmt.compactMoney(monthAgg.net), color: monthTrades.isEmpty ? p.muted : pnlColor(context, monthAgg.net)),
                  const SizedBox(width: 9),
                  _MonthMetric(label: 'Win', value: monthTrades.isEmpty ? '—' : percent(monthAgg.winRate, 0)),
                  const SizedBox(width: 9),
                  _MonthMetric(label: 'PF', value: monthTrades.isEmpty ? '—' : pfLabel),
                  const SizedBox(width: 3),
                  Icon(Icons.chevron_right_rounded, size: 15, color: p.faint),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekCell extends StatelessWidget {
  const _WeekCell({required this.week, required this.trades, required this.selected, required this.fmt, required this.onTap});
  final MonthWeek week;
  final List<Trade> trades;
  final bool selected;
  final Fmt fmt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final stats = aggregate(trades);
    final has = trades.isNotEmpty;
    final tone = has ? pnlColor(context, stats.net) : p.muted;
    return Padding(
      padding: const EdgeInsets.all(1.8),
      child: Pressable(
        onTap: onTap,
        semanticLabel: 'Open Week ${week.index} analysis, ${week.range}',
        excludeSemantics: true,
        pressedScale: 0.95,
        child: Container(
          height: 56,
          padding: const EdgeInsets.fromLTRB(4, 4, 2, 4),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : (p.isDark ? p.surfaceAlt.withValues(alpha: 0.55) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: selected ? p.accent : p.border, width: selected ? 1.2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text('W${week.index}', style: context.mono(size: 8.6, weight: FontWeight.w800, color: selected ? p.accent : p.inkDim, height: 1)),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 10, color: selected ? p.accent : p.faint),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(has ? fmt.compactMoney(stats.net) : '—', style: context.mono(size: 8.8, weight: FontWeight.w800, color: tone, letterSpacing: -0.3)),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  has ? '${trades.length} tr · ${percent(stats.winRate, 0)}' : 'No trades',
                  style: context.sans(size: 6.6, weight: FontWeight.w600, color: p.faint, height: 1.1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthMetric extends StatelessWidget {
  const _MonthMetric({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(label.toUpperCase(), style: context.eyebrow(size: 6.8, color: p.muted)),
        const SizedBox(height: 1),
        Text(value, style: context.mono(size: 9.5, weight: FontWeight.w700, color: color ?? p.ink, letterSpacing: -0.3)),
      ],
    );
  }
}

class _CalButton extends StatelessWidget {
  const _CalButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      excludeSemantics: true,
      pressedScale: 0.94,
      child: Container(
        width: 28,
        height: 28,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: p.border)),
        alignment: Alignment.center,
        child: Icon(icon, size: 17, color: p.muted),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.cell, required this.stats, required this.selected, required this.fmt, required this.onTap});

  final CalendarCell cell;
  final DayStats? stats;
  final bool selected;
  final Fmt fmt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final day = cell.date.day;
    final has = stats != null && cell.inMonth;
    final net = stats?.net ?? 0;
    final tone = pnlColor(context, net);
    final cellBg = p.isDark ? p.surfaceAlt.withValues(alpha: 0.55) : const Color(0xFFF8FAFC);
    final wins = stats?.wins ?? 0;
    final losses = stats?.losses ?? 0;
    final showWl = has && (wins > 0 || losses > 0);
    return Padding(
      padding: const EdgeInsets.all(1.8),
      child: Pressable(
        onTap: cell.inMonth ? onTap : null,
        semanticLabel:
            '${dayTitle(cell.key)}${has ? ', ${fmt.money(net)}, ${stats!.count} trade${stats!.count == 1 ? '' : 's'}${showWl ? ', $wins wins $losses losses' : ''}' : ', no trades. Tap to add a trade on this day'}',
        excludeSemantics: true,
        pressedScale: 0.95,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: !cell.inMonth ? Colors.transparent : (selected ? p.accentSoft : cellBg),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: !cell.inMonth
                  ? Colors.transparent
                  : (selected ? p.accent : (cell.isToday ? p.accent.withValues(alpha: 0.55) : p.border)),
              width: selected ? 1.3 : 1,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(3.5, 3, 3, 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '$day',
                    style: context.mono(
                      size: 8.8,
                      weight: FontWeight.w700,
                      color: !cell.inMonth
                          ? p.faint.withValues(alpha: 0.4)
                          : (selected || cell.isToday ? p.accent : p.muted),
                    ),
                  ),
                  if (cell.inMonth)
                    Expanded(
                      child: showWl
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: RichText(
                                text: TextSpan(
                                  style: context.mono(size: 6.6, weight: FontWeight.w800, height: 1, letterSpacing: 0),
                                  children: [
                                    if (wins > 0) TextSpan(text: '${wins}W', style: TextStyle(color: p.green)),
                                    if (wins > 0 && losses > 0) TextSpan(text: '/', style: TextStyle(color: p.faint)),
                                    if (losses > 0) TextSpan(text: '${losses}L', style: TextStyle(color: p.red)),
                                  ],
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
              Expanded(
                child: has
                    ? Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            fmt.compactMoney(net),
                            maxLines: 1,
                            style: context.mono(size: 9.2, weight: FontWeight.w700, color: tone, letterSpacing: -0.4),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              if (has)
                Center(
                  child: Text(
                    '${stats!.count} tr',
                    style: context.sans(size: 7.2, weight: FontWeight.w600, color: p.faint, height: 1),
                  ),
                )
              else
                const SizedBox(height: 7),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectedDayBar extends StatelessWidget {
  const _SelectedDayBar({required this.date, required this.trades, required this.fmt, required this.onAdd, required this.onClear});
  final String date;
  final List<Trade> trades;
  final Fmt fmt;
  final VoidCallback onAdd;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final net = trades.fold<double>(0, (sum, t) => sum + tradePnl(t));
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: p.isDark ? p.surface : p.accentSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.calendar_today_rounded, size: 13, color: p.accent),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(dayTitle(date), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 12, weight: FontWeight.w800)),
                Text(
                  trades.isEmpty ? 'No trades on this day' : '${trades.length} trade${trades.length == 1 ? '' : 's'} · ${fmt.money(net)}',
                  style: context.sans(size: 10.5, weight: FontWeight.w600, color: trades.isEmpty ? p.muted : pnlColor(context, net)),
                ),
              ],
            ),
          ),
          VaultButton(
            label: 'Add trade',
            icon: Icons.add_rounded,
            size: VaultButtonSize.xs,
            variant: VaultButtonVariant.primary,
            onTap: onAdd,
          ),
          const SizedBox(width: 2),
          IconBtn(icon: Icons.close_rounded, semanticLabel: 'Clear selected day', size: 30, iconSize: 15, onTap: onClear),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date, required this.trades, required this.fmt});
  final String date;
  final List<Trade> trades;
  final Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final net = trades.fold<double>(0, (sum, t) => sum + tradePnl(t));
    final d = dateFromKey(date);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 2),
      child: Row(
        children: [
          Text('${kWeekdayShort[d.weekday - 1]} · ${shortDate(date)}', style: context.sans(size: 12, weight: FontWeight.w800, color: p.ink)),
          const SizedBox(width: 7),
          Text('${trades.length} trade${trades.length == 1 ? '' : 's'}', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted)),
          const Spacer(),
          Text(fmt.money(net), style: context.mono(size: 11.5, weight: FontWeight.w700, color: pnlColor(context, net))),
        ],
      ),
    );
  }
}

class _TradeCard extends StatelessWidget {
  const _TradeCard({required this.trade, required this.fmt, required this.onTap});
  final Trade trade;
  final Fmt fmt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final pnl = tradePnl(trade);
    final tone = pnlColor(context, pnl);
    final move = tradeMovePct(trade);
    final time = trade.entryTime;
    final hasShots = (trade.screenshots ?? const []).isNotEmpty;
    return VaultCard(
      padding: const EdgeInsets.all(0),
      radius: 11,
      onTap: onTap,
      semanticLabel: '${trade.symbol} ${outcomeLabel(tradeOutcome(trade))} ${fmt.money(pnl)} on ${dayTitle(trade.date)}',
      clip: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: tone),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(trade.symbol, style: context.mono(size: 14, weight: FontWeight.w800, letterSpacing: 0.1)),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text('LONG', style: context.eyebrow(size: 7.5, color: p.muted)),
                              if (trade.shares != null) ...[
                                const SizedBox(width: 6),
                                Text('${trade.shares} sh', style: context.mono(size: 9.5, weight: FontWeight.w500, color: p.faint)),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text('${fmt.money(trade.entryPrice, signed: false)} → ${fmt.money(trade.exitPrice, signed: false)}', style: context.mono(size: 10.5, weight: FontWeight.w600, color: p.inkDim)),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text('${move >= 0 ? '+' : ''}${move.toStringAsFixed(1)}%', style: context.mono(size: 9.8, weight: FontWeight.w700, color: tone)),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              if (time != null) ...[
                                Icon(Icons.schedule_rounded, size: 11, color: p.faint),
                                const SizedBox(width: 3),
                                Text(time, style: context.mono(size: 9.6, weight: FontWeight.w500, color: p.muted)),
                                const SizedBox(width: 8),
                              ],
                              if (trade.rr != null && trade.rr!.isNotEmpty) ...[
                                Text('R:R ${trade.rr}', style: context.mono(size: 9.6, weight: FontWeight.w500, color: p.muted)),
                                const SizedBox(width: 8),
                              ],
                              if (hasShots) Icon(Icons.photo_outlined, size: 11, color: p.faint),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(fmt.money(pnl), style: context.mono(size: 13.5, weight: FontWeight.w800, color: tone)),
                        const SizedBox(height: 2),
                        Icon(Icons.chevron_right_rounded, size: 16, color: p.faint),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLog extends StatelessWidget {
  const _EmptyLog({required this.controller, required this.onNew, required this.onAll, required this.addLabel});
  final VaultController controller;
  final VoidCallback onNew;
  final VoidCallback onAll;
  final String addLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final hasAny = controller.trades.isNotEmpty;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      shadow: false,
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: Icon(Icons.edit_note_rounded, size: 22, color: p.accent),
          ),
          const SizedBox(height: 10),
          Text(
            hasAny ? 'Nothing in this period' : 'Your first trade starts here.',
            style: context.sans(size: 15, weight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            hasAny
                ? 'Pick another period, or record a trade for this day.'
                : 'Log the entry, stop and targets. Metrics, the calendar and reports fill in as you go.',
            textAlign: TextAlign.center,
            style: context.sans(size: 11.8, color: p.muted, weight: FontWeight.w500, height: 1.45),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: VaultButton(
                  label: addLabel,
                  icon: Icons.add_rounded,
                  variant: VaultButtonVariant.primary,
                  expand: true,
                  onTap: onNew,
                ),
              ),
              if (hasAny) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: VaultButton(
                    label: 'All time',
                    variant: VaultButtonVariant.secondary,
                    expand: true,
                    onTap: onAll,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
