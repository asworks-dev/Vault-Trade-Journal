// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import '../models/models.dart';
import 'defaults.dart';
import 'format.dart';
import 'metrics.dart';

enum AnalysisRange { all, m12, d90, d30 }

extension AnalysisRangeX on AnalysisRange {
  String get label => switch (this) {
        AnalysisRange.all => 'All time',
        AnalysisRange.m12 => '12 months',
        AnalysisRange.d90 => '90 days',
        AnalysisRange.d30 => '30 days',
      };

  String? startKey(DateTime now) {
    switch (this) {
      case AnalysisRange.all:
        return null;
      case AnalysisRange.m12:
        return dateKey(DateTime(now.year - 1, now.month, now.day));
      case AnalysisRange.d90:
        return dateKey(DateTime(now.year, now.month, now.day - 90));
      case AnalysisRange.d30:
        return dateKey(DateTime(now.year, now.month, now.day - 30));
    }
  }
}

class AnalysisKpi {
  const AnalysisKpi({required this.label, required this.value, required this.tone, required this.sub});
  final String label;
  final String value;
  final String tone;
  final String sub;
}

class EquityPoint {
  const EquityPoint({required this.value, required this.drawdown, required this.date});
  final double value;
  final double drawdown;
  final String date;
}

class MonthlyBar {
  const MonthlyBar({required this.key, required this.label, required this.net, required this.count, required this.best});
  final String key;
  final String label;
  final double net;
  final int count;
  final bool best;
}

class BucketRow {
  const BucketRow({required this.label, required this.net, required this.count, required this.winRate, required this.barPct});
  final String label;
  final double net;
  final int count;
  final double winRate;
  final double barPct;
}

class StreakInfo {
  const StreakInfo({
    required this.outcomes,
    required this.bestWin,
    required this.worstLoss,
    required this.currentLabel,
    required this.currentTone,
    required this.avgWin,
  });
  final List<String> outcomes;
  final int bestWin;
  final int worstLoss;
  final String currentLabel;
  final String currentTone;
  final String avgWin;
}

class SymbolLeader {
  const SymbolLeader({
    required this.symbol,
    required this.count,
    required this.winRate,
    required this.net,
    required this.barPct,
  });
  final String symbol;
  final int count;
  final double winRate;
  final double net;
  final double barPct;
}

class AnalysisModel {
  const AnalysisModel({
    required this.range,
    required this.count,
    required this.showing,
    required this.edgeLabel,
    required this.ordered,
    required this.kpis,
    required this.equity,
    required this.equityEnd,
    required this.maxDrawdown,
    required this.stats,
    required this.months,
    required this.monthSubtitle,
    required this.bestMonthLabel,
    required this.weekdays,
    required this.weekdayNote,
    required this.timeRows,
    required this.timeNote,
    required this.streaks,
    required this.rBuckets,
    required this.rNote,
    required this.leaders,
    required this.totalSymbols,
    required this.insights,
  });

  final AnalysisRange range;
  final int count;
  final String showing;
  final String edgeLabel;
  final List<Trade> ordered;
  final List<AnalysisKpi> kpis;
  final List<EquityPoint> equity;
  final double equityEnd;
  final double maxDrawdown;
  final AggregateStats stats;
  final List<MonthlyBar> months;
  final String monthSubtitle;
  final String bestMonthLabel;
  final List<BucketRow> weekdays;
  final String weekdayNote;
  final List<BucketRow> timeRows;
  final String timeNote;
  final StreakInfo streaks;
  final List<({String label, int count, double pct})> rBuckets;
  final String rNote;
  final List<SymbolLeader> leaders;
  final int totalSymbols;
  final List<({String tag, String title, String body, String tone})> insights;
}

typedef _Insight = ({String tag, String title, String body, String tone});

String _toneOf(double value, {bool positiveIsGood = true}) {
  if (value > 0.004) return positiveIsGood ? 'pos' : 'neg';
  if (value < -0.004) return positiveIsGood ? 'neg' : 'pos';
  return 'neutral';
}

