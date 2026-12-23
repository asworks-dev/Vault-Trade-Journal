// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
//
// Demo data used only for the browser preview review and the end-to-end
// check. It never ships inside the app and is never written to a real device.
//
// CLI usage (pipes a script into the browser preview's localStorage):
//   node tools/seed-demo.mjs | agent-browser --session <name> eval --stdin
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const trade = (id, date, symbol, entry, stop, tps, shares, result, rr, notes, times = false) => ({
  id,
  date,
  symbol,
  entryPrice: entry,
  stopLoss: stop,
  takeProfits: tps,
  filledTargets: tps.map((_, i) => i),
  shares,
  exitPrice: tps[tps.length - 1],
  result,
  rr,
  notes,
  ...(times ? { entryTime: '09:45', exitTime: '10:20' } : {}),
});

export function demoJournal() {
  const trades = [
    trade('demo-01', '2026-12-01', 'NVDA', 178.2, 175.6, [184.9], 40, 420.5, '1:2.56', 'Opening range breakout with strong volume.'),
    trade('demo-02', '2026-12-02', 'TSLA', 412.5, 406.0, [420.1], 15, -85.2, '1:1.17', 'Failed follow-through, cut at the stop.'),
    trade('demo-03', '2026-12-04', 'MSFT', 468.1, 464.0, [476.2], 25, 180.0, '1:1.98', 'Clean pullback to VWAP and reclaim.'),
    trade('demo-04', '2026-12-08', 'AMD', 221.4, 217.8, [226.0], 20, -40.0, '1:1.28', 'Chop. No edge, small loss.'),
    trade('demo-05', '2026-12-09', 'META', 612.0, 604.5, [627.3], 18, 310.75, '1:2.04', 'Gap and go, trailed under the 5-minute lows.'),
    trade('demo-06', '2026-12-11', 'SPY', 684.2, 680.0, [688.6], 25, 95.0, '1:1.05', 'Index momentum, trimmed into the close.'),
    trade('demo-07', '2026-12-15', 'TSLA', 405.0, 399.0, [414.4], 12, 62.4, '1:1.57', 'Reclaim of the premarket high.'),
    trade('demo-08', '2026-12-15', 'NVDA', 181.0, 178.5, [186.2], 15, -28.0, '2:1.04', 'Late entry, stopped on the reversal.', true),
  ];
  return {
    format: 'vault-trade.journal.folder',
    version: 1,
    exportedAt: '2026-12-16T15:00:00.000Z',
    updatedAt: '2026-12-16T15:00:00.000Z',
    trades,
  };
}

export function demoStrategies() {
  return [
    {
      id: 'demo-strategy-1',
      name: 'Opening Range Breakout',
      thesis: 'Trade the first decisive break of the 15-minute opening range when volume confirms and the broader market is aligned.',
      profile: [
        { k: 'Markets', v: 'US equities · large cap' },
        { k: 'Timeframes', v: '5-minute execution, daily context' },
        { k: 'Session', v: '09:45 – 11:00 ET' },
        { k: 'Direction', v: 'Long only' },
        { k: 'Max trades / day', v: '2' },
        { k: 'Risk per trade', v: '1% of account' },
      ],
      checklist: ['Premarket catalyst or gap', 'Relative strength vs SPY', 'Volume above 20-day average', 'Clear invalidation level'],
      entry: ['Wait for a close above the opening range high', 'Enter on the first pullback that holds VWAP', 'Skip if the breakout is more than 3% extended'],
      exit: ['Scale half at 2R and trail under 5-minute lows', 'Exit fully on a close back below VWAP'],
      risk: ['Risk no more than 1% per trade', 'Stop below the range low or recent swing low', 'No adding to a losing position'],
      manage: ['Move stop to breakeven after 1R', 'Trail the rest under higher lows'],
      nogo: ['Choppy open with overlapping bars', 'Earnings released after the open', 'Low relative volume'],
      mind: ['No revenge trades after a stop', 'One clean setup is enough'],
      review: ['Screenshot the entry and exit', 'Write one sentence on execution quality'],
      screenshots: [],
    },
    {
      id: 'demo-strategy-2',
      name: 'VWAP Reclaim',
      thesis: 'Catch the first clean reclaim of VWAP after an opening drive fails, with a tight risk against the reclaim low.',
      profile: [
        { k: 'Markets', v: 'High-volume momentum names' },
        { k: 'Timeframes', v: '2-minute execution' },
        { k: 'Session', v: '10:00 – 11:30 ET' },
        { k: 'Direction', v: 'Long only' },
        { k: 'Max trades / day', v: '1' },
        { k: 'Risk per trade', v: '0.75% of account' },
      ],
      checklist: ['Opening drive fails below VWAP', 'Higher low forms above the morning low', 'Reclaim candle closes above VWAP on volume'],
      entry: ['Enter on the close of the reclaim candle', 'Stop goes under the higher low'],
      exit: ['First target is the opening range high', 'Trail the remainder under VWAP'],
      risk: ['Risk 0.75% per trade', 'If VWAP rejects again, stand aside'],
      manage: ['Trim a third at 1.5R', 'Move stop to breakeven at 1R'],
      nogo: ['Downtrend day in the indices', 'Wide spreads or thin liquidity'],
      mind: ['Patience pays for the retest'],
      review: ['Note whether the reclaim held on the retest'],
      screenshots: [],
    },
  ];
}

