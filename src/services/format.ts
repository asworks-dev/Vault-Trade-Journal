/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { currencyFor, DEFAULT_CURRENCY } from '../../shared/currencies';
import { formatMoney } from '../../shared/format';
import type { Trade } from '../../shared/types';

let displayCurrency = DEFAULT_CURRENCY;

/** Set by the vault provider whenever Settings → Currency changes. */
export function setDisplayCurrency(code: string): void {
  displayCurrency = code;
}

export function getDisplayCurrency(): string {
  return displayCurrency;
}

export function money(value: number, signed = true, decimals = 2): string {
  return formatMoney(value, displayCurrency, signed, decimals);
}

export function currencySymbol(): string {
  return currencyFor(displayCurrency).symbol.trim();
}

/**
 * Compact amount for tight surfaces (calendar days, weeks, month rollup).
 * 950 → +$950, 1,250 → +$1.25k, 12,500 → +$12.5k, 1.25m → +$1.25m.
 * Below 1,000 it stays exact; tooltips carry the full value everywhere.
 */
export function compactMoney(value: number, signed = true): string {
  const safe = Number.isFinite(value) ? value : 0;
  const absolute = Math.abs(safe);
  if (absolute < 1000) return money(safe, signed, absolute < 100 ? 2 : 0);

  const units = [
    { size: 1_000_000_000, suffix: 'b' },
    { size: 1_000_000, suffix: 'm' },
    { size: 1_000, suffix: 'k' },
  ];
  const unit = units.find((candidate) => absolute >= candidate.size) ?? units[2];
  const scaled = absolute / unit.size;
  const decimals = scaled >= 100 ? 0 : scaled >= 10 ? 1 : 2;
  const digits = scaled.toFixed(decimals).replace(/\.?0+$/, '');
  const symbol = currencyFor(displayCurrency).symbol;
  const sign = !signed || absolute < 0.005 ? '' : safe < 0 ? '-' : '+';
  return `${sign}${symbol}${digits}${unit.suffix}`;
}

/**
 * Width bucket for fixed-size cells (calendar days, week rollup). Long labels —
 * multi-letter symbols like CHF/AED or millions — step down a size so they are
 * never clipped or pushed into the neighbouring cell.
 */
export function fitClass(label: string): string {
  if (label.length >= 12) return ' is-tight';
  if (label.length >= 9) return ' is-snug';
  return '';
}

/** Exact money until it gets too wide for a fixed cell, then compact. */
export function adaptiveMoney(value: number, signed = true): string {
  return Math.abs(Number.isFinite(value) ? value : 0) >= 1_000_000
    ? compactMoney(value, signed)
    : money(value, signed);
}

export function percent(value: number, decimals = 0): string {
  if (!Number.isFinite(value)) return '—';
  return `${value.toFixed(decimals)}%`;
}

export type TradeOutcome = 'WIN' | 'LOSS' | 'BREAKEVEN';

export function tradePnl(trade: Trade): number {
  return Number.isFinite(trade.result) ? trade.result : 0;
}

export function tradeOutcome(trade: Trade): TradeOutcome {
  const pnl = tradePnl(trade);
  return pnl > 0.004 ? 'WIN' : pnl < -0.004 ? 'LOSS' : 'BREAKEVEN';
}

export function outcomeLabel(outcome: TradeOutcome): string {
  return outcome === 'WIN' ? 'Win' : outcome === 'LOSS' ? 'Loss' : 'Breakeven';
}

export function outcomeClass(outcome: TradeOutcome): string {
  return outcome === 'WIN' ? 'is-positive' : outcome === 'LOSS' ? 'is-negative' : 'is-neutral';
}

export function tradeMovePct(trade: Trade): number {
  if (!Number.isFinite(trade.entryPrice) || trade.entryPrice <= 0) return 0;
  const exit = trade.takeProfits?.length ? Math.max(...trade.takeProfits) : trade.exitPrice;
  return ((exit - trade.entryPrice) / trade.entryPrice) * 100;
}

export function dateFromKey(key: string): Date {
  const [year, month, day] = key.split('-').map(Number);
  return new Date(year, (month ?? 1) - 1, day ?? 1);
}

export function todayKey(): string {
  const now = new Date();
  return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
}

export function monthTitle(date: Date): string {
  return date.toLocaleDateString('en-US', { month: 'long', year: 'numeric' });
}

export function dayTitle(key: string): string {
  return dateFromKey(key).toLocaleDateString('en-US', {
    weekday: 'long',
    month: 'long',
    day: 'numeric',
    year: 'numeric',
  });
}

export function shortDate(key: string): string {
  return dateFromKey(key).toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
}

export function clockTime(iso: string): string {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return '--:--:--';
  return date.toLocaleTimeString('en-US', { hour12: false });
}

export function timestamp(iso: string): string {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return '—';
  return date.toLocaleString('en-US', {
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  });
}

export function relativeTime(iso: string): string {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return 'Never';
  const seconds = Math.round((Date.now() - date.getTime()) / 1000);
  if (seconds < 10) return 'Just now';
  if (seconds < 60) return `${seconds}s ago`;
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return `${minutes}m ago`;
  const hours = Math.round(minutes / 60);
  if (hours < 24) return `${hours}h ago`;
  return timestamp(iso);
}