/// Builds the complete All-Time Analysis model for one range.
AnalysisModel analyzeTrades(List<Trade> trades, AnalysisRange range, DateTime now, Fmt fmt) {
  final start = range.startKey(now);
  final ordered = trades.where((t) => start == null || t.date.compareTo(start) >= 0).toList()
    ..sort((a, b) => '${a.date} ${a.entryTime ?? ''}'.compareTo('${b.date} ${b.entryTime ?? ''}'));
  final count = ordered.length;
  final stats = aggregate(ordered);
  final daily = byDay(ordered).values.toList();

  final equity = <EquityPoint>[EquityPoint(value: 0, drawdown: 0, date: ordered.isEmpty ? '' : ordered.first.date)];
  var peak = 0.0;
  var maxDrawdown = 0.0;
  for (final trade in ordered) {
    final value = equity.last.value + tradePnl(trade);
    if (value > peak) peak = value;
    final dd = value - peak;
    if (dd < maxDrawdown) maxDrawdown = dd;
    equity.add(EquityPoint(value: value, drawdown: dd, date: trade.date));
  }
  final equityEnd = equity.last.value;
  int? recoveryTrades;
  if (maxDrawdown < -0.004) {
    var trough = 0;
    for (var i = 1; i < equity.length; i++) {
      if (equity[i].drawdown < equity[trough].drawdown) trough = i;
    }
    final priorPeak = equity[trough].value - equity[trough].drawdown;
    for (var i = trough + 1; i < equity.length; i++) {
      if (equity[i].value >= priorPeak - 0.004) {
        recoveryTrades = i - trough;
        break;
      }
    }
  }

  final pf = stats.profitFactor;
  final pfLabel = pf == null ? (stats.grossWin > 0 ? '∞' : '—') : pf.toStringAsFixed(2);
  final payoff = stats.avgLoss > 0.004 ? stats.avgWin / stats.avgLoss : null;
  final recoveryFactor = maxDrawdown < -0.004 ? stats.net / maxDrawdown.abs() : null;
  final greenDays = daily.where((d) => d.net > 0.004).length;
  DayStats? bestDay;
  DayStats? worstDay;
  for (final d in daily) {
    if (bestDay == null || d.net > bestDay.net) bestDay = d;
    if (worstDay == null || d.net < worstDay.net) worstDay = d;
  }
  final expectancy = count > 0 ? stats.net / count : 0.0;
  final periodLabel = count == 0
      ? ''
      : '${shortDate(ordered.first.date)} – ${shortDate(ordered.last.date)}';
  final showing = count == 0
      ? '${range.label} · no trades in this period'
      : '${range.label} · $count trade${count == 1 ? '' : 's'} · $periodLabel';
  final edgeLabel = count == 0
      ? 'No trades in range'
      : pf == null
          ? 'Edge: positive'
          : 'Edge: ${pf >= 1 ? 'positive' : 'negative'} · PF ${pf.toStringAsFixed(2)}';

  final kpis = <AnalysisKpi>[
    AnalysisKpi(
      label: 'Net P&L',
      value: fmt.money(stats.net),
      tone: _toneOf(stats.net),
      sub: 'Gross win ${fmt.money(stats.grossWin, signed: false, decimals: 0)} · loss ${fmt.money(stats.grossLoss, signed: false, decimals: 0)}',
    ),
    AnalysisKpi(
      label: 'Win rate',
      value: percent(stats.winRate),
      tone: 'neutral',
      sub: '${stats.wins} W · ${stats.losses} L · ${stats.breakeven} BE',
    ),
    AnalysisKpi(
      label: 'Profit factor',
      value: pfLabel,
      tone: 'neutral',
      sub: pf == null ? (stats.grossWin > 0 ? 'No losing trades yet' : 'No closed trades') : (pf >= 2 ? 'Top tier above 2.0' : pf >= 1 ? 'Positive edge' : 'Below break-even'),
    ),
    AnalysisKpi(
      label: 'Average win',
      value: fmt.money(stats.avgWin, signed: false),
      tone: 'neutral',
      sub: payoff != null ? 'Payoff ratio ${payoff.toStringAsFixed(2)}' : 'No losing trades yet',
    ),
    AnalysisKpi(
      label: 'Average loss',
      value: fmt.money(stats.avgLoss, signed: false),
      tone: 'neutral',
      sub: stats.avgLoss <= 0.004 ? 'No losing trades yet' : 'Per losing trade',
    ),
    AnalysisKpi(
      label: 'Total trades',
      value: '$count',
      tone: 'neutral',
      sub: '${daily.length} trading day${daily.length == 1 ? '' : 's'}',
    ),
    AnalysisKpi(label: 'Expectancy', value: fmt.money(expectancy), tone: _toneOf(expectancy), sub: 'Per trade'),
    AnalysisKpi(
      label: 'Max drawdown',
      value: maxDrawdown < -0.004 ? fmt.money(maxDrawdown) : fmt.money(0, signed: false),
      tone: maxDrawdown < -0.004 ? 'neg' : 'neutral',
      sub: maxDrawdown < -0.004 ? (recoveryTrades != null ? 'Recovered in $recoveryTrades trade${recoveryTrades == 1 ? '' : 's'}' : 'Not recovered yet') : 'No drawdown',
    ),
    AnalysisKpi(
      label: 'Recovery factor',
      value: recoveryFactor != null ? recoveryFactor.toStringAsFixed(1) : '—',
      tone: 'neutral',
      sub: 'Net ÷ max drawdown',
    ),
    AnalysisKpi(
      label: 'Best day',
      value: bestDay != null ? fmt.money(bestDay.net, decimals: 0) : '—',
      tone: bestDay != null && bestDay.net > 0.004 ? 'pos' : 'neutral',
      sub: bestDay != null ? shortDate(bestDay.date) : '—',
    ),
    AnalysisKpi(
      label: 'Worst day',
      value: worstDay != null ? fmt.money(worstDay.net, decimals: 0) : '—',
      tone: worstDay != null && worstDay.net < -0.004 ? 'neg' : 'neutral',
      sub: worstDay != null ? shortDate(worstDay.date) : '—',
    ),
    AnalysisKpi(
      label: 'Green days',
      value: '$greenDays / ${daily.length}',
      tone: 'neutral',
      sub: daily.isEmpty ? 'No sessions yet' : '${(greenDays / daily.length * 100).round()}% of sessions',
    ),
  ];

  // Month by month.
  final monthMap = <String, ({double net, int count})>{};
  for (final t in ordered) {
    final key = t.date.substring(0, 7);
    final cur = monthMap[key] ?? (net: 0.0, count: 0);
    monthMap[key] = (net: cur.net + tradePnl(t), count: cur.count + 1);
  }
  final monthKeys = <String>[];
  if (ordered.isNotEmpty) {
    var y = int.parse(ordered.first.date.substring(0, 4));
    var m = int.parse(ordered.first.date.substring(5, 7));
    final ly = int.parse(ordered.last.date.substring(0, 4));
    final lm = int.parse(ordered.last.date.substring(5, 7));
    while (y < ly || (y == ly && m <= lm)) {
      monthKeys.add('$y-${m.toString().padLeft(2, '0')}');
      m++;
      if (m > 12) {
        m = 1;
        y++;
      }
    }
  }
  var best = 0.0;
  for (final net in monthMap.values.map((e) => e.net)) {
    if (net > best) best = net;
  }
  final months = [
    for (final key in monthKeys)
      MonthlyBar(
        key: key,
        label: kMonthShort[int.parse(key.substring(5, 7)) - 1],
        net: monthMap[key]?.net ?? 0,
        count: monthMap[key]?.count ?? 0,
        best: best > 0.004 && ((monthMap[key]?.net ?? 0) - best).abs() < 0.005,
      ),
  ];
  final greenMonths = months.where((m) => m.net > 0.004).length;
  final bestMonth = months.where((m) => m.best).firstOrNull;
  final monthSubtitle = months.isEmpty
      ? 'Net P&L per month'
      : 'Net P&L per month · $greenMonths of ${months.length} month${months.length == 1 ? '' : 's'} green';
  final bestMonthLabel = bestMonth == null ? 'No green month yet' : 'Best: ${bestMonth.label} ${fmt.money(bestMonth.net, decimals: 0)}';

  // Weekday rhythm.
  final weekdayAcc = <int, ({double net, int count, int wins, int losses})>{};
  for (final t in ordered) {
    final day = dateFromKey(t.date).weekday % 7; // Sunday = 0
    final cur = weekdayAcc[day] ?? (net: 0.0, count: 0, wins: 0, losses: 0);
    final p = tradePnl(t);
    weekdayAcc[day] = (
      net: cur.net + p,
      count: cur.count + 1,
      wins: cur.wins + (p > 0.004 ? 1 : 0),
      losses: cur.losses + (p < -0.004 ? 1 : 0),
    );
  }
  final activeJsDays = weekdayAcc.keys.toSet();
  final weekdayOrder = [1, 2, 3, 4, 5, if (activeJsDays.contains(6)) 6, if (activeJsDays.contains(0)) 0];
  final weekdayMax = weekdayOrder.fold<double>(1, (m, d) => (weekdayAcc[d]?.net.abs() ?? 0) > m ? weekdayAcc[d]!.net.abs() : m);
  final weekdays = [
    for (final d in weekdayOrder)
      BucketRow(
        label: kWeekdayShort[(d + 6) % 7],
        net: weekdayAcc[d]?.net ?? 0,
        count: weekdayAcc[d]?.count ?? 0,
        winRate: (() {
          final a = weekdayAcc[d];
          if (a == null || a.wins + a.losses == 0) return 0.0;
          return a.wins / (a.wins + a.losses) * 100;
        })(),
        barPct: (weekdayAcc[d]?.net.abs() ?? 0) / weekdayMax * 100,
      ),
  ];
  final activeWeek = weekdays.where((r) => r.count > 0).toList();
  String weekdayNote;
  if (activeWeek.isEmpty) {
    weekdayNote = 'No weekday data in this period.';
  } else {
    final sharp = activeWeek.reduce((a, b) => (a.winRate > b.winRate || (a.winRate == b.winRate && a.net > b.net)) ? a : b);
    final soft = activeWeek.reduce((a, b) => (a.winRate < b.winRate || (a.winRate == b.winRate && a.net < b.net)) ? a : b);
    weekdayNote = activeWeek.length == 1
        ? '${sharp.label} is the only weekday with trades so far.'
        : '${soft.label} is your softest day at ${percent(soft.winRate)} wins; ${sharp.label} is your sharpest at ${percent(sharp.winRate)}.';
  }

  // Time-of-day buckets from entry time.
  const timeLabels = ['Open–10:30', '10:30–12', '12–2 pm', '2 pm–close'];
  final timeAcc = List.generate(4, (_) => (net: 0.0, count: 0, wins: 0, losses: 0));
  for (final t in ordered) {
    final parts = (t.entryTime ?? '').split(':');
    if (parts.length != 2) continue;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) continue;
    final minutes = h * 60 + m;
    final index = minutes < 630 ? 0 : (minutes < 720 ? 1 : (minutes < 840 ? 2 : 3));
    final p = tradePnl(t);
    final a = timeAcc[index];
    timeAcc[index] = (
      net: a.net + p,
      count: a.count + 1,
      wins: a.wins + (p > 0.004 ? 1 : 0),
      losses: a.losses + (p < -0.004 ? 1 : 0),
    );
  }
  final timeMax = timeAcc.fold<double>(1, (m, a) => a.net.abs() > m ? a.net.abs() : m);
  final timeRows = [
    for (var i = 0; i < 4; i++)
      BucketRow(
        label: timeLabels[i],
        net: timeAcc[i].net,
        count: timeAcc[i].count,
        winRate: timeAcc[i].wins + timeAcc[i].losses == 0 ? 0 : timeAcc[i].wins / (timeAcc[i].wins + timeAcc[i].losses) * 100,
        barPct: timeAcc[i].net.abs() / timeMax * 100,
      ),
  ];
  final activeTime = timeRows.where((r) => r.count > 0).toList();
  String timeNote;
  if (activeTime.isEmpty) {
    timeNote = 'Add entry times to your trades to see when your edge shows up.';
  } else if (stats.net > 0.004 && timeRows.first.count > 0 && timeRows.first.net > 0.004) {
    timeNote = '${(timeRows.first.net / stats.net * 100).round()}% of all profit comes from ${timeRows.first.count} trade${timeRows.first.count == 1 ? '' : 's'} taken in the first hour.';
  } else {
    final strongest = activeTime.reduce((a, b) => a.net > b.net ? a : b);
    timeNote = '${strongest.label} is your strongest window: ${fmt.money(strongest.net)} from ${strongest.count} trade${strongest.count == 1 ? '' : 's'}.';
  }

  // Streaks.
  final outcomes = [
    for (final t in ordered)
      tradePnl(t) > 0.004 ? 'win' : (tradePnl(t) < -0.004 ? 'loss' : 'even'),
  ];
  var bestWin = 0;
  var worstLoss = 0;
  var runType = '';
  var runLength = 0;
  final winRuns = <int>[];
  for (final o in outcomes) {
    if (o == 'even') {
      if (runType == 'win') winRuns.add(runLength);
      runType = '';
      runLength = 0;
      continue;
    }
    if (o == runType) {
      runLength++;
    } else {
      if (runType == 'win') winRuns.add(runLength);
      runType = o;
      runLength = 1;
    }
    if (o == 'win' && runLength > bestWin) bestWin = runLength;
    if (o == 'loss' && runLength > worstLoss) worstLoss = runLength;
  }
  if (runType == 'win') winRuns.add(runLength);
  final currentType = (outcomes.isEmpty || outcomes.last == 'even') ? '' : runType;
  final currentLength = currentType.isEmpty ? 0 : runLength;
  final streaks = StreakInfo(
    outcomes: outcomes.length > 20 ? outcomes.sublist(outcomes.length - 20) : outcomes,
    bestWin: bestWin,
    worstLoss: worstLoss,
    currentLabel: currentLength > 0 ? '$currentLength ${currentType == 'win' ? 'W' : 'L'}' : '—',
    currentTone: currentType == 'win' ? 'pos' : (currentType == 'loss' ? 'neg' : 'neutral'),
    avgWin: winRuns.isEmpty ? '—' : (winRuns.reduce((a, b) => a + b) / winRuns.length).toStringAsFixed(1),
  );

  // R multiples.
  final buckets = [0, 0, 0, 0, 0];
  var covered = 0;
  for (final t in ordered) {
    final stop = t.stopLoss;
    if (stop == null || stop <= 0 || stop >= t.entryPrice) continue;
    final risk = t.entryPrice - stop;
    final r = (t.shares != null && t.shares! > 0)
        ? tradePnl(t) / (risk * t.shares!)
        : (t.exitPrice - t.entryPrice) / risk;
    if (!r.isFinite) continue;
    covered++;
    if (r < 0) {
      buckets[0]++;
    } else if (r < 1) {
      buckets[1]++;
    } else if (r < 2) {
      buckets[2]++;
    } else if (r < 3) {
      buckets[3]++;
    } else {
      buckets[4]++;
    }
  }
  const rLabels = ['< 0R', '0–1R', '1–2R', '2–3R', '3R+'];
  final rMax = buckets.fold<int>(1, (m, v) => v > m ? v : m);
  final rBuckets = [
    for (var i = 0; i < 5; i++) (label: rLabels[i], count: buckets[i], pct: buckets[i] / rMax),
  ];
  final rNote = covered == 0
      ? 'Add a stop loss and targets on every trade to keep this chart exact.'
      : '$covered of $count trade${count == 1 ? '' : 's'} carried a stop loss.';

  // Symbol leaderboard.
  final sym = <String, ({int count, double net, int wins, int losses})>{};
  for (final t in ordered) {
    final cur = sym[t.symbol] ?? (count: 0, net: 0.0, wins: 0, losses: 0);
    final p = tradePnl(t);
    sym[t.symbol] = (
      count: cur.count + 1,
      net: cur.net + p,
      wins: cur.wins + (p > 0.004 ? 1 : 0),
      losses: cur.losses + (p < -0.004 ? 1 : 0),
    );
  }
  final symRows = sym.entries
      .map((e) => (
            symbol: e.key,
            count: e.value.count,
            net: e.value.net,
            winRate: e.value.wins + e.value.losses == 0 ? 0.0 : e.value.wins / (e.value.wins + e.value.losses) * 100,
          ))
      .toList()
    ..sort((a, b) => b.count != a.count ? b.count.compareTo(a.count) : b.net.compareTo(a.net));
  final maxCount = symRows.isEmpty ? 1 : symRows.map((r) => r.count).reduce((a, b) => a > b ? a : b);
  final leaders = [
    for (final row in symRows.take(5))
      SymbolLeader(
        symbol: row.symbol,
        count: row.count,
        winRate: row.winRate,
        net: row.net,
        barPct: row.count / maxCount * 100,
      ),
  ];

  // Insights.
  final insights = <_Insight>[];
  if (count == 0) {
    insights.add((tag: 'Strength', title: 'No trades in this period', body: 'Record trades in the Trading Journal to build your analysis.', tone: 'accent'));
    insights.add((tag: 'Watch', title: 'Nothing to filter yet', body: 'Weekday and time-of-day patterns appear after the first trades in this range.', tone: 'gold'));
    insights.add((tag: 'Momentum', title: 'A clean slate', body: 'Streaks and your best month are tracked from your first closed trade.', tone: 'green'));
  } else {
    if (stats.avgLoss <= 0.004) {
      insights.add((tag: 'Strength', title: 'No losing trades yet', body: stats.avgWin > 0 ? 'Every closed trade in this period finished green, averaging ${fmt.money(stats.avgWin, signed: false, decimals: 0)}.' : 'Every closed trade finished at breakeven or better.', tone: 'accent'));
    } else if (payoff != null && payoff >= 1) {
      insights.add((tag: 'Strength', title: 'Losses are small and stay small', body: 'Average loss is ${fmt.money(stats.avgLoss, signed: false, decimals: 0)} against a ${fmt.money(stats.avgWin, signed: false, decimals: 0)} average win, so one winner pays for ${payoff.toStringAsFixed(1)} losers.', tone: 'accent'));
    } else {
      insights.add((tag: 'Strength', title: 'Losers are bigger than winners', body: 'Average loss is ${fmt.money(stats.avgLoss, signed: false, decimals: 0)} against a ${fmt.money(stats.avgWin, signed: false, decimals: 0)} average win. Cut losers faster or let winners run.', tone: 'accent'));
    }
    final weakDay = activeWeek.where((r) => r.count > 0).fold<BucketRow?>(null, (w, r) => w == null || r.net < w.net ? r : w);
    final weakTime = activeTime.fold<BucketRow?>(null, (w, r) => w == null || r.net < w.net ? r : w);
    if (weakDay != null && weakTime != null) {
      insights.add((tag: 'Watch', title: '${weakDay.label} and ${weakTime.label} trades lag', body: 'They earn the least in this period: ${fmt.money(weakDay.net, decimals: 0)} on ${weakDay.label}s and ${fmt.money(weakTime.net, decimals: 0)} in ${weakTime.label}. A tighter filter there lifts expectancy.', tone: 'gold'));
    } else {
      insights.add((tag: 'Watch', title: 'Not enough data yet', body: 'Add trades with dates and entry times to see where your edge weakens.', tone: 'gold'));
    }
    insights.add((
      tag: 'Momentum',
      title: currentType == 'win' && currentLength > 0
          ? 'A $currentLength-trade win streak is live'
          : (currentType == 'loss' && currentLength > 0 ? 'A $currentLength-trade losing streak is live' : 'No active streak'),
      body: bestMonth != null ? '${kMonthNames[int.parse(bestMonth.key.substring(5, 7)) - 1]} is your best month at ${fmt.money(bestMonth.net, decimals: 0)}.' : 'No positive month yet in this period.',
      tone: 'green',
    ));
  }

  return AnalysisModel(
    range: range,
    count: count,
    showing: showing,
    edgeLabel: edgeLabel,
    ordered: ordered,
    kpis: kpis,
    equity: equity,
    equityEnd: equityEnd,
    maxDrawdown: maxDrawdown,
    stats: stats,
    months: months,
    monthSubtitle: monthSubtitle,
    bestMonthLabel: bestMonthLabel,
    weekdays: weekdays,
    weekdayNote: weekdayNote,
    timeRows: timeRows,
    timeNote: timeNote,
    streaks: streaks,
    rBuckets: rBuckets,
    rNote: rNote,
    leaders: leaders,
    totalSymbols: sym.length,
    insights: insights,
  );
}
