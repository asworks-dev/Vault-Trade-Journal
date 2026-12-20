/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/*
 * Deterministic sample vault for the desktop app and the browser preview.
 * - Trading Journal: every weekday of December 2026 (Tue 1 – Thu 31) has 1–3 trades.
 * - Playbook & Rules: three complete strategies.
 * - Watchlist: six stocks with notes; three carry a reminder set relative to
 *   the day the sample is loaded, so reminders stay in the future.
 * IDs start with `demo_` so loading the sample twice never duplicates a row.
 */
import { STRATEGY_SHOT_SLOTS, type Strategy } from './playbook';
import type { Trade } from './types';
import type { WatchItem } from './watchlist';

export interface DemoRows {
  trades: Trade[];
  strategies: Strategy[];
  watchlist: WatchItem[];
}

const round2 = (value: number): number => Math.round(value * 100) / 100;
const pad2 = (value: number): string => String(value).padStart(2, '0');

function dateKey(date: Date): string {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

function addDays(date: Date, days: number): Date {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate() + days);
}

function clockLabel(minutes: number): string {
  const clamped = Math.max(9 * 60 + 30, Math.min(15 * 60 + 55, minutes));
  return `${pad2(Math.floor(clamped / 60))}:${pad2(clamped % 60)}`;
}

