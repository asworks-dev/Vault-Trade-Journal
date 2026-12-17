/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { VaultFolderPayload } from '../../shared/vaultTransfer';

const IMAGE_RE = /\.(png|jpe?g|webp)$/i;
const MAX_FILE_BYTES = 8 * 1024 * 1024;
const MAX_ZIP_BYTES = 512 * 1024 * 1024;
const MAX_FILES = 5000;

function readEntryFile(entry: FileSystemFileEntry): Promise<File | null> {
  return new Promise((resolve) => {
    entry.file(
      (file) => resolve(file),
      () => resolve(null),
    );
  });
}

async function readDirectory(
  entry: FileSystemDirectoryEntry,
  prefix: string,
  files: Map<string, File>,
): Promise<void> {
  if (files.size >= MAX_FILES) return;
  const reader = entry.createReader();
  for (;;) {
    const entries = await new Promise<FileSystemEntry[]>((resolve) => {
      reader.readEntries(
        (batch) => resolve(batch),
        () => resolve([]),
      );
    });
    if (!entries.length) break;
    for (const child of entries) {
      const relative = prefix ? `${prefix}/${child.name}` : child.name;
      if (child.isDirectory) {
        await readDirectory(child as FileSystemDirectoryEntry, relative, files);
      } else if (child.isFile) {
        const file = await readEntryFile(child as FileSystemFileEntry);
        if (file) files.set(relative, file);
      }
      if (files.size >= MAX_FILES) return;
    }
  }
}

export function fileToBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const result = String(reader.result ?? '');
      resolve(result.slice(result.indexOf(',') + 1));
    };
    reader.onerror = () => reject(reader.error ?? new Error('The file could not be read.'));
    reader.readAsDataURL(file);
  });
}

function findNamed(files: Map<string, File>, name: string): File | undefined {
  const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const nested = new RegExp(`^[^/]+/${escaped}$`);
  for (const [relative, file] of files) {
    if (relative === name || nested.test(relative)) return file;
  }
  return undefined;
}

/**
 * Reads an exported folder dropped onto the window: journal.json,
 * strategies.json, watchlist.json, settings.json and the screenshots/ images,
 * all without any native path access.
 */
export async function readDroppedVaultFolder(
  transfer: DataTransfer,
): Promise<VaultFolderPayload | null> {
  const items = Array.from(transfer.items ?? []);
  for (const item of items) {
    if (item.kind !== 'file') continue;
    const entry = item.webkitGetAsEntry();
    if (!entry?.isDirectory) continue;

    const files = new Map<string, File>();
    await readDirectory(entry as FileSystemDirectoryEntry, '', files);
    const journal = findNamed(files, 'journal.json');
    const strategies = findNamed(files, 'strategies.json');
    const watchlist = findNamed(files, 'watchlist.json');
    if (!journal && !strategies && !watchlist) continue;
    const settings = findNamed(files, 'settings.json');

    const media: VaultFolderPayload['media'] = [];
    for (const [relative, file] of files) {
      if (!/(^|\/)screenshots\//i.test(relative)) continue;
      if (!IMAGE_RE.test(relative) || file.size <= 0 || file.size > MAX_FILE_BYTES) continue;
      media.push({
        name: relative.slice(relative.lastIndexOf('/') + 1),
        base64: await fileToBase64(file),
      });
    }

    return {
      journalText: journal ? await journal.text() : null,
      settingsText: settings ? await settings.text() : null,
      strategiesText: strategies ? await strategies.text() : null,
      watchlistText: watchlist ? await watchlist.text() : null,
      media,
    };
  }
  return null;
}

/** Reads a dropped backup ZIP as base64 text, or null when no ZIP was dropped. */
export async function readDroppedZipBase64(transfer: DataTransfer): Promise<string | null> {
  let zip: File | null = null;
  for (const file of Array.from(transfer.files ?? [])) {
    if (file.name.toLowerCase().endsWith('.zip')) {
      zip = file;
      break;
    }
  }
  if (!zip) {
    for (const item of Array.from(transfer.items ?? [])) {
      if (item.kind !== 'file') continue;
      const file = item.getAsFile();
      if (file && file.name.toLowerCase().endsWith('.zip')) {
        zip = file;
        break;
      }
    }
  }
  if (!zip) return null;
  if (zip.size <= 0) throw new Error('That backup ZIP is empty.');
  if (zip.size > MAX_ZIP_BYTES) throw new Error('That backup ZIP is too large to import.');
  return fileToBase64(zip);
}
