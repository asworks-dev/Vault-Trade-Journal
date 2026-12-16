/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { Trade } from '../../shared/types';
import { tradePnl } from './format';

export interface AggregateStats {
  net: number;
  grossWin: number;
  grossLoss: number;
  wins: number;
  losses: number;
  breakeven: number;
  count: number;
  winRate: number;
  profitFactor: number | null;
  avgWin: number;
  avgLoss: number;
}

export interface DayStats {
  date: string;
  net: number;
  wins: number;
  losses: number;
  breakeven: number;
  count: number;
}

export function aggregate(trades: Trade[]): AggregateStats {
  let grossWin = 0;
  let grossLoss = 0;
  let wins = 0;
  let losses = 0;
  let breakeven = 0;

  for (const trade of trades) {
    const pnl = tradePnl(trade);
    if (pnl > 0.004) {
      wins += 1;
      grossWin += pnl;
    } else if (pnl < -0.004) {
      losses += 1;
      grossLoss += Math.abs(pnl);
    } else {
      breakeven += 1;
    }
  }

  const decided = wins + losses;
  return {
    net: trades.reduce((sum, trade) => sum + tradePnl(trade), 0),
    grossWin,
    grossLoss,
    wins,
    losses,
    breakeven,
    count: trades.length,
    winRate: decided ? (wins / decided) * 100 : 0,
    profitFactor: grossLoss > 0 ? grossWin / grossLoss : null,
    avgWin: wins ? grossWin / wins : 0,
    avgLoss: losses ? grossLoss / losses : 0,
  };
}

export function byDay(trades: Trade[]): Map<string, DayStats> {
  const map = new Map<string, DayStats>();
  for (const trade of trades) {
    const pnl = tradePnl(trade);
    const current = map.get(trade.date) ?? {
      date: trade.date,
      net: 0,
      wins: 0,
      losses: 0,
      breakeven: 0,
      count: 0,
    };
    current.net += pnl;
    current.count += 1;
    if (pnl > 0.004) current.wins += 1;
    else if (pnl < -0.004) current.losses += 1;
    else current.breakeven += 1;
    map.set(trade.date, current);
  }
  return map;
}

export function tradesForMonth(trades: Trade[], year: number, month: number): Trade[] {
  const prefix = `${year}-${String(month + 1).padStart(2, '0')}`;
  return trades.filter((trade) => trade.date.startsWith(prefix));
}