/** Small seeded generator so every launch produces the same sample. */
function seeded(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const SYMBOLS: Array<{ s: string; p: number }> = [
  { s: 'NVDA', p: 182.4 },
  { s: 'AAPL', p: 231.2 },
  { s: 'TSLA', p: 342.6 },
  { s: 'MSFT', p: 468.3 },
  { s: 'AMD', p: 156.8 },
  { s: 'META', p: 612.5 },
  { s: 'AMZN', p: 224.1 },
  { s: 'SPY', p: 598.4 },
  { s: 'PLTR', p: 76.2 },
  { s: 'COIN', p: 268.7 },
  { s: 'NFLX', p: 905.3 },
  { s: 'GOOGL', p: 194.6 },
];

const SETUPS: string[] = [
  'Opening range break above the premarket high. Waited for the first five-minute pullback and entered on the reclaim with rising volume.',
  'VWAP reclaim after the morning flush. Risk defined under the swing low, scaled out into the prior day high.',
  'Bull flag on the 15-minute chart with a tightening range. Entered on the break of the flag high and moved the stop to breakeven after the first target.',
  'Gap-and-go continuation with relative strength versus the index. Trimmed half into the first target and trailed the rest.',
  'Failed breakdown below the prior low. The reversal back over VWAP with a higher low gave a clean entry against the level.',
  'Trend day pullback to the 20 EMA. Shallow retrace, strong bounce, managed with the 9 EMA trail.',
  'Momentum continuation after a clean break of the previous day high. Partial at 1R, rest into the measured move.',
  'Range fade at the top of the opening range on declining volume. Quick scalp, took the bulk off at the midpoint.',
];

function buildTrades(): Trade[] {
  const rng = seeded(20261201);
  const trades: Trade[] = [];
  for (let day = 1; day <= 31; day++) {
    const date = new Date(2026, 11, day);
    const weekday = date.getDay();
    if (weekday === 0 || weekday === 6) continue;
    const key = dateKey(date);
    const count = 1 + Math.floor(rng() * 3);
    for (let index = 0; index < count; index++) {
      const pick = SYMBOLS[Math.floor(rng() * SYMBOLS.length)];
      const entry = round2(pick.p * (0.985 + rng() * 0.03));
      const riskPct = 0.012 + rng() * 0.02;
      const stop = round2(entry * (1 - riskPct));
      const risk = entry - stop;
      const shares = Math.max(4, Math.round(1400 / entry));
      const entryMinute = 9 * 60 + 35 + Math.floor(rng() * 150);
      const exitMinute = entryMinute + 25 + Math.floor(rng() * 95);
      const notes = SETUPS[Math.floor(rng() * SETUPS.length)];
      const base = {
        id: `demo_${key}_${index + 1}`,
        date: key,
        symbol: pick.s,
        entryPrice: entry,
        stopLoss: stop,
        shares,
        entryTime: clockLabel(entryMinute),
        exitTime: clockLabel(exitMinute),
        notes,
      };
      const losing = rng() < 0.38;
      if (losing) {
        const exit = round2(entry - risk * (0.55 + rng() * 0.45));
        trades.push({
          ...base,
          exitPrice: exit,
          result: round2((exit - entry) * shares),
          percentage: round2(25 + rng() * 20),
          rr: `1:${(1.5 + rng() * 0.7).toFixed(1)}`,
        });
        continue;
      }
      const targetCount = rng() < 0.3 ? 1 : rng() < 0.72 ? 2 : 3;
      const targets: number[] = [];
      for (let t = 0; t < targetCount; t++) {
        targets.push(round2(entry + risk * (0.9 + t * 0.85 + rng() * 0.45)));
      }
      targets.sort((a, b) => a - b);
      const filled: number[] = [];
      let left = shares;
      for (let t = 0; t < targets.length; t++) {
        const take = t === targets.length - 1 ? left : Math.max(1, Math.round(shares / targets.length));
        const qty = Math.min(left, take);
        filled.push(qty);
        left -= qty;
      }
      const filledShares = filled.reduce((sum, qty) => sum + qty, 0);
      const result = round2(targets.reduce((sum, tp, t) => sum + (tp - entry) * filled[t], 0));
      const exitPrice = targets[targets.length - 1];
      const planned = (exitPrice - entry) / risk;
      trades.push({
        ...base,
        // Unfilled shares keep the full position size honest in the result line.
        shares: filledShares,
        exitPrice,
        takeProfits: targets,
        filledTargets: filled,
        result,
        percentage: round2(62 + rng() * 33),
        rr: `1:${planned.toFixed(1)}`,
      });
    }
  }
  return trades;
}

const BLANK_SHOTS = STRATEGY_SHOT_SLOTS.map((caption) => ({ url: '', caption }));

function buildStrategies(): Strategy[] {
  return [
    {
      id: 'demo_strategy_orb',
      name: 'Opening Range Breakout',
      thesis:
        'Trade the first clean break of the 15-minute opening range in the direction of the higher-timeframe trend. Wait for a candle close beyond the level and the first higher low before entering; skip narrow ranges and news spikes.',
      profile: [
        { k: 'Markets', v: 'Large-cap stocks and index ETFs' },
        { k: 'Timeframes', v: '15-minute range, 5-minute trigger, daily trend' },
        { k: 'Session', v: 'First 90 minutes' },
        { k: 'Direction', v: 'Long only' },
        { k: 'Max trades / day', v: '2' },
        { k: 'Risk per trade', v: '0.5% of account' },
      ],
      checklist: [
        'Daily trend is up or flat, not a gap-down day',
        'Opening range is at least 0.6% wide',
        'Relative volume above 1.5',
        'Break closes above the range high on the 5-minute chart',
        'Stop sits below the breakout candle low',
      ],
      entry: ['Enter on the first 5-minute close above the opening range high', 'Second entry allowed on the retest that holds the range high'],
      exit: ['Take half at 1R', 'Trail the rest under 9 EMA or exit at the measured move'],
      risk: ['One position at a time', 'No trade if the stop is wider than 1.2%'],
      manage: ['Move the stop to breakeven after the first target fills'],
      nogo: ['First 2 minutes after the open', 'Earnings day before the close', 'Range high fails twice'],
      mind: ['No chasing an extended third push'],
      review: ['Grade the entry timing and whether the first target was realistic'],
      screenshots: BLANK_SHOTS.map((shot) => ({ ...shot })),
    },
    {
      id: 'demo_strategy_vwap',
      name: 'VWAP Reclaim',
      thesis:
        'A morning flush that loses VWAP and then reclaims it with a higher low often marks the low of the session. Enter on the reclaim, risk under the flush low, and hold for a rotation back to the prior day high.',
      profile: [
        { k: 'Markets', v: 'High-volume large caps' },
        { k: 'Timeframes', v: '5-minute and 1-minute' },
        { k: 'Session', v: '10:00 – 12:00' },
        { k: 'Direction', v: 'Long only' },
        { k: 'Max trades / day', v: '1' },
        { k: 'Risk per trade', v: '0.4% of account' },
      ],
      checklist: [
        'Stock is up on the daily but flushed below VWAP',
        'Flush holds the prior day low or the 20 EMA on the 15-minute',
        'Reclaim candle closes above VWAP',
        'Higher low forms above the flush low',
      ],
      entry: ['Enter on the close of the reclaim candle', 'Add only if VWAP holds on the retest'],
      exit: ['First target is the opening price', 'Second target is the prior day high'],
      risk: ['Stop under the flush low, never wider than 1R'],
      manage: ['Take half at the opening price and move the stop to the entry'],
      nogo: ['Reclaim happens after 13:30', 'Volume is falling on the reclaim'],
      mind: ['Do not average down if the reclaim fails'],
      review: ['Note whether the flush was news-driven or a liquidity sweep'],
      screenshots: BLANK_SHOTS.map((shot) => ({ ...shot })),
    },
    {
      id: 'demo_strategy_pullback',
      name: 'Trend Pullback to 20 EMA',
      thesis:
        'In a clear intraday uptrend, the first pullback to the rising 20 EMA on the 5-minute chart with a higher low is a low-risk continuation entry. The stop goes under the higher low and the position trails the 9 EMA.',
      profile: [
        { k: 'Markets', v: 'Leading stocks on strong relative volume' },
        { k: 'Timeframes', v: '15-minute trend, 5-minute entry' },
        { k: 'Session', v: '10:30 – 15:00' },
        { k: 'Direction', v: 'Long only' },
        { k: 'Max trades / day', v: '2' },
        { k: 'Risk per trade', v: '0.5% of account' },
      ],
      checklist: [
        'Three higher highs and higher lows on the 15-minute',
        'Pullback is on lower volume',
        'Higher low prints at or above the 20 EMA',
        'Entry candle closes above the prior 5-minute high',
      ],
      entry: ['Enter on the break of the higher low candle high'],
      exit: ['Scale at 1R and 2R', 'Exit the rest on a 9 EMA close-through'],
      risk: ['Stop just under the higher low'],
      manage: ['Breakeven after 1R', 'Never widen the stop'],
      nogo: ['The pullback is deeper than 50% of the last impulse', 'Trend line has already broken'],
      mind: ['Skip the trade if it needs a chase entry above the target line'],
      review: ['Was the 20 EMA respected cleanly or cut through twice?'],
      screenshots: BLANK_SHOTS.map((shot) => ({ ...shot })),
    },
  ];
}

function note(id: string, at: Date, text: string): { id: string; at: string; text: string } {
  return { id, at: at.toISOString(), text };
}

function buildWatchlist(now: Date): WatchItem[] {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const day1 = addDays(today, 1);
  const day2 = addDays(today, 2);
  const day3 = addDays(today, 3);
  const createdAt = new Date(now.getTime() - 5 * 24 * 60 * 60 * 1000).toISOString();
  const base = {
    exit: '',
    screenshots: [] as string[],
    reminderOn: false,
    reminderDate: '',
    reminderTime: '',
    reminderNote: '',
    reminderFiredFor: '',
    createdAt,
  };
  return [
    {
      ...base,
      id: 'demo_watch_nvda',
      symbol: 'NVDA',
      session: 'Pre-market',
      status: 'Planned',
      bias: 'Bullish',
      catalyst: 'News',
      entry: '181.50',
      stop: '176.00',
      target: '196.00',
      reviewDate: dateKey(day1),
      thesis: 'Holding above the gap support. A clean break of the premarket high with volume opens the prior day high.',
      triggers: [
        { t: 'Holds the premarket high after the open', d: true },
        { t: 'Relative volume above 1.5', d: false },
        { t: 'Semis sector is green', d: false },
      ],
      notes: [
        note('demo_note_nvda_1', addDays(today, -1), 'Important: CPI print at 8:30 — check the gap before the open.'),
        note('demo_note_nvda_2', addDays(today, -2), 'Watchlist only for now. No entry until the range breaks.'),
      ],
      pinned: true,
      reminderOn: true,
      reminderDate: dateKey(day1),
      reminderTime: '09:30',
      reminderNote: 'Important: check the open after the CPI print before acting.',
    },
    {
      ...base,
      id: 'demo_watch_aapl',
      symbol: 'AAPL',
      session: 'In market',
      status: 'Watching',
      bias: 'Bullish',
      catalyst: 'Earnings',
      entry: '229.80',
      stop: '223.50',
      target: '244.00',
      reviewDate: dateKey(day2),
      thesis: 'Base under resistance into the report. Only a breakout on volume is worth taking.',
      triggers: [
        { t: 'Closes above 236 before the report', d: false },
        { t: 'Guidance stays firm', d: false },
      ],
      notes: [
        note('demo_note_aapl_1', addDays(today, -1), 'Earnings after the close. Decide before the report — no surprise holds.'),
        note('demo_note_aapl_2', addDays(today, -3), 'Review note: last quarter the gap faded in the first hour.'),
      ],
      pinned: false,
      reminderOn: true,
      reminderDate: dateKey(day2),
      reminderTime: '15:45',
      reminderNote: 'Earnings after the close — close or trim before the report.',
    },
    {
      ...base,
      id: 'demo_watch_tsla',
      symbol: 'TSLA',
      session: 'After hours',
      status: 'Entered',
      bias: 'Neutral',
      catalyst: 'High volume',
      entry: '338.00',
      stop: '326.50',
      target: '362.00',
      reviewDate: dateKey(day3),
      thesis: 'Half position from the reclaim. Managing into the prior high; the rest trails under the 9 EMA.',
      triggers: [
        { t: 'Holds above 340 into the close', d: true },
        { t: 'Volume dries up on the pullback', d: false },
      ],
      notes: [
        note('demo_note_tsla_1', addDays(today, -1), 'Important: trim half if it tags 355 into the close.'),
        note('demo_note_tsla_2', today, 'Not urgent — move the stop to breakeven after the next push.'),
      ],
      pinned: false,
      reminderOn: true,
      reminderDate: dateKey(day3),
      reminderTime: '09:15',
      reminderNote: 'Check the after-hours follow-through and the plan for the open.',
    },
    {
      ...base,
      id: 'demo_watch_msft',
      symbol: 'MSFT',
      session: 'Long-term',
      status: 'Watching',
      bias: 'Bullish',
      catalyst: 'None',
      entry: '',
      stop: '',
      target: '',
      reviewDate: dateKey(addDays(today, 10)),
      thesis: 'Cloud growth keeps compounding. Waiting for a pullback to the 50-day before starting a position.',
      triggers: [{ t: 'Pulls back to the 50-day average', d: false }],
      notes: [note('demo_note_msft_1', addDays(today, -4), 'Routine check-in: nothing actionable this week.')],
      pinned: false,
    },
    {
      ...base,
      id: 'demo_watch_amd',
      symbol: 'AMD',
      session: 'In market',
      status: 'Planned',
      bias: 'Bullish',
      catalyst: 'Breakout',
      entry: '158.00',
      stop: '152.50',
      target: '171.00',
      reviewDate: dateKey(addDays(today, 4)),
      thesis: 'Tightening range under the prior high. A volume breakout is the trigger.',
      triggers: [
        { t: 'Breaks and holds above 160', d: false },
        { t: 'Sector confirms the move', d: false },
      ],
      notes: [note('demo_note_amd_1', addDays(today, -2), 'Not important — just a level to keep on the radar.')],
      pinned: false,
    },
    {
      ...base,
      id: 'demo_watch_pltr',
      symbol: 'PLTR',
      session: 'In market',
      status: 'Passed',
      bias: 'Bearish',
      catalyst: 'News',
      entry: '',
      stop: '',
      target: '',
      reviewDate: '',
      thesis: 'Extended after the news spike. Passing on this one and waiting for a proper base.',
      triggers: [],
      notes: [note('demo_note_pltr_1', addDays(today, -5), 'Important: do not chase this spike — revisit next month.')],
      pinned: false,
    },
  ];
}

/** Builds the sample rows. Pass the current time so reminders stay in the future. */
export function buildDemoRows(now: Date = new Date()): DemoRows {
  return {
    trades: buildTrades(),
    strategies: buildStrategies(),
    watchlist: buildWatchlist(now),
  };
}

/** "46 trades, 3 strategies and 6 stocks" for the load message. */
export function demoCountSummary(counts: { trades: number; strategies: number; watchlist: number }): string {
  const parts: string[] = [];
  if (counts.trades) parts.push(`${counts.trades} trade${counts.trades === 1 ? '' : 's'}`);
  if (counts.strategies) parts.push(`${counts.strategies} strateg${counts.strategies === 1 ? 'y' : 'ies'}`);
  if (counts.watchlist) parts.push(`${counts.watchlist} stock${counts.watchlist === 1 ? '' : 's'}`);
  if (parts.length <= 1) return parts.join('');
  return `${parts.slice(0, -1).join(', ')} and ${parts[parts.length - 1]}`;
}
