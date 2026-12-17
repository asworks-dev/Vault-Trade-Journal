/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { isSafeImageUrl, uid } from './defaults';

/** One row of the strategy profile card, e.g. Markets → Index futures. */
export interface StrategyProfileRow {
  k: string;
  v: string;
}

/** A captioned reference chart attached to a strategy. */
export interface StrategyScreenshot {
  url: string;
  caption: string;
}

export interface Strategy {
  id: string;
  name: string;
  thesis: string;
  profile: StrategyProfileRow[];
  checklist: string[];
  entry: string[];
  exit: string[];
  risk: string[];
  manage: string[];
  nogo: string[];
  mind: string[];
  review: string[];
  screenshots: StrategyScreenshot[];
}

export const STRATEGY_RULE_KEYS = ['entry', 'exit', 'risk', 'manage', 'nogo', 'mind', 'review'] as const;
export type StrategyRuleKey = (typeof STRATEGY_RULE_KEYS)[number];

export const STRATEGY_LIMITS = {
  strategies: 100,
  name: 120,
  thesis: 2000,
  profileRows: 12,
  profileKey: 80,
  profileValue: 160,
  listItems: 20,
  listItem: 300,
  screenshotCaption: 100,
  screenshots: 24,
} as const;

/** Rows a brand-new strategy starts with, mirroring the strategy profile card. */
export const DEFAULT_PROFILE_KEYS = [
  'Markets',
  'Timeframes',
  'Session',
  'Direction',
  'Max trades / day',
  'Risk per trade',
] as const;

/** Starter reference-screenshot slots, mirroring the strategy sheet. */
export const STRATEGY_SHOT_SLOTS = ['A+ setup', 'Entry trigger', 'Invalid setup', 'Management'] as const;

export function blankStrategy(name: string): Strategy {
  return {
    id: uid('strategy'),
    name,
    thesis: '',
    profile: DEFAULT_PROFILE_KEYS.map((k) => ({ k, v: '' })),
    checklist: [],
    entry: [],
    exit: [],
    risk: [],
    manage: [],
    nogo: [],
    mind: [],
    review: [],
    screenshots: STRATEGY_SHOT_SLOTS.map((caption) => ({ url: '', caption })),
  };
}

/** Keeps the typed text as-is (including a trailing space) so editors never jump. */
function cleanText(value: unknown, limit: number): string {
  return typeof value === 'string' ? value.slice(0, limit) : '';
}

function cleanList(value: unknown, limit: number, itemLimit: number): string[] {
  if (!Array.isArray(value)) return [];
  return value.slice(0, limit).map((entry) => cleanText(entry, itemLimit));
}

function cleanProfile(value: unknown): StrategyProfileRow[] {
  if (!Array.isArray(value)) return [];
  const rows: StrategyProfileRow[] = [];
  for (const entry of value.slice(0, STRATEGY_LIMITS.profileRows)) {
    if (!entry || typeof entry !== 'object') continue;
    const raw = entry as Record<string, unknown>;
    rows.push({
      k: cleanText(raw.k, STRATEGY_LIMITS.profileKey),
      v: cleanText(raw.v, STRATEGY_LIMITS.profileValue),
    });
  }
  return rows;
}

function cleanScreenshots(value: unknown): StrategyScreenshot[] {
  if (!Array.isArray(value)) return [];
  const shots: StrategyScreenshot[] = [];
  for (const entry of value.slice(0, STRATEGY_LIMITS.screenshots)) {
    if (!entry || typeof entry !== 'object') continue;
    const raw = entry as Record<string, unknown>;
    if (typeof raw.url !== 'string') continue;
    // An empty url is a pending slot that still waits for its chart.
    if (raw.url !== '' && !isSafeImageUrl(raw.url)) continue;
    shots.push({
      url: raw.url,
      caption: cleanText(raw.caption, STRATEGY_LIMITS.screenshotCaption),
    });
  }
  return shots;
}

/**
 * Converts a stored or hand-edited strategy into the current shape. Blank text
 * fields are kept so an editor row does not vanish while it is being typed.
 */
export function normalizeStrategy(raw: unknown): Strategy | null {
  if (!raw || typeof raw !== 'object') return null;
  const input = raw as Record<string, unknown>;
  return {
    id:
      typeof input.id === 'string' && input.id.length > 0 && input.id.length <= 100
        ? input.id
        : uid('strategy'),
    name: cleanText(input.name, STRATEGY_LIMITS.name),
    thesis: cleanText(input.thesis, STRATEGY_LIMITS.thesis),
    profile: cleanProfile(input.profile),
    checklist: cleanList(input.checklist, STRATEGY_LIMITS.listItems, STRATEGY_LIMITS.listItem),
    entry: cleanList(input.entry, STRATEGY_LIMITS.listItems, STRATEGY_LIMITS.listItem),
    exit: cleanList(input.exit, STRATEGY_LIMITS.listItems, STRATEGY_LIMITS.listItem),
    risk: cleanList(input.risk, STRATEGY_LIMITS.listItems, STRATEGY_LIMITS.listItem),
    manage: cleanList(input.manage, STRATEGY_LIMITS.listItems, STRATEGY_LIMITS.listItem),
    nogo: cleanList(input.nogo, STRATEGY_LIMITS.listItems, STRATEGY_LIMITS.listItem),
    mind: cleanList(input.mind, STRATEGY_LIMITS.listItems, STRATEGY_LIMITS.listItem),
    review: cleanList(input.review, STRATEGY_LIMITS.listItems, STRATEGY_LIMITS.listItem),
    screenshots: cleanScreenshots(input.screenshots),
  };
}

export function normalizeStrategies(raw: unknown): Strategy[] {
  if (!Array.isArray(raw)) return [];
  const out: Strategy[] = [];
  for (const entry of raw.slice(0, STRATEGY_LIMITS.strategies)) {
    const strategy = normalizeStrategy(entry);
    if (strategy) out.push(strategy);
  }
  return out;
}

/** Display name for tabs, headings and PDFs when the name field is empty. */
export function strategyName(strategy: Strategy): string {
  return strategy.name.trim() || 'Untitled strategy';
}

/** The non-empty entries of a rule list, as numbered rows (01, 02, ...). */
export function numberedItems(items: string[]): Array<{ n: string; t: string }> {
  return items
    .map((t) => t.trim())
    .filter(Boolean)
    .map((t, index) => ({ n: String(index + 1).padStart(2, '0'), t }));
}
