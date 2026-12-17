/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { randomUUID } from 'node:crypto';
import { base64ToBytes } from '../shared/base64';
import {
  buildFolderFileMap,
  buildVaultArchive,
  emptyVaultResult,
  isSafeMediaName,
  mergeVaultData,
  parseVaultArchive,
  readVaultZip,
  VAULT_LIMITS,
  vaultImportMessage,
  type ParsedVault,
  type VaultFolderPayload,
  type VaultManifest,
  type VaultParseResult,
  type VaultTransferResult,
} from '../shared/vaultTransfer';
import { writePrivate } from './localFile';
import type { JournalStore } from './store';

/**
 * The desktop half of the vault backup. One ZIP holds every page:
 * journal.json, strategies.json, watchlist.json, settings.json, manifest.json
 * and the screenshots/ folder. Importing reads a ZIP (or a legacy exported
 * folder) and merges it into the local vault without overwriting local rows.
 */
const SCREENSHOT_URL_RE = /^vt-media:\/\/screenshots\/([a-f0-9-]+\.(?:png|jpg|webp))$/i;
const DATA_URL_RE = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/;

function inflateRaw(data: Uint8Array): Uint8Array {
  return new Uint8Array(zlib.inflateRawSync(data));
}

/** Writes the complete vault ZIP to `targetPath`. */
export function writeVaultZip(
  store: JournalStore,
  targetPath: string,
  appVersion?: string,
): { manifest: VaultManifest; missingMedia: number; fileName: string } {
  const resolveMedia = (url: string): { name: string; bytes: Uint8Array } | null => {
    const media = SCREENSHOT_URL_RE.exec(url);
    if (media) {
      const name = media[1];
      try {
        const target = path.join(store.screenshotsDir, name);
        const stat = fs.statSync(target);
        if (!stat.isFile() || stat.size <= 0 || stat.size > VAULT_LIMITS.mediaFile) return null;
        return { name, bytes: new Uint8Array(fs.readFileSync(target)) };
      } catch {
        return null;
      }
    }
    const data = DATA_URL_RE.exec(url);
    if (data) {
      const bytes = base64ToBytes(data[2]);
      if (!bytes || !bytes.length || bytes.length > VAULT_LIMITS.mediaFile) return null;
      const ext = data[1] === 'jpeg' ? 'jpg' : data[1];
      return { name: `${randomUUID()}.${ext}`, bytes };
    }
    return null;
  };

  const built = buildVaultArchive({
    journal: store.journal,
    settings: store.settings,
    strategies: store.strategies,
    watchlist: store.watchlist,
    resolveMedia,
    appVersion,
  });
  writePrivate(targetPath, Buffer.from(built.bytes));
  return { manifest: built.manifest, missingMedia: built.missingMedia, fileName: built.fileName };
}

export async function readVaultZipBytes(bytes: Uint8Array): Promise<VaultParseResult> {
  if (bytes.length > VAULT_LIMITS.zipBytes) {
    return { vault: null, error: 'That backup ZIP is too large to import.' };
  }
  return readVaultZip(bytes, inflateRaw);
}

export async function readVaultZipFile(filePath: string): Promise<VaultParseResult> {
  try {
    const stat = fs.statSync(filePath);
    if (!stat.isFile() || stat.size <= 0) return { vault: null, error: 'That file is empty.' };
    if (stat.size > VAULT_LIMITS.zipBytes) {
      return { vault: null, error: 'That backup ZIP is too large to import.' };
    }
    return readVaultZipBytes(new Uint8Array(fs.readFileSync(filePath)));
  } catch {
    return { vault: null, error: 'That backup file could not be read.' };
  }
}

/** Reads a legacy exported folder (journal.json, settings.json, screenshots/). */
export function readVaultFolder(folder: string): VaultParseResult {
  const files = new Map<string, Uint8Array>();
  const readText = (name: string, limit: number) => {
    try {
      const target = path.join(folder, name);
      if (!fs.existsSync(target)) return;
      const stat = fs.statSync(target);
      if (!stat.isFile() || stat.size <= 0 || stat.size > limit) return;
      files.set(name, new Uint8Array(fs.readFileSync(target)));
    } catch {
      /* A missing document is reported by the parser. */
    }
  };
  readText('journal.json', VAULT_LIMITS.journalJson);
  readText('settings.json', VAULT_LIMITS.settingsJson);
  readText('strategies.json', VAULT_LIMITS.strategiesJson);
  readText('watchlist.json', VAULT_LIMITS.watchlistJson);
  if (!files.has('journal.json') && !files.has('strategies.json') && !files.has('watchlist.json')) {
    return {
      vault: null,
      error: 'That folder is not a Vault Trade export — journal.json is missing.',
    };
  }
  try {
    const mediaDir = path.join(folder, 'screenshots');
    if (fs.existsSync(mediaDir)) {
      for (const name of fs.readdirSync(mediaDir).slice(0, VAULT_LIMITS.mediaCount)) {
        if (!isSafeMediaName(name)) continue;
        const target = path.join(mediaDir, name);
        const stat = fs.statSync(target);
        if (!stat.isFile() || stat.size <= 0 || stat.size > VAULT_LIMITS.mediaFile) continue;
        files.set(`screenshots/${name}`, new Uint8Array(fs.readFileSync(target)));
      }
    }
  } catch {
    /* Screenshots are best effort; the documents still import. */
  }
  return parseVaultArchive(files);
}

