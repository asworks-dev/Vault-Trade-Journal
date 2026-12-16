/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import fs from 'node:fs';
import path from 'node:path';
import { randomUUID } from 'node:crypto';
import { isCurrencyCode } from '../shared/currencies';
import { normalizeJournal, normalizeTrade } from '../shared/defaults';
import { mergeJournalTrades, type JournalTransferResult } from '../shared/journalTransfer';
import { SCREENSHOT_URL_RE } from './journalMedia';
import { privateDir, writePrivate } from './localFile';
import type { JournalData, Settings, Trade } from '../shared/types';
import type { JournalStore } from './store';

/**
 * A journal travels as a folder, not a file:
 *
 *   Vault Trade Journal 2026-11-09/
 *     journal.json      every trade, with screenshots referenced relatively
 *     settings.json     theme and display currency
 *     screenshots/      the image files themselves
 *
 * Importing it restores every folder and screenshot, merges the trades without
 * overwriting anything already here, and applies the folder's preferences.
 */
export const JOURNAL_FOLDER_FORMAT = 'vault-trade.journal.folder';
export const JOURNAL_FOLDER_VERSION = 1;
const MEDIA_LIMIT = 8 * 1024 * 1024;
const MEDIA_COUNT_LIMIT = 5000;
const IMAGE_FILE_RE = /\.(png|jpe?g|webp)$/i;
const DATA_URL_RE = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/;

export interface ImportedFolder {
  journal: JournalData;
  settings: Settings | null;
  /** Screenshot files keyed by their file name inside the folder. */
  media: Map<string, Buffer>;
}

export interface ImportedPayload {
  journalText: string;
  settingsText: string | null;
  media: Array<{ name: string; base64: string }>;
}

