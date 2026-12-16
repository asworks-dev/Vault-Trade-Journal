/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { JournalData, Settings, Trade } from './types';

/**
 * The portable form of the trading journal: one JSON file holding every trade
 * and its screenshot, so a desk can move to another machine without the vault.
 * Screenshots travel as base64 next to the trade that owns them; the local
 * `vt-media://` URL means nothing outside the machine that wrote it.
 */
export const JOURNAL_BUNDLE_FORMAT = 'vault-trade.journal';
export const JOURNAL_BUNDLE_VERSION = 1;
export const JOURNAL_TRADE_LIMIT = 5000;
export const JOURNAL_MEDIA_LIMIT = 5000;

export interface JournalBundleMedia {
  /** The `screenshot` value the trade pointed at when the bundle was written. */
  url: string;
  mime: 'image/png' | 'image/jpeg' | 'image/webp';
  /** Base64 payload without the data-URL prefix. */
  data: string;
}

export interface JournalBundle {
  format: typeof JOURNAL_BUNDLE_FORMAT;
  version: number;
  exportedAt: string;
  currency: string;
  trades: Trade[];
  media: JournalBundleMedia[];
}

/** What the transfer actually did; the UI reports these numbers, never a guess. */
export interface JournalTransferResult {
  ok: boolean;
  canceled?: boolean;
  /** Trades written (export) or added to this journal (import). */
  trades: number;
  screenshots: number;
  /** Rows the import recognised as already present. */
  skipped: number;
  message: string;
  /** The journal after an import, so the window can replace its copy. */
  journal?: JournalData;
  /** Settings restored from an imported folder. */
  settings?: Settings;
  /** The folder written by an export, so the window can point at it. */
  folder?: string;
}

const MIME_RE = /^image\/(png|jpeg|webp)$/;
const BASE64_RE = /^[A-Za-z0-9+/=]+$/;

export function journalFileName(at = new Date()): string {
  const pad = (value: number) => String(value).padStart(2, '0');
  return `vault-trade-journal-${at.getFullYear()}-${pad(at.getMonth() + 1)}-${pad(
    at.getDate(),
  )}-${pad(at.getHours())}${pad(at.getMinutes())}.json`;
}

/** A fresh bundle. Media is attached by the side that can read the files. */
export function buildJournalBundle(
  journal: JournalData,
  currency: string,
  exportedAt = new Date().toISOString(),
): JournalBundle {
  return {
    format: JOURNAL_BUNDLE_FORMAT,
    version: JOURNAL_BUNDLE_VERSION,
    exportedAt,
    currency,
    trades: journal.trades.slice(0, JOURNAL_TRADE_LIMIT).map((trade) => ({ ...trade })),
    media: [],
  };
}

/** Rejects anything that is not a journal written by this app. */
export function parseJournalBundle(text: string): JournalBundle | null {
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch {
    return null;
  }
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const doc = raw as Record<string, unknown>;
  if (doc.format !== JOURNAL_BUNDLE_FORMAT) return null;
  if (doc.version !== JOURNAL_BUNDLE_VERSION) return null;
  if (!Array.isArray(doc.trades)) return null;

  const media: JournalBundleMedia[] = [];
  if (Array.isArray(doc.media)) {
    for (const entry of doc.media.slice(0, JOURNAL_MEDIA_LIMIT)) {
      if (!entry || typeof entry !== 'object') continue;
      const item = entry as Record<string, unknown>;
      if (typeof item.url !== 'string' || typeof item.mime !== 'string') continue;
      if (typeof item.data !== 'string' || !BASE64_RE.test(item.data)) continue;
      if (!MIME_RE.test(item.mime)) continue;
      media.push({
        url: item.url,
        mime: item.mime as JournalBundleMedia['mime'],
        data: item.data,
      });
    }
  }

  return {
    format: JOURNAL_BUNDLE_FORMAT,
    version: JOURNAL_BUNDLE_VERSION,
    exportedAt: typeof doc.exportedAt === 'string' ? doc.exportedAt : new Date().toISOString(),
    currency: typeof doc.currency === 'string' ? doc.currency : '',
    trades: doc.trades.slice(0, JOURNAL_TRADE_LIMIT) as Trade[],
    media,
  };
}

/**
 * Union of two journals by trade id. An import never overwrites a row this
 * desk already has: the copy on the machine wins and the duplicate is counted.
 */
export function mergeJournalTrades(
  existing: Trade[],
  incoming: Trade[],
): { trades: Trade[]; added: number; skipped: number } {
  const ids = new Set(existing.map((trade) => trade.id));
  const trades = [...existing];
  let added = 0;
  let skipped = 0;
  for (const trade of incoming) {
    if (ids.has(trade.id)) {
      skipped += 1;
      continue;
    }
    ids.add(trade.id);
    trades.push(trade);
    added += 1;
  }
  trades.sort((a, b) => (a.date === b.date ? 0 : a.date < b.date ? -1 : 1));
  return { trades, added, skipped };
}
