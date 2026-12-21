/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { JournalData, Settings, Trade } from './types';
import { DEFAULT_CURRENCY } from './currencies';
import { normalizeRr } from './rr';

export function uid(prefix = 'id'): string {
  const c = globalThis.crypto;
  if (c && typeof c.randomUUID === 'function') return `${prefix}_${c.randomUUID()}`;
  return `${prefix}_${Math.random().toString(36).slice(2)}${Date.now().toString(36)}`;
}

export function dateKey(date: Date): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export const SAVED_SYMBOL_LIMIT = 60;
const SAVED_SYMBOL_RE = /^[A-Z0-9.-]{1,12}$/;

/** True when a typed ticker fits the saved-symbol list on either app. */
export function isSavedSymbol(value: unknown): value is string {
  return typeof value === 'string' && SAVED_SYMBOL_RE.test(value);
}

/** Uppercases, dedupes and sorts the saved-symbol list from settings.json. */
export function normalizeSavedSymbols(input: unknown): string[] {
  if (!Array.isArray(input)) return [];
  const out: string[] = [];
  for (const value of input) {
    if (out.length >= SAVED_SYMBOL_LIMIT) break;
    if (typeof value !== 'string') continue;
    const symbol = value.trim().toUpperCase();
    if (!SAVED_SYMBOL_RE.test(symbol) || out.includes(symbol)) continue;
    out.push(symbol);
  }
  return out.sort();
}

export function defaultSettings(): Settings {
  // A new desk opens in the light workspace; the header switch moves it to the
  // dark terminal, and that choice is what settings.json keeps from then on.
  return { theme: 'light', currency: DEFAULT_CURRENCY, watchlist: true, savedSymbols: [] };
}

function round2(value: number): number {
  return Math.round(value * 100) / 100;
}

const TIME_RE = /^([01]\d|2[0-3]):[0-5]\d$/;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

type LegacyTrade = Partial<Trade> & {
  direction?: 'LONG' | 'SHORT';
  commission?: number;
  /** Journals written before a trade could hold more than one image. */
  screenshot?: string;
};

// Only images the app itself wrote are accepted. An imported or hand-edited
// journal therefore cannot turn a trade into a request to an external host.
const SCREENSHOT_RE =
  /^(?:vt-media:\/\/screenshots\/[a-f0-9-]+\.(?:png|jpg|webp)|screenshots\/[a-z0-9._-]+\.(?:png|jpe?g|webp)|data:image\/(?:png|jpeg|webp);base64,[a-z0-9+/=]+)$/i;

/** True when an image reference is a local vault file or an embedded image. */
export function isSafeImageUrl(value: unknown): value is string {
  return (
    typeof value === 'string' &&
    value.length > 0 &&
    // A base64 data URL for the 8 MB image ceiling is about 11 MB of text.
    value.length <= 12_000_000 &&
    SCREENSHOT_RE.test(value)
  );
}

/** Reads both the current list and the old single-image field, safely. */
function screenshotsFrom(raw: LegacyTrade): string[] {
  const source = Array.isArray(raw.screenshots)
    ? raw.screenshots
    : typeof raw.screenshot === 'string' && raw.screenshot
      ? [raw.screenshot]
      : [];
  return source.filter(isSafeImageUrl).slice(0, 200);
}

/**
 * Converts a legacy or hand-edited trade into the current long-only shape.
 * Older journals had direction and commission; those are discarded and, when no
 * result was stored, the result is derived from the long price move.
 */
export function normalizeTrade(raw: LegacyTrade): Trade | null {
  if (!raw || typeof raw !== 'object') return null;
  const symbol = typeof raw.symbol === 'string' ? raw.symbol.trim().toUpperCase() : '';
  const date = typeof raw.date === 'string' && DATE_RE.test(raw.date) ? raw.date : '';
  const entryPrice =
    typeof raw.entryPrice === 'number' && Number.isFinite(raw.entryPrice) ? raw.entryPrice : 0;
  if (!symbol || !date || entryPrice <= 0) return null;

  const shares =
    typeof raw.shares === 'number' && Number.isFinite(raw.shares) && raw.shares > 0
      ? Math.round(raw.shares)
      : undefined;
  const stopLoss =
    typeof raw.stopLoss === 'number' &&
    Number.isFinite(raw.stopLoss) &&
    raw.stopLoss > 0 &&
    raw.stopLoss < entryPrice
      ? round2(raw.stopLoss)
      : undefined;
  const takeProfits = Array.isArray(raw.takeProfits)
    ? raw.takeProfits
        .filter(
          (value): value is number =>
            typeof value === 'number' && Number.isFinite(value) && value > entryPrice,
        )
        .map(round2)
        .sort((a, b) => a - b)
        .slice(0, 10)
    : [];
  const storedExitPrice =
    typeof raw.exitPrice === 'number' && Number.isFinite(raw.exitPrice) ? raw.exitPrice : 0;
  // The highest take profit is the trade's exit. Older journals still carry a
  // stored exit price, so it remains the fallback when no target exists.
  const exitPrice = takeProfits.length ? takeProfits[takeProfits.length - 1] : storedExitPrice;
  if (exitPrice <= 0) return null;

  const longResult = round2((exitPrice - entryPrice) * (shares ?? 0));
  const result =
    typeof raw.result === 'number' && Number.isFinite(raw.result)
      ? round2(raw.result)
      : longResult;

  const percentage =
    typeof raw.percentage === 'number' && Number.isFinite(raw.percentage)
      ? Math.min(100, Math.max(0, round2(raw.percentage)))
      : undefined;
  const screenshots = screenshotsFrom(raw);

  return {
    id:
      typeof raw.id === 'string' && raw.id.length > 0 && raw.id.length <= 100
        ? raw.id
        : uid('trade'),
    date,
    symbol,
    entryPrice: round2(entryPrice),
    exitPrice: round2(exitPrice),
    stopLoss,
    takeProfits: takeProfits.length ? takeProfits : undefined,
    filledTargets: Array.isArray(raw.filledTargets)
      ? raw.filledTargets
          .filter(
            (value): value is number =>
              typeof value === 'number' && Number.isFinite(value) && value >= 0,
          )
          .map((value) => Math.round(value))
          .slice(0, 10)
      : undefined,
    shares,
    entryTime:
      typeof raw.entryTime === 'string' && TIME_RE.test(raw.entryTime) ? raw.entryTime : undefined,
    exitTime:
      typeof raw.exitTime === 'string' && TIME_RE.test(raw.exitTime) ? raw.exitTime : undefined,
    result,
    percentage,
    rr: normalizeRr(raw.rr),
    notes: typeof raw.notes === 'string' ? raw.notes.slice(0, 500) : '',
    screenshots: screenshots.length ? screenshots : undefined,
  };
}

export function normalizeJournal(journal: JournalData): JournalData {
  // A hand-edited or truncated journal.json parses as JSON without trades.
  // It must open as an empty journal, not crash the app on launch.
  const source = Array.isArray(journal?.trades) ? journal.trades : [];
  return {
    ...journal,
    updatedAt:
      typeof journal?.updatedAt === 'string' && journal.updatedAt
        ? journal.updatedAt
        : new Date().toISOString(),
    trades: source
      .map((trade) => normalizeTrade(trade))
      .filter((trade): trade is Trade => trade !== null),
  };
}
