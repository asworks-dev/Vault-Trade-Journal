/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { base64ToBytes } from './base64';
import { isCurrencyCode } from './currencies';
import { normalizeJournal, normalizeSavedSymbols, normalizeTrade } from './defaults';
import { normalizeStrategies } from './playbook';
import type { Strategy } from './playbook';
import { mergeReminderFields } from './reminders';
import type { JournalData, Settings, Trade } from './types';
import { normalizeWatchlist } from './watchlist';
import type { WatchItem } from './watchlist';
import { buildZip, readZip, type InflateRaw } from './zip';

/**
 * The complete vault backup: every page in one ZIP.
 *
 *   manifest.json     format, version, counts and the list of files
 *   journal.json      every trade, screenshots as screenshots/<name>
 *   strategies.json   every playbook strategy, screenshots as screenshots/<name>
 *   watchlist.json    every watched stock, screenshots as screenshots/<name>
 *   settings.json     theme, display currency, Watchlist toggle and saved symbols
 *   screenshots/      every image used by the three documents above
 *
 * Consistency and All-Time Analysis have no documents of their own: they are
 * computed from the trades and the display currency, so they travel inside
 * journal.json and settings.json.
 */
export const VAULT_ARCHIVE_FORMAT = 'vault-trade.vault';
export const VAULT_ARCHIVE_VERSION = 1;
export const VAULT_JOURNAL_FORMAT = 'vault-trade.journal.folder';
export const VAULT_JOURNAL_VERSION = 1;

export const VAULT_LIMITS = {
  zipBytes: 512 * 1024 * 1024,
  journalJson: 32 * 1024 * 1024,
  strategiesJson: 16 * 1024 * 1024,
  watchlistJson: 16 * 1024 * 1024,
  settingsJson: 64 * 1024,
  mediaFile: 8 * 1024 * 1024,
  mediaTotal: 512 * 1024 * 1024,
  mediaCount: 5000,
} as const;

const MEDIA_NAME_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,119}\.(png|jpe?g|webp)$/i;
const DATA_URL_RE = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/;

export interface VaultManifest {
  format: typeof VAULT_ARCHIVE_FORMAT;
  version: number;
  exportedAt: string;
  appVersion?: string;
  counts: {
    trades: number;
    strategies: number;
    watchlist: number;
    screenshots: number;
  };
  files: Array<{ path: string; bytes: number }>;
}

/** What an export wrote or an import added; the UI reports these numbers. */
export interface VaultTransferResult {
  ok: boolean;
  canceled?: boolean;
  message: string;
  trades: number;
  strategies: number;
  watchlist: number;
  screenshots: number;
  skippedTrades: number;
  skippedStrategies: number;
  skippedWatchlist: number;
  journal?: JournalData;
  settings?: Settings;
  strategiesData?: Strategy[];
  watchlistData?: WatchItem[];
  path?: string;
}

/** A dropped exported folder read in the window and sent over IPC. */
export interface VaultFolderPayload {
  journalText: string | null;
  settingsText: string | null;
  strategiesText: string | null;
  watchlistText: string | null;
  media: Array<{ name: string; base64: string }>;
}

export interface VaultMediaSource {
  name: string;
  bytes: Uint8Array;
}

export type VaultMediaResolver = (url: string) => VaultMediaSource | null;

export interface VaultBuildInput {
  journal: JournalData;
  settings: Settings;
  strategies: Strategy[];
  watchlist: WatchItem[];
  resolveMedia: VaultMediaResolver;
  appVersion?: string;
  exportedAt?: Date;
}

export interface VaultBuildResult {
  bytes: Uint8Array;
  fileName: string;
  manifest: VaultManifest;
  missingMedia: number;
}

export interface ParsedVault {
  journal: JournalData;
  settings: Settings | null;
  /** null when the archive had no strategies.json (legacy journal folder). */
  strategies: Strategy[] | null;
  /** null when the archive had no watchlist.json (legacy journal folder). */
  watchlist: WatchItem[] | null;
  media: Map<string, Uint8Array>;
  manifest: VaultManifest | null;
  legacy: boolean;
}

