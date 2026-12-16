/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { FolderImportPayload } from '../../shared/types';

const IMAGE_RE = /\.(png|jpe?g|webp)$/i;
const MAX_FILE_BYTES = 8 * 1024 * 1024;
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

function toBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const result = String(reader.result ?? '');
      resolve(result.slice(result.indexOf(',') + 1));
    };
    reader.onerror = () => reject(reader.error ?? new Error('The screenshot could not be read.'));
    reader.readAsDataURL(file);
  });
}

/**
 * Reads a journal folder dropped onto the window: journal.json, settings.json
 * and the screenshots/ images, all without any native path access.
 */
export async function readDroppedJournalFolder(
  transfer: DataTransfer,
): Promise<FolderImportPayload | null> {
  const items = Array.from(transfer.items ?? []);
  for (const item of items) {
    if (item.kind !== 'file') continue;
    const entry = item.webkitGetAsEntry();
    if (!entry?.isDirectory) continue;

    const files = new Map<string, File>();
    await readDirectory(entry as FileSystemDirectoryEntry, '', files);
    const journal = files.get('journal.json');
    if (!journal) continue;

    const settings = files.get('settings.json');
    const media: FolderImportPayload['media'] = [];
    for (const [relative, file] of files) {
      if (!relative.toLowerCase().startsWith('screenshots/')) continue;
      if (!IMAGE_RE.test(relative) || file.size <= 0 || file.size > MAX_FILE_BYTES) continue;
      media.push({
        name: relative.slice(relative.lastIndexOf('/') + 1),
        base64: await toBase64(file),
      });
    }

    return {
      journalText: await journal.text(),
      settingsText: settings ? await settings.text() : null,
      media,
    };
  }
  return null;
}

/** Builds the same payload from a directory chosen with a webkitdirectory input. */
export async function payloadFromFiles(files: File[]): Promise<FolderImportPayload | null> {
  const relative = (file: File) =>
    (file as File & { webkitRelativePath?: string }).webkitRelativePath || file.name;
  const journal = files.find((file) => {
    const path = relative(file);
    return path === 'journal.json' || /^[^/]+\/journal\.json$/.test(path);
  });
  if (!journal) return null;
  const settings = files.find((file) => {
    const path = relative(file);
    return path === 'settings.json' || /^[^/]+\/settings\.json$/.test(path);
  });

  const media: FolderImportPayload['media'] = [];
  for (const file of files) {
    const path = relative(file);
    if (!/(^|\/)screenshots\//i.test(path) || !IMAGE_RE.test(path)) continue;
    if (file.size <= 0 || file.size > MAX_FILE_BYTES) continue;
    media.push({ name: path.slice(path.lastIndexOf('/') + 1), base64: await toBase64(file) });
  }

  return {
    journalText: await journal.text(),
    settingsText: settings ? await settings.text() : null,
    media,
  };
}
