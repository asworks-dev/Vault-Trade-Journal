/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { isSafeImageUrl, uid } from './defaults';

export const WATCH_SESSIONS = ['Pre-market', 'In market', 'After hours', 'Long-term'] as const;
export type WatchSession = (typeof WATCH_SESSIONS)[number];

export const WATCH_STATUSES = ['Watching', 'Planned', 'Entered', 'Exited', 'Passed'] as const;
export type WatchStatus = (typeof WATCH_STATUSES)[number];

export const WATCH_BIASES = ['Bullish', 'Bearish', 'Neutral'] as const;
export type WatchBias = (typeof WATCH_BIASES)[number];

export const WATCH_CATALYSTS = ['None', 'News', 'Earnings', 'Breakout', 'Halt', 'High volume'] as const;
export type WatchCatalyst = (typeof WATCH_CATALYSTS)[number];

/** A "waiting for" trigger on a watched stock. */
export interface WatchTrigger {
  t: string;
  d: boolean;
}

/** A dated note on a watched stock. */
export interface WatchNote {
  id: string;
  at: string;
  text: string;
}

/**
 * Watchlist items, shared by the desktop app, sync and vault backups.
 *
 * Reminders (reminderOn / reminderDate / reminderTime / reminderNote /
 * reminderFiredFor) hold a local date + time on the computer. The desktop app
 * checks them only while it is open. NOTE (mobile): the mobile app must
 * schedule these same fields as device notifications too; see
 * docs/reminders.md.
 */
export interface WatchItem {
  id: string;
  symbol: string;
  session: WatchSession;
  status: WatchStatus;
  bias: WatchBias;
  catalyst: WatchCatalyst;
  /** Price levels stay as typed, e.g. "112.40"; empty means not set. */
  entry: string;
  exit: string;
  stop: string;
  target: string;
  reviewDate: string;
  thesis: string;
  triggers: WatchTrigger[];
  notes: WatchNote[];
  screenshots: string[];
  pinned: boolean;
  reminderOn: boolean;
  /** Local reminder date, YYYY-MM-DD. */
  reminderDate: string;
  /** Local reminder time, HH:MM (24-hour). */
  reminderTime: string;
  reminderNote: string;
  /** The slot (`YYYY-MM-DDTHH:MM`) that already fired, so it fires once. */
  reminderFiredFor: string;
  createdAt: string;
}

export const WATCH_LIMITS = {
  items: 500,
  symbol: 16,
  price: 24,
  reviewDate: 40,
  thesis: 2000,
  triggers: 30,
  triggerText: 200,
  notes: 100,
  noteText: 1000,
  screenshots: 24,
  reminderNote: 200,
} as const;

const REMINDER_DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const REMINDER_TIME_RE = /^([01]\d|2[0-3]):[0-5]\d$/;
const REMINDER_SLOT_RE = /^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d$/;

/** Keeps the typed text as-is (including a trailing space) so editors never jump. */
function cleanText(value: unknown, limit: number): string {
  return typeof value === 'string' ? value.slice(0, limit) : '';
}

function pickOption<T extends string>(list: readonly T[], value: unknown, fallback: T): T {
  return typeof value === 'string' && (list as readonly string[]).includes(value) ? (value as T) : fallback;
}

function cleanTriggers(value: unknown): WatchTrigger[] {
  if (!Array.isArray(value)) return [];
  const out: WatchTrigger[] = [];
  for (const entry of value.slice(0, WATCH_LIMITS.triggers)) {
    if (!entry || typeof entry !== 'object') continue;
    const raw = entry as Record<string, unknown>;
    const t = cleanText(raw.t, WATCH_LIMITS.triggerText);
    if (!t.trim()) continue;
    out.push({ t: t.trim(), d: raw.d === true });
  }
  return out;
}

function cleanNotes(value: unknown, fallbackAt: string): WatchNote[] {
  if (!Array.isArray(value)) return [];
  const out: WatchNote[] = [];
  for (const entry of value.slice(0, WATCH_LIMITS.notes)) {
    if (!entry || typeof entry !== 'object') continue;
    const raw = entry as Record<string, unknown>;
    const text = cleanText(raw.text, WATCH_LIMITS.noteText);
    if (!text.trim()) continue;
    const at = typeof raw.at === 'string' && !Number.isNaN(Date.parse(raw.at)) ? raw.at : fallbackAt;
    out.push({
      id: typeof raw.id === 'string' && raw.id.length > 0 && raw.id.length <= 100 ? raw.id : uid('note'),
      at,
      text,
    });
  }
  return out;
}

function cleanReminderPattern(value: unknown, pattern: RegExp): string {
  const text = typeof value === 'string' ? value.trim() : '';
  return pattern.test(text) ? text : '';
}

function cleanScreenshots(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  return value
    .filter((url): url is string => typeof url === 'string' && isSafeImageUrl(url))
    .slice(0, WATCH_LIMITS.screenshots);
}

/** Converts a stored or hand-edited watchlist into the current shape. */
export function normalizeWatchItem(raw: unknown): WatchItem | null {
  if (!raw || typeof raw !== 'object') return null;
  const input = raw as Record<string, unknown>;
  const symbol = cleanText(input.symbol, WATCH_LIMITS.symbol).trim().toUpperCase();
  if (!symbol) return null;
  const createdAt =
    typeof input.createdAt === 'string' && !Number.isNaN(Date.parse(input.createdAt))
      ? input.createdAt
      : new Date().toISOString();
  return {
    id:
      typeof input.id === 'string' && input.id.length > 0 && input.id.length <= 100
        ? input.id
        : uid('watch'),
    symbol,
    session: pickOption(WATCH_SESSIONS, input.session, 'Pre-market'),
    status: pickOption(WATCH_STATUSES, input.status, 'Watching'),
    bias: pickOption(WATCH_BIASES, input.bias, 'Neutral'),
    catalyst: pickOption(WATCH_CATALYSTS, input.catalyst, 'None'),
    entry: cleanText(input.entry, WATCH_LIMITS.price),
    exit: cleanText(input.exit, WATCH_LIMITS.price),
    stop: cleanText(input.stop, WATCH_LIMITS.price),
    target: cleanText(input.target, WATCH_LIMITS.price),
    reviewDate: cleanText(input.reviewDate, WATCH_LIMITS.reviewDate),
    thesis: cleanText(input.thesis, WATCH_LIMITS.thesis),
    triggers: cleanTriggers(input.triggers),
    notes: cleanNotes(input.notes, createdAt),
    screenshots: cleanScreenshots(input.screenshots),
    pinned: input.pinned === true,
    reminderOn: input.reminderOn === true,
    reminderDate: cleanReminderPattern(input.reminderDate, REMINDER_DATE_RE),
    reminderTime: cleanReminderPattern(input.reminderTime, REMINDER_TIME_RE),
    reminderNote: cleanText(input.reminderNote, WATCH_LIMITS.reminderNote),
    reminderFiredFor: cleanReminderPattern(input.reminderFiredFor, REMINDER_SLOT_RE),
    createdAt,
  };
}

export function normalizeWatchlist(raw: unknown): WatchItem[] {
  if (!Array.isArray(raw)) return [];
  const out: WatchItem[] = [];
  for (const entry of raw.slice(0, WATCH_LIMITS.items)) {
    const item = normalizeWatchItem(entry);
    if (item) out.push(item);
  }
  return out;
}