function stamp(date = new Date()): string {
  const pad = (value: number) => String(value).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

/** A folder name that does not collide with an earlier export that day. */
export function journalFolderName(date = new Date()): string {
  return `Vault Trade Journal ${stamp(date)}`;
}

function uniqueFolder(parent: string, base: string): string {
  let candidate = path.join(parent, base);
  let index = 2;
  while (fs.existsSync(candidate)) {
    candidate = path.join(parent, `${base} (${index})`);
    index += 1;
  }
  return candidate;
}

function parseSettingsText(settingsText: string | null): Settings | null {
  if (!settingsText) return null;
  try {
    return safeSettings(JSON.parse(settingsText));
  } catch {
    return null;
  }
}

function safeSettings(input: unknown): Settings | null {
  if (!input || typeof input !== 'object') return null;
  const raw = input as Record<string, unknown>;
  if (raw.theme !== 'dark' && raw.theme !== 'light') return null;
  if (!isCurrencyCode(raw.currency)) return null;
  return { theme: raw.theme, currency: String(raw.currency).toUpperCase() };
}

/** Copies one attached image into the export folder and returns its relative path. */
function exportScreenshot(
  url: string,
  sourceDir: string,
  targetDir: string,
): string | null {
  const mediaMatch = SCREENSHOT_URL_RE.exec(url);
  if (mediaMatch) {
    const name = path.basename(new URL(url).pathname);
    try {
      const source = path.join(sourceDir, name);
      if (!fs.existsSync(source)) return null;
      const buffer = fs.readFileSync(source);
      if (!buffer.length || buffer.length > MEDIA_LIMIT) return null;
      fs.writeFileSync(path.join(targetDir, name), buffer, { mode: 0o600 });
      return `screenshots/${name}`;
    } catch {
      return null;
    }
  }

  const data = DATA_URL_RE.exec(url);
  if (!data) return null;
  const buffer = Buffer.from(data[2], 'base64');
  if (!buffer.length || buffer.length > MEDIA_LIMIT) return null;
  const ext = data[1] === 'jpeg' ? 'jpg' : data[1];
  const name = `${randomUUID()}.${ext}`;
  fs.writeFileSync(path.join(targetDir, name), buffer, { mode: 0o600 });
  return `screenshots/${name}`;
}

/**
 * Writes one complete folder. Screenshot URLs are rewritten to relative
 * `screenshots/<name>` paths so the folder is self-contained on any machine.
 */
export function writeJournalFolder(
  parentDir: string,
  journal: JournalData,
  settings: Settings,
  screenshotsDir: string,
): { folder: string; trades: number; screenshots: number } {
  const folder = uniqueFolder(parentDir, journalFolderName());
  privateDir(folder);
  const mediaDir = path.join(folder, 'screenshots');
  privateDir(mediaDir);

  const trades: Trade[] = [];
  const written = new Set<string>();
  for (const trade of journal.trades) {
    const relative: string[] = [];
    for (const url of trade.screenshots ?? []) {
      if (typeof url !== 'string' || !url) continue;
      const copied = exportScreenshot(url, screenshotsDir, mediaDir);
      if (!copied) continue;
      relative.push(copied);
      written.add(copied);
    }
    trades.push({ ...trade, screenshots: relative.length ? relative : undefined });
  }
  const screenshots = written.size;

  const document = {
    format: JOURNAL_FOLDER_FORMAT,
    version: JOURNAL_FOLDER_VERSION,
    exportedAt: new Date().toISOString(),
    updatedAt: journal.updatedAt,
    trades,
  };
  writePrivate(path.join(folder, 'journal.json'), JSON.stringify(document, null, 2));
  writePrivate(path.join(folder, 'settings.json'), JSON.stringify(settings, null, 2));

  return { folder, trades: trades.length, screenshots };
}

/** Reads journal.json and settings.json and gathers the screenshot files. */
function parseFolderFiles(
  journalText: string,
  settingsText: string | null,
  media: Map<string, Buffer>,
): ImportedFolder | null {
  let raw: unknown;
  try {
    raw = JSON.parse(journalText);
  } catch {
    return null;
  }
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const document = raw as Record<string, unknown>;

  // Accept this folder format, and the older single-file bundle shape.
  const source = Array.isArray(document.trades)
    ? document.trades
    : document.journal && typeof document.journal === 'object'
      ? (document.journal as Record<string, unknown>).trades
      : null;
  if (!Array.isArray(source)) return null;

  const trades = source
    .map((trade) => normalizeTrade(trade as Trade))
    .filter((trade): trade is Trade => trade !== null);
  const settings = parseSettingsText(settingsText);

  return {
    journal: normalizeJournal({
      trades,
      updatedAt:
        typeof document.updatedAt === 'string' ? document.updatedAt : new Date().toISOString(),
    }),
    settings,
    media,
  };
}

export function readJournalFolder(folder: string): ImportedFolder | null {
  const journalPath = path.join(folder, 'journal.json');
  const settingsPath = path.join(folder, 'settings.json');
  let journalText: string;
  try {
    if (!fs.existsSync(journalPath)) return null;
    const stat = fs.statSync(journalPath);
    if (stat.size <= 0 || stat.size > 32 * 1024 * 1024) return null;
    journalText = fs.readFileSync(journalPath, 'utf8');
  } catch {
    return null;
  }
  let settingsText: string | null = null;
  try {
    if (fs.existsSync(settingsPath)) settingsText = fs.readFileSync(settingsPath, 'utf8');
  } catch {
    settingsText = null;
  }

  const media = new Map<string, Buffer>();
  const mediaDir = path.join(folder, 'screenshots');
  try {
    if (fs.existsSync(mediaDir)) {
      const entries = fs.readdirSync(mediaDir).slice(0, MEDIA_COUNT_LIMIT);
      for (const name of entries) {
        if (!IMAGE_FILE_RE.test(name)) continue;
        const stat = fs.statSync(path.join(mediaDir, name));
        if (stat.size <= 0 || stat.size > MEDIA_LIMIT) continue;
        media.set(name, fs.readFileSync(path.join(mediaDir, name)));
      }
    }
  } catch {
    /* Screenshots are best effort; the trades still import. */
  }

  return parseFolderFiles(journalText, settingsText, media);
}

/** The same import, for a folder read in the window and sent over IPC. */
export function parseJournalFolderPayload(payload: ImportedPayload): ImportedFolder | null {
  const media = new Map<string, Buffer>();
  for (const entry of payload.media.slice(0, MEDIA_COUNT_LIMIT)) {
    if (typeof entry.name !== 'string' || !IMAGE_FILE_RE.test(entry.name)) continue;
    if (typeof entry.base64 !== 'string') continue;
    const buffer = Buffer.from(entry.base64, 'base64');
    if (!buffer.length || buffer.length > MEDIA_LIMIT) continue;
    media.set(path.basename(entry.name), buffer);
  }
  return parseFolderFiles(payload.journalText, payload.settingsText, media);
}

/**
 * Merges an imported folder into the local journal. Trades already here always
 * win; every imported screenshot is copied into the local folder and relinked.
 */
export function applyJournalImport(
  imported: ImportedFolder,
  store: JournalStore,
): JournalTransferResult {
  let copied = 0;
  // A trade already in this journal is skipped by the merge, so its screenshot
  // must not be copied in again; that would leave an orphaned file on disk.
  const existingIds = new Set(store.journal.trades.map((trade) => trade.id));
  const incoming = imported.journal.trades.map((trade) => {
    if (existingIds.has(trade.id)) return trade;
    const restored: string[] = [];
    for (const url of trade.screenshots ?? []) {
      if (typeof url !== 'string' || !url) continue;
      const name = path.basename(url.startsWith('data:') ? '' : url);
      const media = imported.media.get(name);
      if (!media) continue;
      const ext = path.extname(name).slice(1).toLowerCase();
      if (!['png', 'jpg', 'jpeg', 'webp'].includes(ext)) continue;
      const target = `${randomUUID()}.${ext === 'jpeg' ? 'jpg' : ext}`;
      try {
        fs.writeFileSync(path.join(store.screenshotsDir, target), media, { mode: 0o600 });
        restored.push(`vt-media://screenshots/${target}`);
        copied += 1;
      } catch {
        /* A missing image must not lose the trade itself. */
      }
    }
    return { ...trade, screenshots: restored.length ? restored : undefined };
  });

  const merged = mergeJournalTrades(store.journal.trades, incoming);
  const journal = store.saveJournal(merged.trades);
  const settings = imported.settings ? store.saveSettings(imported.settings) : undefined;

  if (!merged.added) {
    return {
      ok: false,
      trades: 0,
      screenshots: copied,
      skipped: merged.skipped,
      message:
        merged.skipped > 0
          ? `All ${merged.skipped} trade${merged.skipped === 1 ? ' is' : 's are'} already in this journal.`
          : 'That folder had no readable trades.',
      journal,
      settings,
    };
  }

  return {
    ok: true,
    trades: merged.added,
    screenshots: copied,
    skipped: merged.skipped,
    message: `Imported ${merged.added} trade${merged.added === 1 ? '' : 's'}${
      copied ? ` with ${copied} screenshot${copied === 1 ? '' : 's'}` : ''
    }${merged.skipped ? ` · ${merged.skipped} already here` : ''}${
      settings ? ' · settings restored' : ''
    }.`,
    journal,
    settings,
  };
}