export function demoWatchlist() {
  return [
    {
      id: 'demo-watch-1',
      symbol: 'NVDA',
      session: 'Pre-market',
      status: 'Watching',
      bias: 'Bullish',
      catalyst: 'Earnings',
      entry: '184.50',
      exit: '178.00',
      stop: '176.20',
      target: '192.00',
      reviewDate: '2026-12-22',
      thesis: 'Gap held above the prior breakout shelf. Watching for a range break with volume in the first 30 minutes.',
      triggers: [
        { t: 'Holds above 181.00 on the retest', d: true },
        { t: 'Breaks premarket high 184.50', d: false },
        { t: 'Volume above 1.5x average', d: false },
      ],
      notes: [{ id: 'demo-note-1', at: '2026-12-18T14:10:00.000Z', text: 'Supply is waiting near 185.30. Wait for the pullback hold before taking it.' }],
      screenshots: [],
      pinned: true,
      reminderOn: true,
      reminderDate: '2026-12-22',
      reminderTime: '09:30',
      reminderNote: 'Check the opening range and premarket high.',
      reminderFiredFor: '',
      createdAt: '2026-12-17T12:00:00.000Z',
    },
    {
      id: 'demo-watch-2',
      symbol: 'TSLA',
      session: 'Regular',
      status: 'Alert triggered',
      bias: 'Bearish',
      catalyst: 'Breakout',
      entry: '405.00',
      exit: '398.00',
      stop: '412.00',
      target: '392.00',
      reviewDate: '2026-12-21',
      thesis: 'Faded the reclaim of the premarket high. Watching for a breakdown below the midday shelf.',
      triggers: [{ t: 'Loses 404.00 with volume', d: true }, { t: 'Rejects strength at 407.00', d: false }],
      notes: [],
      screenshots: [],
      pinned: false,
      reminderOn: false,
      reminderDate: '',
      reminderTime: '',
      reminderNote: '',
      reminderFiredFor: '',
      createdAt: '2026-12-16T12:00:00.000Z',
    },
  ];
}

/** A JS snippet that seeds the demo vault and settings; optionally dark theme. */
export function seedScript({ theme = 'light', currency = 'USD' } = {}) {
  const journal = demoJournal();
  const strategies = demoStrategies();
  const watchlist = demoWatchlist();
  return [
    `localStorage.setItem('vault.journal', ${JSON.stringify(JSON.stringify(journal))});`,
    `localStorage.setItem('vault.strategies', ${JSON.stringify(JSON.stringify(strategies))});`,
    `localStorage.setItem('vault.watchlist', ${JSON.stringify(JSON.stringify(watchlist))});`,
    `localStorage.setItem('vault.settings', ${JSON.stringify(JSON.stringify({ theme, currency, watchlist: true }))});`,
    `'seeded ' + ${JSON.stringify(String(journal.trades.length))} + ' demo trades'`,
  ].join('\n');
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const wantsDark = process.argv.includes('--dark');
  process.stdout.write(seedScript({ theme: wantsDark ? 'dark' : 'light' }));
}