/** Validates a folder payload sent from the window and parses it. */
export function parseVaultFolderPayload(input: unknown): VaultParseResult {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return { vault: null, error: 'The dropped folder could not be read.' };
  }
  const raw = input as Record<string, unknown>;
  const text = (value: unknown, name: string): string | null | { error: string } => {
    if (value === null || value === undefined) return null;
    if (typeof value !== 'string') return { error: `The dropped folder has an unreadable ${name}.` };
    return value;
  };
  const journalText = text(raw.journalText, 'journal.json');
  const settingsText = text(raw.settingsText, 'settings.json');
  const strategiesText = text(raw.strategiesText, 'strategies.json');
  const watchlistText = text(raw.watchlistText, 'watchlist.json');
  for (const value of [journalText, settingsText, strategiesText, watchlistText]) {
    if (value && typeof value === 'object') return { vault: null, error: value.error };
  }
  if (!Array.isArray(raw.media) || raw.media.length > VAULT_LIMITS.mediaCount) {
    return { vault: null, error: 'The dropped folder has too many screenshots.' };
  }
  const media: VaultFolderPayload['media'] = [];
  for (const entry of raw.media) {
    if (!entry || typeof entry !== 'object') continue;
    const item = entry as Record<string, unknown>;
    if (typeof item.name !== 'string' || typeof item.base64 !== 'string') continue;
    if (item.base64.length > 12 * 1024 * 1024) continue;
    media.push({ name: item.name, base64: item.base64 });
  }
  const built = buildFolderFileMap({
    journalText: journalText as string | null,
    settingsText: settingsText as string | null,
    strategiesText: strategiesText as string | null,
    watchlistText: watchlistText as string | null,
    media,
  });
  if (!built.files) return { vault: null, error: built.error };
  return parseVaultArchive(built.files);
}

/**
 * Merges a parsed backup into the local vault. Local rows win; new rows are
 * added with their screenshots copied into the vault's screenshots folder.
 */
export function applyVaultImport(vault: ParsedVault, store: JournalStore): VaultTransferResult {
  const merged = mergeVaultData(
    { journal: store.journal, strategies: store.strategies, watchlist: store.watchlist },
    vault,
    (name, bytes) => {
      const ext = name.slice(name.lastIndexOf('.') + 1).toLowerCase();
      const safeExt = ext === 'jpeg' ? 'jpg' : ext;
      if (!['png', 'jpg', 'webp'].includes(safeExt)) return null;
      const target = `${randomUUID()}.${safeExt}`;
      fs.writeFileSync(path.join(store.screenshotsDir, target), bytes, { mode: 0o600 });
      return `vt-media://screenshots/${target}`;
    },
  );
  const settingsRestored = Boolean(merged.settings);
  const saved = store.saveVault({
    journal: merged.journal,
    strategies: merged.strategies,
    watchlist: merged.watchlist,
    settings: merged.settings ?? store.settings,
  });
  const { ok, message } = vaultImportMessage(merged, settingsRestored);
  return {
    ok,
    message,
    trades: merged.addedTrades,
    strategies: merged.addedStrategies,
    watchlist: merged.addedWatchlist,
    screenshots: merged.screenshots,
    skippedTrades: merged.skippedTrades,
    skippedStrategies: merged.skippedStrategies,
    skippedWatchlist: merged.skippedWatchlist,
    journal: saved.journal,
    settings: settingsRestored ? saved.settings : undefined,
    strategiesData: saved.strategies,
    watchlistData: saved.watchlist,
  };
}

/** A dropped ZIP arrives from the window as base64 text. */
export async function importVaultZipBase64(
  input: unknown,
  store: JournalStore,
): Promise<VaultTransferResult> {
  if (typeof input !== 'string' || !input.length) {
    return emptyVaultResult('The dropped ZIP could not be read.');
  }
  if (input.length > Math.ceil(VAULT_LIMITS.zipBytes / 3) * 4 + 8) {
    return emptyVaultResult('That backup ZIP is too large to import.');
  }
  const bytes = base64ToBytes(input);
  if (!bytes || !bytes.length) return emptyVaultResult('The dropped ZIP could not be read.');
  const parsed = await readVaultZipBytes(bytes);
  if (!parsed.vault) return emptyVaultResult(parsed.error);
  return applyVaultImport(parsed.vault, store);
}

/** A dropped exported folder arrives as text documents plus base64 media. */
export function importVaultFolderPayload(
  input: unknown,
  store: JournalStore,
): VaultTransferResult {
  const parsed = parseVaultFolderPayload(input);
  if (!parsed.vault) return emptyVaultResult(parsed.error);
  return applyVaultImport(parsed.vault, store);
}
