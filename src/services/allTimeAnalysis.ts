/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { dateKey } from '../../shared/defaults';
import type { Trade } from '../../shared/types';
import { money, percent, shortDate, tradeOutcome, tradePnl } from './format';
import { aggregate, byDay } from './metrics';

export type AnalysisRange = 'all' | '12m' | '90d' | '30d';

export const ANALYSIS_RANGES: ReadonlyArray<{ id: AnalysisRange; label: string }> = [
  { id: 'all', label: 'All time' },
  { id: '12m', label: '12 months' },
  { id: '90d', label: '90 days' },
  { id: '30d', label: '30 days' },
];

export type Tone = 'pos' | 'neg' | 'neutral';
export type BarTone = 'accent' | 'amber' | 'green' | 'red' | 'muted';

export interface AnalysisKpi {
  label: string;
  value: string;
  tone: Tone;
  sub: string;
}

export interface MonthlyBar {
  key: string;
  label: string;
  net: number;
  count: number;
  heightPct: number;
  best: boolean;
}

export interface BucketRow {
  label: string;
  net: number;
  count: number;
  winRate: number;
  barPct: number;
  tone: BarTone;
}

export interface EquityPoint {
  value: number;
  drawdown: number;
  date: string;
}

export interface InsightCard {
  tag: string;
  tone: 'accent' | 'amber' | 'green';
  title: string;
  body: string;
}

export interface AnalysisModel {
  range: AnalysisRange;
  rangeTitle: string;
  count: number;
  showing: string;
  periodLabel: string;
  edgeLabel: string;
  kpis: AnalysisKpi[];
  equity: EquityPoint[];
  equityEnd: number;
  maxDrawdown: number;
  recoveryTrades: number | null;
  monthTicks: Array<{ point: number; label: string }>;
  donut: {
    winPct: number;
    lossPct: number;
    bePct: number;
    winRate: number;
    wins: number;
    losses: number;
    breakeven: number;
    total: number;
  };
  monthly: {
    months: MonthlyBar[];
    greenMonths: number;
    totalMonths: number;
    subtitle: string;
    bestLabel: string;
  };
  weekdays: { rows: BucketRow[]; note: string; hasData: boolean };
  timeOfDay: { rows: BucketRow[]; note: string; hasData: boolean };
  streaks: {
    outcomes: Array<'win' | 'loss' | 'even'>;
    bestWin: number;
    worstLoss: number;
    currentLabel: string;
    currentTone: Tone;
    avgWin: string;
  };
  rMultiple: {
    buckets: Array<{ label: string; count: number; barPct: number; tone: BarTone }>;
    covered: number;
    total: number;
    note: string;
  };
  leaders: Array<{
    symbol: string;
    count: number;
    sharePct: number;
    winRate: number;
    net: number;
    barPct: number;
    positive: boolean;
  }>;
  totalSymbols: number;
  insights: InsightCard[];
}

const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const MONTHS_LONG = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const WEEKDAY_LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

export function rangeLabel(range: AnalysisRange): string {
  return ANALYSIS_RANGES.find((entry) => entry.id === range)?.label ?? 'All time';
}

/** First day (YYYY-MM-DD) included in a rolling range, or null for all time. */
export function rangeStart(range: AnalysisRange, now = new Date()): string | null {
  if (range === 'all') return null;
  const year = now.getFullYear();
  const month = now.getMonth();
  const day = now.getDate();
  if (range === '12m') {
    const start = new Date(year - 1, month, day);
    return dateKey(start);
  }
  const days = range === '90d' ? 90 : 30;
  return dateKey(new Date(year, month, day - days));
}

function orderedTrades(trades: Trade[], range: AnalysisRange, now: Date): Trade[] {
  const start = rangeStart(range, now);
  return trades
    .filter((trade) => !start || trade.date >= start)
    .slice()
    .sort((a, b) => `${a.date} ${a.entryTime ?? ''}`.localeCompare(`${b.date} ${b.entryTime ?? ''}`));
}