export type VaultParseResult =
  | { vault: ParsedVault; error?: undefined }
  | { vault: null; error: string };

export interface VaultMergeResult {
  journal: JournalData;
  strategies: Strategy[];
  watchlist: WatchItem[];
  settings: Settings | null;
  addedTrades: number;
  addedStrategies: number;
  addedWatchlist: number;
  skippedTrades: number;
  skippedStrategies: number;
  skippedWatchlist: number;
  screenshots: number;
  missingScreenshots: number;
}

export type VaultMediaWriter = (name: string, bytes: Uint8Array) => string | null;

function pad2(value: number): string {
  return String(value).padStart(2, '0');
}

export function vaultArchiveFileName(at: Date = new Date()): string {
  return `Vault Trade Journal Backup ${at.getFullYear()}-${pad2(at.getMonth() + 1)}-${pad2(
    at.getDate(),
  )} ${pad2(at.getHours())}${pad2(at.getMinutes())}.zip`;
}

export function isSafeMediaName(name: unknown): name is string {
  return typeof name === 'string' && MEDIA_NAME_RE.test(name) && !name.includes('..');
}

export function mimeForMediaName(name: string): string {
  const ext = name.slice(name.lastIndexOf('.') + 1).toLowerCase();
  if (ext === 'png') return 'image/png';
  if (ext === 'jpg' || ext === 'jpeg') return 'image/jpeg';
  return 'image/webp';
}

export function normalizeSettingsValue(input: unknown): Settings | null {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return null;
  const raw = input as Record<string, unknown>;
  if (raw.theme !== 'dark' && raw.theme !== 'light') return null;
  if (!isCurrencyCode(raw.currency)) return null;
  return {
    theme: raw.theme,
    currency: String(raw.currency).toUpperCase(),
    watchlist: raw.watchlist !== false,
    savedSymbols: normalizeSavedSymbols(raw.savedSymbols),
  };
}

export function emptyVaultResult(message: string, canceled = false): VaultTransferResult {
  return {
    ok: false,
    canceled,
    message,
    trades: 0,
    strategies: 0,
    watchlist: 0,
    screenshots: 0,
    skippedTrades: 0,
    skippedStrategies: 0,
    skippedWatchlist: 0,
  };
}

function plural(count: number, singular: string, pluralForm = `${singular}s`): string {
  return `${count} ${count === 1 ? singular : pluralForm}`;
}

/** "72 trades, 2 strategies, 5 stocks and 4 screenshots" */
export function vaultCountsSummary(counts: {
  trades: number;
  strategies: number;
  watchlist: number;
  screenshots: number;
}): string {
  const parts = [
    plural(counts.trades, 'trade'),
    plural(counts.strategies, 'strategy', 'strategies'),
    plural(counts.watchlist, 'stock'),
    plural(counts.screenshots, 'screenshot'),
  ];
  return `${parts.slice(0, -1).join(', ')} and ${parts[parts.length - 1]}`;
}

function encodeJson(value: unknown): Uint8Array {
  return new TextEncoder().encode(JSON.stringify(value, null, 2));
}

/**
 * Builds the complete vault ZIP. Every screenshot URL is rewritten to a
 * relative `screenshots/<name>` path, so the archive is self-contained.
 */
