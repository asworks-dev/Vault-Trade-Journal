/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import {
  WATCH_BIASES,
  WATCH_CATALYSTS,
  WATCH_SESSIONS,
  WATCH_STATUSES,
  type WatchItem,
  type WatchSession,
  type WatchStatus,
} from '../../shared/watchlist';

export type WatchSort = 'recent' | 'symbol';

export interface WatchOption<T extends string> {
  value: T;
  label: string;
}

function optionsOf<T extends string>(values: readonly T[]): Array<WatchOption<T>> {
  return values.map((value) => ({ value, label: value }));
}

export const SESSION_OPTIONS = optionsOf(WATCH_SESSIONS);
export const STATUS_OPTIONS = optionsOf(WATCH_STATUSES);
export const BIAS_OPTIONS = optionsOf(WATCH_BIASES);
export const CATALYST_OPTIONS = optionsOf(WATCH_CATALYSTS);
export const SESSION_FILTER_OPTIONS: Array<WatchOption<WatchSession | 'all'>> = [
  { value: 'all', label: 'All sessions' },
  ...optionsOf(WATCH_SESSIONS),
];
export const STATUS_FILTER_OPTIONS: Array<WatchOption<WatchStatus | 'all'>> = [
  { value: 'all', label: 'All statuses' },
  ...optionsOf(WATCH_STATUSES),
];
export const SORT_OPTIONS: Array<WatchOption<WatchSort>> = [
  { value: 'recent', label: 'Recently added' },
  { value: 'symbol', label: 'Ticker A–Z' },
];

export interface WatchCounts {
  marked: number;
  status: Record<WatchStatus, number>;
}

/** Summary numbers shown in the strip above the watchlist table. */
export function watchCounts(items: WatchItem[]): WatchCounts {
  const status = Object.fromEntries(WATCH_STATUSES.map((entry) => [entry, 0])) as Record<
    WatchStatus,
    number
  >;
  for (const item of items) status[item.status] += 1;
  return { marked: items.length, status };
}

/** Pinned stocks stay on top in every sort mode. */
function pinnedFirst(items: WatchItem[], compare: (a: WatchItem, b: WatchItem) => number): WatchItem[] {
  return [...items].sort((a, b) => {
    if (a.pinned !== b.pinned) return a.pinned ? -1 : 1;
    return compare(a, b);
  });
}

/** Returns a new, sorted list: newest first, or ticker A–Z. Pins stay on top. */
export function sortWatchlist(items: WatchItem[], sort: WatchSort): WatchItem[] {
  if (sort === 'symbol') {
    return pinnedFirst(items, (a, b) => a.symbol.localeCompare(b.symbol));
  }
  return pinnedFirst(items, (a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt));
}

/** Applies the search box and the session/status filters to the list. */
export function filterWatchlist(
  items: WatchItem[],
  query: string,
  session: WatchSession | 'all',
  status: WatchStatus | 'all',
): WatchItem[] {
  const needle = query.trim().toUpperCase();
  return items.filter((item) => {
    if (session !== 'all' && item.session !== session) return false;
    if (status !== 'all' && item.status !== status) return false;
    if (needle && !item.symbol.includes(needle)) return false;
    return true;
  });
}

/** Reads a price level as a number ("1,112.40" → 1112.4); null when blank or invalid. */
export function parsePrice(text: string): number | null {
  const cleaned = text.trim().replace(/[,\s$]/g, '');
  if (!cleaned) return null;
  const value = Number(cleaned);
  return Number.isFinite(value) ? value : null;
}