function monthName(key: string): string {
  const [year, month] = key.split('-').map(Number);
  return `${MONTHS_SHORT[(month ?? 1) - 1]} ${year}`;
}

function periodLabelOf(ordered: Trade[]): string {
  if (!ordered.length) return '';
  const first = ordered[0].date;
  const last = ordered[ordered.length - 1].date;
  const [fy, fm] = first.split('-').map(Number);
  const [ly, lm] = last.split('-').map(Number);
  if (fy === ly && fm === lm) return `${MONTHS_SHORT[fm - 1]} ${fy}`;
  if (fy === ly) return `${MONTHS_SHORT[fm - 1]} – ${MONTHS_SHORT[lm - 1]} ${fy}`;
  return `${MONTHS_SHORT[fm - 1]} ${fy} – ${MONTHS_SHORT[lm - 1]} ${ly}`;
}



/** Everything the All-Time Analysis page and its PDF show, for one range. */
export function analyzeTrades(trades: Trade[], range: AnalysisRange, now = new Date()): AnalysisModel {
  const ordered = orderedTrades(trades, range, now);
  const count = ordered.length;
  const stats = aggregate(ordered);
  const rangeTitle = rangeLabel(range);
  const periodLabel = periodLabelOf(ordered);

  // Equity curve, drawdown and recovery.
  const equity: EquityPoint[] = [{ value: 0, drawdown: 0, date: ordered[0]?.date ?? '' }];
  let peak = 0;
  let maxDrawdown = 0;
  for (const trade of ordered) {
    const value = equity[equity.length - 1].value + tradePnl(trade);
    peak = Math.max(peak, value);
    const drawdown = value - peak;
    maxDrawdown = Math.min(maxDrawdown, drawdown);
    equity.push({ value, drawdown, date: trade.date });
  }
  const equityEnd = equity[equity.length - 1]?.value ?? 0;

  let recoveryTrades: number | null = null;
  if (maxDrawdown < -0.004) {
    let troughIndex = 0;
    for (let index = 1; index < equity.length; index += 1) {
      if (equity[index].drawdown < equity[troughIndex].drawdown) troughIndex = index;
    }
    const priorPeak = equity[troughIndex].value - equity[troughIndex].drawdown;
    for (let index = troughIndex + 1; index < equity.length; index += 1) {
      if (equity[index].value >= priorPeak - 0.004) {
        recoveryTrades = index - troughIndex;
        break;
      }
    }
  }

  // Month ticks along the equity curve (at most six, always first and last).
  const monthFirstPoint = new Map<string, number>();
  ordered.forEach((trade, index) => {
    const key = trade.date.slice(0, 7);
    if (!monthFirstPoint.has(key)) monthFirstPoint.set(key, index + 1);
  });
  const monthKeys = [...monthFirstPoint.keys()];
  let tickKeys = monthKeys;
  if (monthKeys.length > 6) {
    tickKeys = Array.from({ length: 6 }, (_, index) => {
      const position = Math.round((index * (monthKeys.length - 1)) / 5);
      return monthKeys[position];
    });
  }
  const monthTicks = tickKeys.map((key) => ({
    point: monthFirstPoint.get(key) ?? 0,
    label: MONTHS_SHORT[Number(key.slice(5, 7)) - 1],
  }));

  // Daily results for best / worst / green-day facts.
  const daily = [...byDay(ordered).values()];
  const tradingDays = daily.length;
  const greenDays = daily.filter((day) => day.net > 0.004).length;
  const bestDay = daily.reduce<typeof daily[number] | null>(
    (best, day) => (!best || day.net > best.net ? day : best),
    null,
  );
  const worstDay = daily.reduce<typeof daily[number] | null>(
    (worst, day) => (!worst || day.net < worst.net ? day : worst),
    null,
  );

  const payoff = stats.avgLoss > 0.004 ? stats.avgWin / stats.avgLoss : null;
  const recoveryFactor = maxDrawdown < -0.004 ? stats.net / Math.abs(maxDrawdown) : null;
  const pf = stats.profitFactor;
  const pfVerdict =
    pf === null
      ? stats.grossWin > 0
        ? 'No losing trades yet'
        : 'No closed trades'
      : pf >= 2
        ? 'Top tier above 2.0'
        : pf >= 1.5
          ? 'Solid edge'
          : pf >= 1
            ? 'Positive edge'
            : 'Below break-even';
  const pfLabel = pf === null ? (stats.grossWin > 0 ? '∞' : '—') : pf.toFixed(2);
  const edgeLabel = !count
    ? 'No trades in range'
    : pf === null
      ? 'Edge: positive'
      : `Edge: ${pf >= 1 ? 'positive' : 'negative'} · PF ${pf.toFixed(2)}`;

  const kpis: AnalysisKpi[] = [
    {
      label: 'Net P&L',
      value: money(stats.net),
      tone: stats.net > 0.004 ? 'pos' : stats.net < -0.004 ? 'neg' : 'neutral',
      sub: `Gross win ${money(stats.grossWin, false, 0)} · loss ${money(stats.grossLoss, false, 0)}`,
    },
    {
      label: 'Win rate',
      value: percent(stats.winRate, 0),
      tone: 'neutral',
      sub: `${stats.wins} W · ${stats.losses} L · ${stats.breakeven} BE`,
    },
    { label: 'Profit factor', value: pfLabel, tone: 'neutral', sub: pfVerdict },
    {
      label: 'Average win',
      value: money(stats.avgWin, false),
      tone: 'neutral',
      sub: payoff !== null ? `Payoff ratio ${payoff.toFixed(2)}` : 'No losing trades yet',
    },
    {
      label: 'Average loss',
      value: money(stats.avgLoss, false),
      tone: 'neutral',
      sub:
        stats.avgLoss <= 0.004
          ? 'No losing trades yet'
          : stats.avgLoss <= stats.avgWin
            ? 'Losses stay contained'
            : 'Losses run hot',
    },
    {
      label: 'Total trades',
      value: String(count),
      tone: 'neutral',
      sub: `${tradingDays} trading day${tradingDays === 1 ? '' : 's'}`,
    },
    {
      label: 'Expectancy',
      value: money(stats.count ? stats.net / stats.count : 0),
      tone: stats.net > 0.004 ? 'pos' : stats.net < -0.004 ? 'neg' : 'neutral',
      sub: 'Per trade',
    },
    {
      label: 'Max drawdown',
      value: maxDrawdown < -0.004 ? money(maxDrawdown) : money(0, false),
      tone: maxDrawdown < -0.004 ? 'neg' : 'neutral',
      sub:
        maxDrawdown < -0.004
          ? recoveryTrades !== null
            ? `Recovered in ${recoveryTrades} trade${recoveryTrades === 1 ? '' : 's'}`
            : 'Not recovered yet'
          : 'No drawdown',
    },
    {
      label: 'Recovery factor',
      value: recoveryFactor !== null ? recoveryFactor.toFixed(1) : '—',
      tone: 'neutral',
      sub: 'Net ÷ max drawdown',
    },
    {
      label: 'Best day',
      value: bestDay ? money(bestDay.net, true, 0) : '—',
      tone: bestDay && bestDay.net > 0.004 ? 'pos' : 'neutral',
      sub: bestDay ? shortDate(bestDay.date) : '—',
    },
    {
      label: 'Worst day',
      value: worstDay ? money(worstDay.net, true, 0) : '—',
      tone: worstDay && worstDay.net < -0.004 ? 'neg' : 'neutral',
      sub: worstDay ? shortDate(worstDay.date) : '—',
    },
    {
      label: 'Green days',
      value: `${greenDays} / ${tradingDays}`,
      tone: 'neutral',
      sub: tradingDays ? `${Math.round((greenDays / tradingDays) * 100)}% of sessions` : 'No sessions yet',
    },
  ];

  // Outcome mix.
  const total = Math.max(count, 1);
  const donut = {
    winPct: (stats.wins / total) * 100,
    lossPct: (stats.losses / total) * 100,
    bePct: (stats.breakeven / total) * 100,
    winRate: stats.winRate,
    wins: stats.wins,
    losses: stats.losses,
    breakeven: stats.breakeven,
    total: count,
  };

  // Month by month.
  const monthMap = new Map<string, { net: number; count: number }>();
  for (const trade of ordered) {
    const key = trade.date.slice(0, 7);
    const entry = monthMap.get(key) ?? { net: 0, count: 0 };
    entry.net += tradePnl(trade);
    entry.count += 1;
    monthMap.set(key, entry);
  }
  const monthKeysForBars: string[] = [];
  if (ordered.length) {
    const [fy, fm] = ordered[0].date.slice(0, 7).split('-').map(Number);
    const [ly, lm] = ordered[ordered.length - 1].date.slice(0, 7).split('-').map(Number);
    let cursorYear = fy;
    let cursorMonth = fm;
    while (cursorYear < ly || (cursorYear === ly && cursorMonth <= lm)) {
      monthKeysForBars.push(`${cursorYear}-${String(cursorMonth).padStart(2, '0')}`);
      cursorMonth += 1;
      if (cursorMonth > 12) {
        cursorMonth = 1;
        cursorYear += 1;
      }
    }
  }
  const maxAbsMonth = Math.max(1, ...monthKeysForBars.map((key) => Math.abs(monthMap.get(key)?.net ?? 0)));
  const bestMonthNet = Math.max(0, ...monthKeysForBars.map((key) => monthMap.get(key)?.net ?? 0));
  const months: MonthlyBar[] = monthKeysForBars.map((key) => {
    const entry = monthMap.get(key) ?? { net: 0, count: 0 };
    const best = bestMonthNet > 0.004 && Math.abs(entry.net - bestMonthNet) < 0.005;
    return {
      key,
      label: MONTHS_SHORT[Number(key.slice(5, 7)) - 1],
      net: entry.net,
      count: entry.count,
      heightPct: entry.net === 0 ? 0 : Math.max(6, (Math.abs(entry.net) / maxAbsMonth) * 100),
      best,
    };
  });
  const greenMonths = months.filter((month) => month.net > 0.004).length;
  const totalMonths = months.length;
  const bestMonth = months.find((month) => month.best) ?? null;
  const monthly = {
    months,
    greenMonths,
    totalMonths,
    subtitle: totalMonths
      ? `Net P&L per month · ${greenMonths} of ${totalMonths} month${totalMonths === 1 ? '' : 's'} green`
      : 'Net P&L per month',
    bestLabel: bestMonth ? `Best: ${bestMonth.label} ${money(bestMonth.net, true, 0)}` : 'No green month yet',
  };

  // Day of week (Mon–Fri always; weekend rows only when they have trades).
  const weekdaySums = new Map<number, { net: number; count: number; wins: number; losses: number }>();
  for (const trade of ordered) {
    const [year, month, day] = trade.date.split('-').map(Number);
    const jsDay = new Date(year, (month ?? 1) - 1, day ?? 1).getDay();
    const entry = weekdaySums.get(jsDay) ?? { net: 0, count: 0, wins: 0, losses: 0 };
    const pnl = tradePnl(trade);
    entry.net += pnl;
    entry.count += 1;
    if (pnl > 0.004) entry.wins += 1;
    else if (pnl < -0.004) entry.losses += 1;
    weekdaySums.set(jsDay, entry);
  }
  const weekdayOrder = [1, 2, 3, 4, 5]
    .concat(ordered.some((trade) => new Date(`${trade.date}T00:00:00`).getDay() === 6) ? [6] : [])
    .concat(ordered.some((trade) => new Date(`${trade.date}T00:00:00`).getDay() === 0) ? [0] : []);
  const weekdayRaw = weekdayOrder.map((jsDay) => {
    const entry = weekdaySums.get(jsDay) ?? { net: 0, count: 0, wins: 0, losses: 0 };
    const decided = entry.wins + entry.losses;
    return {
      jsDay,
      label: WEEKDAY_LONG[jsDay].slice(0, 3),
      net: entry.net,
      count: entry.count,
      winRate: decided ? (entry.wins / decided) * 100 : 0,
      wins: entry.wins,
      losses: entry.losses,
    };
  });
  const weekdayActive = weekdayRaw.filter((row) => row.count > 0);
  const weekdayBest = weekdayActive.reduce<typeof weekdayActive[number] | null>(
    (best, row) => (!best || row.winRate > best.winRate || (row.winRate === best.winRate && row.net > best.net) ? row : best),
    null,
  );
  const weekdayWorst = weekdayActive.reduce<typeof weekdayActive[number] | null>(
    (worst, row) =>
      !worst || row.winRate < worst.winRate || (row.winRate === worst.winRate && row.net < worst.net)
        ? row
        : worst,
    null,
  );
  const weekdayMaxAbs = Math.max(1, ...weekdayRaw.map((row) => Math.abs(row.net)));
  const weekdayRows: BucketRow[] = weekdayRaw.map((row) => {
    let tone: BarTone = 'muted';
    if (row.count > 0) {
      if (row.net < -0.004) tone = 'red';
      else if (weekdayActive.length === 1) tone = 'accent';
      else if (weekdayBest && row.jsDay === weekdayBest.jsDay) tone = 'accent';
      else if (weekdayWorst && row.jsDay === weekdayWorst.jsDay && row.jsDay !== weekdayBest?.jsDay) tone = 'amber';
      else tone = 'green';
    }
    return {
      label: row.label,
      net: row.net,
      count: row.count,
      winRate: row.winRate,
      barPct: row.count ? (Math.abs(row.net) / weekdayMaxAbs) * 100 : 0,
      tone,
    };
  });
  const weekdayNote = !weekdayActive.length
    ? 'No weekday data in this period.'
    : weekdayActive.length === 1 || !weekdayBest || !weekdayWorst
      ? `${WEEKDAY_LONG[weekdayActive[0].jsDay]} is the only weekday with trades so far.`
      : weekdayBest.jsDay === weekdayWorst.jsDay
        ? `Every trading day lands on ${WEEKDAY_LONG[weekdayBest.jsDay]} so far.`
        : `${WEEKDAY_LONG[weekdayWorst.jsDay]} is your softest day at ${percent(weekdayWorst.winRate, 0)} wins; ${WEEKDAY_LONG[weekdayBest.jsDay]} is your sharpest at ${percent(weekdayBest.winRate, 0)}.`;

  // Time of day by entry time.
  const TIME_BUCKETS = ['Open–10:30', '10:30–12', '12–2 pm', '2 pm–close'];
  const timeSums = TIME_BUCKETS.map(() => ({ net: 0, count: 0, wins: 0, losses: 0 }));
  for (const trade of ordered) {
    if (!trade.entryTime) continue;
    const [hour, minute] = trade.entryTime.split(':').map(Number);
    if (!Number.isFinite(hour) || !Number.isFinite(minute)) continue;
    const minutes = hour * 60 + minute;
    const bucketIndex = minutes < 630 ? 0 : minutes < 720 ? 1 : minutes < 840 ? 2 : 3;
    const entry = timeSums[bucketIndex];
    const pnl = tradePnl(trade);
    entry.net += pnl;
    entry.count += 1;
    if (pnl > 0.004) entry.wins += 1;
    else if (pnl < -0.004) entry.losses += 1;
  }
  const timeRaw = TIME_BUCKETS.map((label, index) => {
    const entry = timeSums[index];
    const decided = entry.wins + entry.losses;
    return { label, ...entry, winRate: decided ? (entry.wins / decided) * 100 : 0 };
  });
  const timeActive = timeRaw.filter((row) => row.count > 0);
  const timeMaxAbs = Math.max(1, ...timeRaw.map((row) => Math.abs(row.net)));
  const timeBest = timeActive.reduce<typeof timeActive[number] | null>(
    (best, row) => (!best || row.net > best.net ? row : best),
    null,
  );
  const timeWorst = timeActive.reduce<typeof timeActive[number] | null>(
    (worst, row) => (!worst || row.net < worst.net ? row : worst),
    null,
  );
  const timeRows: BucketRow[] = timeRaw.map((row) => {
    let tone: BarTone = 'muted';
    if (row.count > 0) {
      if (row.net < -0.004) tone = 'red';
      else if (timeActive.length === 1) tone = 'accent';
      else if (timeBest && row.label === timeBest.label) tone = 'accent';
      else if (timeWorst && row.label === timeWorst.label && row.label !== timeBest?.label) tone = 'amber';
      else tone = 'green';
    }
    return {
      label: row.label,
      net: row.net,
      count: row.count,
      winRate: row.winRate,
      barPct: row.count ? (Math.abs(row.net) / timeMaxAbs) * 100 : 0,
      tone,
    };
  });
  const firstHour = timeRaw[0];
  const timeNote = !timeActive.length
    ? 'Add entry times to your trades to see when your edge shows up.'
    : stats.net > 0.004 && firstHour.count > 0 && firstHour.net > 0.004
      ? `${Math.round((firstHour.net / stats.net) * 100)}% of all profit comes from ${firstHour.count} trade${firstHour.count === 1 ? '' : 's'} taken in the first hour.`
      : timeBest
        ? `${timeBest.label} is your strongest window: ${money(timeBest.net)} from ${timeBest.count} trade${timeBest.count === 1 ? '' : 's'}.`
        : 'Add entry times to your trades to see when your edge shows up.';

  // Streaks across the whole range; the dot strip shows the last 20 trades.
  const outcomes: Array<'win' | 'loss' | 'even'> = ordered.map((trade) => {
    const outcome = tradeOutcome(trade);
    return outcome === 'WIN' ? 'win' : outcome === 'LOSS' ? 'loss' : 'even';
  });
  let bestWin = 0;
  let worstLoss = 0;
  const winRuns: number[] = [];
  let runType: 'win' | 'loss' | null = null;
  let runLength = 0;
  for (const outcome of outcomes) {
    if (outcome === 'even') {
      if (runType === 'win') winRuns.push(runLength);
      runType = null;
      runLength = 0;
      continue;
    }
    if (outcome === runType) {
      runLength += 1;
    } else {
      if (runType === 'win') winRuns.push(runLength);
      runType = outcome;
      runLength = 1;
    }
    if (outcome === 'win') bestWin = Math.max(bestWin, runLength);
    else worstLoss = Math.max(worstLoss, runLength);
  }
  if (runType === 'win') winRuns.push(runLength);
  let currentType: 'win' | 'loss' | null = runType;
  let currentLength = currentType ? runLength : 0;
  if (!outcomes.length || outcomes[outcomes.length - 1] === 'even') {
    currentType = null;
    currentLength = 0;
  }
  const streaks = {
    outcomes: outcomes.slice(-20),
    bestWin,
    worstLoss,
    currentLabel:
      currentType && currentLength
        ? `${currentLength} ${currentType === 'win' ? 'W' : 'L'}`
        : '—',
    currentTone: (currentType === 'win' ? 'pos' : currentType === 'loss' ? 'neg' : 'neutral') as Tone,
    avgWin: winRuns.length ? (winRuns.reduce((sum, value) => sum + value, 0) / winRuns.length).toFixed(1) : '—',
  };

  // R-multiple distribution from trades that carried a stop loss.
  const buckets = [0, 0, 0, 0, 0];
  let covered = 0;
  for (const trade of ordered) {
    const entry = trade.entryPrice;
    const stop = trade.stopLoss;
    if (typeof stop !== 'number' || !Number.isFinite(stop) || stop <= 0 || stop >= entry) continue;
    const riskPerShare = entry - stop;
    let r: number;
    if (trade.shares && trade.shares > 0) {
      r = tradePnl(trade) / (riskPerShare * trade.shares);
    } else {
      r = (trade.exitPrice - entry) / riskPerShare;
    }
    if (!Number.isFinite(r)) continue;
    covered += 1;
    if (r < 0) buckets[0] += 1;
    else if (r < 1) buckets[1] += 1;
    else if (r < 2) buckets[2] += 1;
    else if (r < 3) buckets[3] += 1;
    else buckets[4] += 1;
  }
  const rLabels = ['< 0R', '0–1R', '1–2R', '2–3R', '3R+'];
  const rTones: BarTone[] = ['red', 'amber', 'green', 'green', 'accent'];
  const rMax = Math.max(1, ...buckets);
  const rMultiple = {
    buckets: buckets.map((value, index) => ({
      label: rLabels[index],
      count: value,
      barPct: value ? Math.max(10, (value / rMax) * 100) : 0,
      tone: rTones[index],
    })),
    covered,
    total: count,
    note:
      covered === 0
        ? 'Add a stop loss and targets on every trade to keep this chart exact.'
        : `${covered} of ${count} trade${count === 1 ? '' : 's'} carried a stop loss.`,
  };

  // Symbol leaderboard: the five most traded tickers.
  const symbolMap = new Map<string, { count: number; net: number; wins: number; losses: number }>();
  for (const trade of ordered) {
    const entry = symbolMap.get(trade.symbol) ?? { count: 0, net: 0, wins: 0, losses: 0 };
    const pnl = tradePnl(trade);
    entry.count += 1;
    entry.net += pnl;
    if (pnl > 0.004) entry.wins += 1;
    else if (pnl < -0.004) entry.losses += 1;
    symbolMap.set(trade.symbol, entry);
  }
  const symbolRows = [...symbolMap.entries()]
    .map(([symbol, entry]) => {
      const decided = entry.wins + entry.losses;
      return { symbol, ...entry, winRate: decided ? (entry.wins / decided) * 100 : 0 };
    })
    .sort((a, b) => b.count - a.count || b.net - a.net);
  const maxSymbolCount = Math.max(1, ...symbolRows.map((row) => row.count));
  const leaders = symbolRows.slice(0, 5).map((row) => ({
    symbol: row.symbol,
    count: row.count,
    sharePct: count ? (row.count / count) * 100 : 0,
    winRate: row.winRate,
    net: row.net,
    barPct: (row.count / maxSymbolCount) * 100,
    positive: row.net >= -0.004,
  }));

  // Insight cards, computed from the same numbers.
  const insights: InsightCard[] = [];
  if (!count) {
    insights.push({
      tag: 'Strength',
      tone: 'accent',
      title: 'No trades in this period',
      body: 'Record trades in the Trading Journal to build your analysis.',
    });
    insights.push({
      tag: 'Watch',
      tone: 'amber',
      title: 'Nothing to filter yet',
      body: 'Weekday and time-of-day patterns appear after the first trades in this range.',
    });
    insights.push({
      tag: 'Momentum',
      tone: 'green',
      title: 'A clean slate',
      body: 'Streaks and your best month are tracked from your first closed trade.',
    });
  } else {
    if (stats.avgLoss <= 0.004) {
      insights.push({
        tag: 'Strength',
        tone: 'accent',
        title: 'No losing trades yet',
        body:
          stats.avgWin > 0
            ? `Every closed trade in this period finished green, averaging ${money(stats.avgWin, false, 0)}.`
            : 'Every closed trade in this period finished at breakeven or better.',
      });
    } else if (payoff !== null && payoff >= 1) {
      insights.push({
        tag: 'Strength',
        tone: 'accent',
        title: 'Losses are small and stay small',
        body: `Average loss is ${money(stats.avgLoss, false, 0)} against a ${money(stats.avgWin, false, 0)} average win, so one winner pays for ${payoff.toFixed(1)} losers.`
      });
    } else {
      insights.push({
        tag: 'Strength',
        tone: 'accent',
        title: 'Losers are bigger than winners',
        body: `Average loss is ${money(stats.avgLoss, false, 0)} against a ${money(stats.avgWin, false, 0)} average win. Cut losers faster or let winners run.`,
      });
    }

    const weakDay = weekdayActive.reduce<typeof weekdayActive[number] | null>(
      (worst, row) => (!worst || row.net < worst.net ? row : worst),
      null,
    );
    const weakBucket = timeActive.reduce<typeof timeActive[number] | null>(
      (worst, row) => (!worst || row.net < worst.net ? row : worst),
      null,
    );
    if (weakDay && weakBucket) {
      insights.push({
        tag: 'Watch',
        tone: 'amber',
        title: `${WEEKDAY_LONG[weakDay.jsDay]} and ${weakBucket.label} trades lag`,
        body: `They earn the least in this period: ${money(weakDay.net, true, 0)} on ${WEEKDAY_LONG[weakDay.jsDay]}s and ${money(weakBucket.net, true, 0)} in ${weakBucket.label}. A tighter filter there lifts expectancy.`,
      });
    } else if (weakDay) {
      insights.push({
        tag: 'Watch',
        tone: 'amber',
        title: `${WEEKDAY_LONG[weakDay.jsDay]} trades earn the least`,
        body: `${money(weakDay.net, true, 0)} across ${weakDay.count} trade${weakDay.count === 1 ? '' : 's'} on ${WEEKDAY_LONG[weakDay.jsDay]}s. Add entry times to see which hours lag too.`,
      });
    } else if (weakBucket) {
      insights.push({
        tag: 'Watch',
        tone: 'amber',
        title: `${weakBucket.label} trades earn the least`,
        body: `${money(weakBucket.net, true, 0)} across ${weakBucket.count} trade${weakBucket.count === 1 ? '' : 's'} in that window.`,
      });
    } else {
      insights.push({
        tag: 'Watch',
        tone: 'amber',
        title: 'Not enough data yet',
        body: 'Add trades with dates and entry times to see where your edge weakens.',
      });
    }

    const best = months.find((month) => month.best) ?? null;
    const currentMonthKey = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
    const streakTitle =
      currentType === 'win' && currentLength
        ? `A ${currentLength}-trade win streak is live`
        : currentType === 'loss' && currentLength
          ? `A ${currentLength}-trade losing streak is live`
          : 'No active streak';
    const bestBody = best
      ? `${MONTHS_LONG[Number(best.key.slice(5, 7)) - 1]} is your best month at ${money(best.net, true, 0)}${best.key === currentMonthKey ? ' so far' : ''}.`
      : 'No positive month yet in this period.';
    insights.push({ tag: 'Momentum', tone: 'green', title: streakTitle, body: bestBody });
  }

  return {
    range,
    rangeTitle,
    count,
    showing: count
      ? `${rangeTitle} · ${count} trade${count === 1 ? '' : 's'} · ${periodLabel}`
      : `${rangeTitle} · no trades in this period`,
    periodLabel,
    edgeLabel,
    kpis,
    equity,
    equityEnd,
    maxDrawdown,
    recoveryTrades,
    monthTicks,
    donut,
    monthly,
    weekdays: { rows: weekdayRows, note: weekdayNote, hasData: weekdayActive.length > 0 },
    timeOfDay: { rows: timeRows, note: timeNote, hasData: timeActive.length > 0 },
    streaks,
    rMultiple,
    leaders,
    totalSymbols: symbolMap.size,
    insights,
  };
}

/** Month display helper ("2026-12" → "Dec 2026"). */
export function monthLabelOf(key: string): string {
  return monthName(key);
}