export function buildVaultArchive(input: VaultBuildInput): VaultBuildResult {
  const exportedAt = input.exportedAt ?? new Date();
  const iso = exportedAt.toISOString();
  const media = new Map<string, Uint8Array>();
  const urlToName = new Map<string, string>();
  let missingMedia = 0;

  const relativeFor = (url: string): string | null => {
    if (!url) return null;
    const known = urlToName.get(url);
    if (known) return `screenshots/${known}`;
    const resolved = input.resolveMedia(url);
    if (!resolved || !isSafeMediaName(resolved.name)) {
      missingMedia += 1;
      return null;
    }
    if (!resolved.bytes.length || resolved.bytes.length > VAULT_LIMITS.mediaFile) {
      missingMedia += 1;
      return null;
    }
    if (!media.has(resolved.name)) media.set(resolved.name, resolved.bytes);
    urlToName.set(url, resolved.name);
    return `screenshots/${resolved.name}`;
  };

  const trades: Trade[] = input.journal.trades.map((trade) => {
    const shots = (trade.screenshots ?? [])
      .map((url) => relativeFor(url))
      .filter((url): url is string => url !== null);
    const next: Trade = { ...trade };
    if (shots.length) next.screenshots = shots;
    else delete next.screenshots;
    return next;
  });

  const strategies: Strategy[] = input.strategies.map((strategy) => ({
    ...strategy,
    profile: strategy.profile.map((row) => ({ ...row })),
    checklist: [...strategy.checklist],
    entry: [...strategy.entry],
    exit: [...strategy.exit],
    risk: [...strategy.risk],
    manage: [...strategy.manage],
    nogo: [...strategy.nogo],
    mind: [...strategy.mind],
    review: [...strategy.review],
    screenshots: strategy.screenshots.map((shot) => {
      if (!shot.url) return { url: '', caption: shot.caption };
      return { url: relativeFor(shot.url) ?? '', caption: shot.caption };
    }),
  }));

  const watchlist: WatchItem[] = input.watchlist.map((item) => {
    const shots = item.screenshots
      .map((url) => relativeFor(url))
      .filter((url): url is string => url !== null);
    return {
      ...item,
      triggers: item.triggers.map((trigger) => ({ ...trigger })),
      notes: item.notes.map((note) => ({ ...note })),
      screenshots: shots,
    };
  });

  const settings = normalizeSettingsValue(input.settings) ?? {
    theme: 'light' as const,
    currency: 'USD',
    watchlist: true,
    savedSymbols: [],
  };

  const journalDoc = {
    format: VAULT_JOURNAL_FORMAT,
    version: VAULT_JOURNAL_VERSION,
    exportedAt: iso,
    updatedAt: input.journal.updatedAt,
    trades,
  };

  const payloadFiles: Array<{ path: string; data: Uint8Array }> = [
    { path: 'journal.json', data: encodeJson(journalDoc) },
    { path: 'strategies.json', data: encodeJson(strategies) },
    { path: 'watchlist.json', data: encodeJson(watchlist) },
    { path: 'settings.json', data: encodeJson(settings) },
  ];
  for (const name of [...media.keys()].sort()) {
    payloadFiles.push({ path: `screenshots/${name}`, data: media.get(name) as Uint8Array });
  }

  const manifest: VaultManifest = {
    format: VAULT_ARCHIVE_FORMAT,
    version: VAULT_ARCHIVE_VERSION,
    exportedAt: iso,
    ...(input.appVersion ? { appVersion: input.appVersion } : {}),
    counts: {
      trades: trades.length,
      strategies: strategies.length,
      watchlist: watchlist.length,
      screenshots: media.size,
    },
    files: payloadFiles.map((file) => ({ path: file.path, bytes: file.data.length })),
  };

  const bytes = buildZip(
    [{ path: 'manifest.json', data: encodeJson(manifest) }, ...payloadFiles],
    exportedAt,
  );
  return { bytes, fileName: vaultArchiveFileName(exportedAt), manifest, missingMedia };
}

function decodeText(bytes: Uint8Array): string | null {
  try {
    return new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  } catch {
    return null;
  }
}

function parseJsonBytes(bytes: Uint8Array): { ok: true; value: unknown } | { ok: false } {
  const text = decodeText(bytes);
  if (text === null) return { ok: false };
  try {
    return { ok: true, value: JSON.parse(text) as unknown };
  } catch {
    return { ok: false };
  }
}

/**
 * Reads a vault archive (or a legacy journal folder) from an unzipped file
 * map. Returns a readable error instead of throwing.
 */
