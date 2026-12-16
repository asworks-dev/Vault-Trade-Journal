/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import fs from 'node:fs';
import path from 'node:path';
import { randomUUID } from 'node:crypto';
import type { JournalBundleMedia } from '../shared/journalTransfer';

/**
 * The screenshot half of a journal export. Kept separate from the IPC layer so
 * the bytes that travel and the bytes that come back can be checked directly.
 */
export const SCREENSHOT_URL_RE = /^vt-media:\/\/screenshots\/[a-f0-9-]+\.(png|jpg|webp)$/i;
export const SCREENSHOT_DATA_RE = /^data:image\/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)$/;

export const SCREENSHOT_LIMIT = 8 * 1024 * 1024;

const MIME_BY_EXT: Record<string, JournalBundleMedia['mime']> = {
  png: 'image/png',
  jpg: 'image/jpeg',
  webp: 'image/webp',
};

const EXT_BY_MIME: Record<string, string> = {
  'image/png': 'png',
  'image/jpeg': 'jpg',
  'image/webp': 'webp',
};

/** Reads the image a trade points at, ready to travel inside the bundle. */
export function readScreenshotMedia(
  dir: string,
  url: string | undefined,
): JournalBundleMedia | null {
  if (!url || !SCREENSHOT_URL_RE.test(url)) return null;
  try {
    const name = path.basename(new URL(url).pathname);
    const target = path.join(dir, name);
    const stat = fs.statSync(target);
    if (stat.size <= 0 || stat.size > SCREENSHOT_LIMIT) return null;
    const mime = MIME_BY_EXT[name.slice(name.lastIndexOf('.') + 1).toLowerCase()];
    if (!mime) return null;
    return { url, mime, data: fs.readFileSync(target).toString('base64') };
  } catch {
    return null;
  }
}

/** Writes one base64 image into this machine's screenshot folder. */
export function writeScreenshotMedia(
  dir: string,
  mime: string,
  data: string,
): string | null {
  const ext = EXT_BY_MIME[mime];
  if (!ext) return null;
  try {
    const buffer = Buffer.from(data, 'base64');
    if (!buffer.length || buffer.length > SCREENSHOT_LIMIT) return null;
    const name = `${randomUUID()}.${ext}`;
    fs.writeFileSync(path.join(dir, name), buffer, { mode: 0o600 });
    return `vt-media://screenshots/${name}`;
  } catch {
    return null;
  }
}

/**
 * Puts an imported trade's screenshot back where it belongs: a real file in
 * this machine's folder when the bundle carried bytes, or the original URL
 * when it already belongs to this desk.
 */
export function restoreScreenshot(
  dir: string,
  url: string | undefined,
  media: Map<string, JournalBundleMedia>,
): string | undefined {
  if (!url) return undefined;
  if (url.startsWith('data:')) {
    const match = SCREENSHOT_DATA_RE.exec(url);
    if (!match) return undefined;
    return writeScreenshotMedia(dir, `image/${match[1]}`, match[2]) ?? undefined;
  }
  if (!url.startsWith('vt-media://')) return undefined;
  const entry = media.get(url);
  if (!entry) return undefined;
  return writeScreenshotMedia(dir, entry.mime, entry.data) ?? undefined;
}