export function parseVaultArchive(input: Map<string, Uint8Array>): VaultParseResult {
  const entries: Array<{ path: string; bytes: Uint8Array }> = [];
  for (const [rawPath, bytes] of input) {
    const path = rawPath.replace(/\\/g, '/').replace(/^\.\//, '');
    if (!path || path.endsWith('/')) continue;
    if (path.startsWith('__MACOSX/') || path.endsWith('.DS_Store')) continue;
    const parts = path.split('/');
    if (path.startsWith('/') || /^[a-zA-Z]:/.test(path) || parts.includes('..')) {
      return { vault: null, error: 'That backup has an unsafe file path.' };
    }
    entries.push({ path: parts.filter((part) => part && part !== '.').join('/'), bytes });
  }
  if (!entries.length) return { vault: null, error: 'That backup is empty.' };

  const known = ['manifest.json', 'journal.json', 'strategies.json', 'watchlist.json', 'settings.json'];
  const hasRootKnown = entries.some((entry) => known.includes(entry.path));
  let root = '';
  if (!hasRootKnown) {
    const firstSegments = new Set(entries.map((entry) => entry.path.split('/')[0]));
    if (firstSegments.size === 1) {
      const only = [...firstSegments][0];
      if (entries.every((entry) => entry.path.includes('/'))) root = `${only}/`;
    }
  }
  const files = new Map<string, Uint8Array>();
  for (const entry of entries) {
    const path = root && entry.path.startsWith(root) ? entry.path.slice(root.length) : entry.path;
    if (!path) continue;
    files.set(path, entry.bytes);
  }

  const readJson = (
    name: string,
    limit: number,
  ): { present: boolean; value?: unknown; error?: string } => {
    const bytes = files.get(name);
    if (!bytes) return { present: false };
    if (bytes.length > limit) return { present: true, error: `${name} is too large to import.` };
    const parsed = parseJsonBytes(bytes);
    if (!parsed.ok) return { present: true, error: `${name} is not readable JSON.` };
    return { present: true, value: parsed.value };
  };

  let manifest: VaultManifest | null = null;
  const manifestRead = readJson('manifest.json', 2 * 1024 * 1024);
  if (manifestRead.error) return { vault: null, error: manifestRead.error };
  if (manifestRead.present) {
    const raw = manifestRead.value;
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
      return { vault: null, error: 'manifest.json is not a Vault Trade backup manifest.' };
    }
    const doc = raw as Record<string, unknown>;
    if (doc.format !== VAULT_ARCHIVE_FORMAT) {
      return { vault: null, error: 'This ZIP is not a Vault Trade backup.' };
    }
    if (typeof doc.version !== 'number' || doc.version !== VAULT_ARCHIVE_VERSION) {
      return {
        vault: null,
        error:
          typeof doc.version === 'number' && doc.version > VAULT_ARCHIVE_VERSION
            ? 'This backup was made by a newer version of Vault Trade Journal.'
            : 'This backup format version is not supported.',
      };
    }
    manifest = doc as unknown as VaultManifest;
  }

  const journalRead = readJson('journal.json', VAULT_LIMITS.journalJson);
  if (journalRead.error) return { vault: null, error: journalRead.error };
  let journal: JournalData = normalizeJournal({ trades: [], updatedAt: new Date().toISOString() });
  if (journalRead.present) {
    const raw = journalRead.value;
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
      return { vault: null, error: 'journal.json has no readable trades.' };
    }
    const doc = raw as Record<string, unknown>;
    const source = Array.isArray(doc.trades)
      ? doc.trades
      : doc.journal && typeof doc.journal === 'object'
        ? (doc.journal as Record<string, unknown>).trades
        : null;
    if (!Array.isArray(source)) return { vault: null, error: 'journal.json has no readable trades.' };
    const trades = source
      .map((trade) => normalizeTrade(trade as Trade))
      .filter((trade): trade is Trade => trade !== null);
    journal = normalizeJournal({
      trades,
      updatedAt: typeof doc.updatedAt === 'string' ? doc.updatedAt : new Date().toISOString(),
    });
  }

  const strategiesRead = readJson('strategies.json', VAULT_LIMITS.strategiesJson);
  if (strategiesRead.error) return { vault: null, error: strategiesRead.error };
  let strategies: Strategy[] | null = null;
  if (strategiesRead.present) {
    const raw = strategiesRead.value;
    const source = Array.isArray(raw)
      ? raw
      : raw && typeof raw === 'object' && Array.isArray((raw as Record<string, unknown>).strategies)
        ? ((raw as Record<string, unknown>).strategies as unknown[])
        : null;
    if (!source) return { vault: null, error: 'strategies.json is not readable.' };
    strategies = normalizeStrategies(source);
  }

  const watchlistRead = readJson('watchlist.json', VAULT_LIMITS.watchlistJson);
  if (watchlistRead.error) return { vault: null, error: watchlistRead.error };
  let watchlist: WatchItem[] | null = null;
  if (watchlistRead.present) {
    const raw = watchlistRead.value;
    const source = Array.isArray(raw)
      ? raw
      : raw && typeof raw === 'object'
        ? Array.isArray((raw as Record<string, unknown>).items)
          ? ((raw as Record<string, unknown>).items as unknown[])
          : Array.isArray((raw as Record<string, unknown>).watchlist)
            ? ((raw as Record<string, unknown>).watchlist as unknown[])
            : null
        : null;
    if (!source) return { vault: null, error: 'watchlist.json is not readable.' };
    watchlist = normalizeWatchlist(source);
  }

  if (!journalRead.present && !strategiesRead.present && !watchlistRead.present) {
    return {
      vault: null,
      error: 'This backup has no journal.json, strategies.json or watchlist.json.',
    };
  }

  const settingsRead = readJson('settings.json', VAULT_LIMITS.settingsJson);
  if (settingsRead.error) return { vault: null, error: settingsRead.error };
  const settings = settingsRead.present ? normalizeSettingsValue(settingsRead.value) : null;

  const media = new Map<string, Uint8Array>();
  let mediaTotal = 0;
  for (const [path, bytes] of files) {
    if (!path.startsWith('screenshots/')) continue;
    const name = path.slice('screenshots/'.length);
    if (!isSafeMediaName(name)) continue;
    if (!bytes.length || bytes.length > VAULT_LIMITS.mediaFile) continue;
    if (media.size >= VAULT_LIMITS.mediaCount) break;
    mediaTotal += bytes.length;
    if (mediaTotal > VAULT_LIMITS.mediaTotal) {
      return { vault: null, error: 'The screenshots in this backup are too large to import.' };
    }
    media.set(name, bytes);
  }

  return {
    vault: {
      journal,
      settings,
      strategies,
      watchlist,
      media,
      manifest,
      legacy: manifest === null,
    },
  };
}

/** Unzips and parses a vault backup. */
export async function readVaultZip(
  bytes: Uint8Array,
  inflateRaw?: InflateRaw,
): Promise<VaultParseResult> {
  let files: Map<string, Uint8Array>;
  try {
    files = await readZip(bytes, inflateRaw);
  } catch (error) {
    return { vault: null, error: error instanceof Error ? error.message : 'That ZIP could not be read.' };
  }
  return parseVaultArchive(files);
}

/** Turns a dropped folder payload into the same file map a ZIP produces. */
export function buildFolderFileMap(
  payload: VaultFolderPayload,
): { files: Map<string, Uint8Array>; error?: undefined } | { files: null; error: string } {
  if (!payload || typeof payload !== 'object') {
    return { files: null, error: 'The dropped folder could not be read.' };
  }
  const encoder = new TextEncoder();
  const files = new Map<string, Uint8Array>();
  const texts: Array<[string, string | null, number]> = [
    ['journal.json', payload.journalText ?? null, VAULT_LIMITS.journalJson],
    ['settings.json', payload.settingsText ?? null, VAULT_LIMITS.settingsJson],
    ['strategies.json', payload.strategiesText ?? null, VAULT_LIMITS.strategiesJson],
    ['watchlist.json', payload.watchlistText ?? null, VAULT_LIMITS.watchlistJson],
  ];
  for (const [name, text, limit] of texts) {
    if (text === null || text === undefined) continue;
    if (typeof text !== 'string') return { files: null, error: `The dropped folder has an unreadable ${name}.` };
    const bytes = encoder.encode(text);
    if (bytes.length > limit) return { files: null, error: `${name} is too large to import.` };
    files.set(name, bytes);
  }
  if (!files.has('journal.json') && !files.has('strategies.json') && !files.has('watchlist.json')) {
    return {
      files: null,
      error: 'That folder has no journal.json, strategies.json or watchlist.json at its root.',
    };
  }
  const media = Array.isArray(payload.media) ? payload.media : [];
  if (media.length > VAULT_LIMITS.mediaCount) {
    return { files: null, error: 'The dropped folder has too many screenshots.' };
  }
  let total = 0;
  for (const entry of media) {
    if (!entry || typeof entry !== 'object') continue;
    if (!isSafeMediaName(entry.name) || typeof entry.base64 !== 'string') continue;
    if (entry.base64.length > 12 * 1024 * 1024) continue;
    const bytes = base64ToBytes(entry.base64);
    if (!bytes || !bytes.length || bytes.length > VAULT_LIMITS.mediaFile) continue;
    total += bytes.length;
    if (total > VAULT_LIMITS.mediaTotal) {
      return { files: null, error: 'The screenshots in that folder are too large to import.' };
    }
    files.set(`screenshots/${entry.name}`, bytes);
  }
  return { files };
}

/**
 * Merges an imported vault into the local one. Rows already here always win
 * (matched by id); new rows are added and their screenshots are written by
 * `storeMedia`, which returns the local URL for the new copy.
 */
export function mergeVaultData(
  existing: { journal: JournalData; strategies: Strategy[]; watchlist: WatchItem[] },
  incoming: ParsedVault,
  storeMedia: VaultMediaWriter,
): VaultMergeResult {
  let screenshots = 0;
  let missingScreenshots = 0;
  const restored = new Map<string, string | null>();

  const restoreRef = (ref: string): string | null => {
    if (!ref) return null;
    if (ref.startsWith('data:')) return ref;
    const name = ref.startsWith('screenshots/') ? ref.slice('screenshots/'.length) : ref;
    if (!isSafeMediaName(name)) {
      missingScreenshots += 1;
      return null;
    }
    if (restored.has(name)) return restored.get(name) ?? null;
    const bytes = incoming.media.get(name);
    if (!bytes) {
      missingScreenshots += 1;
      restored.set(name, null);
      return null;
    }
    let url: string | null = null;
    try {
      url = storeMedia(name, bytes);
    } catch {
      url = null;
    }
    if (url) screenshots += 1;
    else missingScreenshots += 1;
    restored.set(name, url);
    return url;
  };

  const tradeIds = new Set(existing.journal.trades.map((trade) => trade.id));
  const trades: Trade[] = [...existing.journal.trades];
  let addedTrades = 0;
  let skippedTrades = 0;
  for (const trade of incoming.journal.trades) {
    if (tradeIds.has(trade.id)) {
      skippedTrades += 1;
      continue;
    }
    tradeIds.add(trade.id);
    const shots = (trade.screenshots ?? [])
      .map((url) => restoreRef(url))
      .filter((url): url is string => url !== null);
    const next: Trade = { ...trade };
    if (shots.length) next.screenshots = shots;
    else delete next.screenshots;
    trades.push(next);
    addedTrades += 1;
  }
  trades.sort((a, b) => (a.date === b.date ? 0 : a.date < b.date ? -1 : 1));

  const strategyIds = new Set(existing.strategies.map((strategy) => strategy.id));
  const strategies: Strategy[] = [...existing.strategies];
  let addedStrategies = 0;
  let skippedStrategies = 0;
  for (const strategy of incoming.strategies ?? []) {
    if (strategyIds.has(strategy.id)) {
      skippedStrategies += 1;
      continue;
    }
    strategyIds.add(strategy.id);
    strategies.push({
      ...strategy,
      screenshots: strategy.screenshots.map((shot) => {
        if (!shot.url) return { url: '', caption: shot.caption };
        return { url: restoreRef(shot.url) ?? '', caption: shot.caption };
      }),
    });
    addedStrategies += 1;
  }

  const watchIds = new Map(existing.watchlist.map((item, index) => [item.id, index]));
  const watchlist: WatchItem[] = [...existing.watchlist];
  let addedWatchlist = 0;
  let skippedWatchlist = 0;
  for (const item of incoming.watchlist ?? []) {
    const existingIndex = watchIds.get(item.id);
    if (existingIndex !== undefined) {
      // The local row keeps its fields, but a reminder that exists on only
      // one side (e.g. a time set on the phone) is filled in here too.
      const current = watchlist[existingIndex];
      const merged = mergeReminderFields(current, item);
      if (merged !== current) watchlist[existingIndex] = merged;
      skippedWatchlist += 1;
      continue;
    }
    watchIds.set(item.id, watchlist.length);
    const shots = item.screenshots
      .map((url) => restoreRef(url))
      .filter((url): url is string => url !== null);
    watchlist.push({ ...item, screenshots: shots });
    addedWatchlist += 1;
  }

  return {
    journal: {
      trades,
      updatedAt: addedTrades ? new Date().toISOString() : existing.journal.updatedAt,
    },
    strategies,
    watchlist,
    settings: incoming.settings,
    addedTrades,
    addedStrategies,
    addedWatchlist,
    skippedTrades,
    skippedStrategies,
    skippedWatchlist,
    screenshots,
    missingScreenshots,
  };
}

/** Builds the toast message for an import; ok is false when nothing was added. */
export function vaultImportMessage(
  merged: VaultMergeResult,
  settingsRestored: boolean,
): { ok: boolean; message: string } {
  const totalAdded = merged.addedTrades + merged.addedStrategies + merged.addedWatchlist;
  const totalSkipped = merged.skippedTrades + merged.skippedStrategies + merged.skippedWatchlist;
  const skippedText = [
    merged.skippedTrades ? plural(merged.skippedTrades, 'trade') : '',
    merged.skippedStrategies ? plural(merged.skippedStrategies, 'strategy', 'strategies') : '',
    merged.skippedWatchlist ? plural(merged.skippedWatchlist, 'stock') : '',
  ]
    .filter(Boolean)
    .join(', ');

  if (!totalAdded) {
    if (!totalSkipped) {
      return { ok: false, message: 'That backup has no readable data.' };
    }
    return {
      ok: false,
      message: `All ${skippedText} ${totalSkipped === 1 ? 'is' : 'are'} already in this vault.${
        settingsRestored ? ' Settings restored.' : ''
      }`,
    };
  }

  const addedText = [
    merged.addedTrades ? plural(merged.addedTrades, 'trade') : '',
    merged.addedStrategies ? plural(merged.addedStrategies, 'strategy', 'strategies') : '',
    merged.addedWatchlist ? plural(merged.addedWatchlist, 'stock') : '',
  ]
    .filter(Boolean)
    .join(', ');

  return {
    ok: true,
    message: `Imported ${addedText}${
      merged.screenshots ? ` with ${plural(merged.screenshots, 'screenshot')}` : ''
    }${totalSkipped ? ` · ${totalSkipped} duplicate${totalSkipped === 1 ? '' : 's'} skipped` : ''}${
      settingsRestored ? ' · settings restored' : ''
    }.`,
  };
}

/** True when a screenshot reference is a data URL (preview mode). */
export function isDataImageUrl(url: string): boolean {
  return DATA_URL_RE.test(url);
}
