/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */

/**
 * Minimal ZIP reader and writer shared by the Electron main process and the
 * browser preview.
 *
 * - Writing uses the STORE method (no compression). Images are already
 *   compressed, and the JSON documents are small.
 * - Reading accepts STORE and DEFLATE (method 8). The Electron main process
 *   passes `zlib.inflateRawSync`; the browser preview falls back to the
 *   built-in `DecompressionStream('deflate-raw')`.
 * - CRC32 is verified for every entry, and unsafe paths (absolute paths or
 *   `..` segments) are rejected before anything is returned.
 */
export interface ZipEntry {
  path: string;
  data: Uint8Array;
}

export const ZIP_LIMITS = {
  entries: 20_000,
  entryBytes: 512 * 1024 * 1024,
  totalBytes: 1024 * 1024 * 1024,
} as const;

export type InflateRaw = (data: Uint8Array) => Uint8Array | Promise<Uint8Array>;

const LOCAL_SIG = 0x04034b50;
const CENTRAL_SIG = 0x02014b50;
const EOCD_SIG = 0x06054b50;

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n += 1) {
    let c = n;
    for (let k = 0; k < 8; k += 1) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

export function crc32(bytes: Uint8Array): number {
  let crc = 0xffffffff;
  for (let i = 0; i < bytes.length; i += 1) {
    crc = CRC_TABLE[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

/** Forward-slash ZIP path with no leading slash and no `..` segment. */
export function safeZipPath(raw: string): string | null {
  if (typeof raw !== 'string') return null;
  let value = raw.replace(/\\/g, '/');
  if (!value || value.includes('\0')) return null;
  if (value.startsWith('/') || /^[a-zA-Z]:/.test(value)) return null;
  const parts: string[] = [];
  for (const part of value.split('/')) {
    if (!part || part === '.') continue;
    if (part === '..') return null;
    parts.push(part);
  }
  if (!parts.length) return null;
  return parts.join('/');
}

function dosDateTime(date: Date): { time: number; day: number } {
  const year = Math.max(1980, Math.min(2107, date.getFullYear()));
  const time =
    ((date.getHours() & 0x1f) << 11) |
    ((date.getMinutes() & 0x3f) << 5) |
    Math.floor(date.getSeconds() / 2);
  const day = ((year - 1980) << 9) | ((date.getMonth() + 1) << 5) | date.getDate();
  return { time, day };
}

/** Builds a ZIP archive. Paths are stored with forward slashes. */
export function buildZip(entries: ZipEntry[], at: Date = new Date()): Uint8Array {
  if (!Array.isArray(entries) || !entries.length) throw new Error('A ZIP archive needs at least one file.');
  if (entries.length > 65_000) throw new Error('Too many files for one ZIP archive.');
  const { time, day } = dosDateTime(at);
  const encoder = new TextEncoder();
  const seen = new Set<string>();

  interface Prepared {
    name: Uint8Array;
    data: Uint8Array;
    crc: number;
    offset: number;
  }
  const prepared: Prepared[] = [];
  let offset = 0;
  for (const entry of entries) {
    const path = safeZipPath(entry.path);
    if (!path || path.endsWith('/')) throw new Error(`Invalid ZIP path: ${entry.path}`);
    if (seen.has(path)) throw new Error(`Duplicate ZIP path: ${path}`);
    seen.add(path);
    if (!(entry.data instanceof Uint8Array)) throw new Error(`Missing ZIP data for ${path}.`);
    if (entry.data.length > 0xfffffffe) throw new Error(`File is too large for ZIP: ${path}`);
    const name = encoder.encode(path);
    if (name.length > 0xffff) throw new Error(`ZIP path is too long: ${path}`);
    const crc = crc32(entry.data);
    prepared.push({ name, data: entry.data, crc, offset });
    offset += 30 + name.length + entry.data.length;
    if (offset > 0xfffffffe) throw new Error('The archive is too large for ZIP.');
  }

  const centralSize = prepared.reduce((total, item) => total + 46 + item.name.length, 0);
  const total = offset + centralSize + 22;
  const out = new Uint8Array(total);
  const view = new DataView(out.buffer);
  const flags = 0x0800; // UTF-8 file names
  let cursor = 0;

  for (const item of prepared) {
    view.setUint32(cursor, LOCAL_SIG, true);
    view.setUint16(cursor + 4, 20, true);
    view.setUint16(cursor + 6, flags, true);
    view.setUint16(cursor + 8, 0, true); // STORE
    view.setUint16(cursor + 10, time, true);
    view.setUint16(cursor + 12, day, true);
    view.setUint32(cursor + 14, item.crc, true);
    view.setUint32(cursor + 18, item.data.length, true);
    view.setUint32(cursor + 22, item.data.length, true);
    view.setUint16(cursor + 26, item.name.length, true);
    view.setUint16(cursor + 28, 0, true);
    out.set(item.name, cursor + 30);
    out.set(item.data, cursor + 30 + item.name.length);
    cursor += 30 + item.name.length + item.data.length;
  }

  const centralStart = cursor;
  for (const item of prepared) {
    view.setUint32(cursor, CENTRAL_SIG, true);
    view.setUint16(cursor + 4, 20, true);
    view.setUint16(cursor + 6, 20, true);
    view.setUint16(cursor + 8, flags, true);
    view.setUint16(cursor + 10, 0, true);
    view.setUint16(cursor + 12, time, true);
    view.setUint16(cursor + 14, day, true);
    view.setUint32(cursor + 16, item.crc, true);
    view.setUint32(cursor + 20, item.data.length, true);
    view.setUint32(cursor + 24, item.data.length, true);
    view.setUint16(cursor + 28, item.name.length, true);
    view.setUint16(cursor + 30, 0, true);
    view.setUint16(cursor + 32, 0, true);
    view.setUint16(cursor + 34, 0, true);
    view.setUint16(cursor + 36, 0, true);
    view.setUint32(cursor + 38, 0, true);
    view.setUint32(cursor + 42, item.offset, true);
    out.set(item.name, cursor + 46);
    cursor += 46 + item.name.length;
  }

  view.setUint32(cursor, EOCD_SIG, true);
  view.setUint16(cursor + 4, 0, true);
  view.setUint16(cursor + 6, 0, true);
  view.setUint16(cursor + 8, prepared.length, true);
  view.setUint16(cursor + 10, prepared.length, true);
  view.setUint32(cursor + 12, centralSize, true);
  view.setUint32(cursor + 16, centralStart, true);
  view.setUint16(cursor + 20, 0, true);
  return out;
}

interface DecompressStreamLike {
  writable: { getWriter(): { write(chunk: Uint8Array): Promise<void>; close(): Promise<void> } };
  readable: { getReader(): { read(): Promise<{ done: boolean; value?: Uint8Array }> } };
}

async function browserInflateRaw(data: Uint8Array): Promise<Uint8Array> {
  const Stream = (
    globalThis as unknown as {
      DecompressionStream?: new (format: string) => DecompressStreamLike;
    }
  ).DecompressionStream;
  if (!Stream) throw new Error('This ZIP uses DEFLATE compression, which this runtime cannot read.');
  let stream: DecompressStreamLike;
  try {
    stream = new Stream('deflate-raw');
  } catch {
    throw new Error('This ZIP uses DEFLATE compression, which this runtime cannot read.');
  }
  const writer = stream.writable.getWriter();
  const reader = stream.readable.getReader();
  const writing = (async () => {
    await writer.write(data);
    await writer.close();
  })();
  const chunks: Uint8Array[] = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    if (value && value.length) {
      chunks.push(value);
      total += value.length;
      if (total > ZIP_LIMITS.entryBytes) throw new Error('A file in the ZIP archive is too large.');
    }
  }
  await writing;
  const out = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    out.set(chunk, offset);
    offset += chunk.length;
  }
  return out;
}

/**
 * Reads a ZIP archive into a map keyed by safe forward-slash path.
 * Throws an Error with a readable message when the archive is not valid.
 */
export async function readZip(
  input: Uint8Array,
  inflateRaw?: InflateRaw,
): Promise<Map<string, Uint8Array>> {
  if (!(input instanceof Uint8Array) || input.length < 22) {
    throw new Error('That file is not a ZIP archive.');
  }
  const view = new DataView(input.buffer, input.byteOffset, input.byteLength);
  const length = input.length;
  let eocd = -1;
  const stop = Math.max(0, length - 22 - 0xffff);
  for (let i = length - 22; i >= stop; i -= 1) {
    if (view.getUint32(i, true) === EOCD_SIG) {
      const commentLength = view.getUint16(i + 20, true);
      if (i + 22 + commentLength === length) {
        eocd = i;
        break;
      }
    }
  }
  if (eocd < 0) throw new Error('That file is not a ZIP archive (end record missing).');

  const totalEntries = view.getUint16(eocd + 10, true);
  const centralSize = view.getUint32(eocd + 12, true);
  const centralOffset = view.getUint32(eocd + 16, true);
  if (
    totalEntries === 0xffff ||
    centralOffset === 0xffffffff ||
    centralSize === 0xffffffff ||
    view.getUint16(eocd + 4, true) !== 0 ||
    view.getUint16(eocd + 6, true) !== 0
  ) {
    throw new Error('Multi-disk and ZIP64 archives are not supported.');
  }
  if (totalEntries > ZIP_LIMITS.entries) throw new Error('The ZIP archive has too many files.');
  if (!totalEntries) throw new Error('The ZIP archive is empty.');
  if (centralOffset + centralSize > eocd) throw new Error('The ZIP archive is damaged.');

  const decoder = new TextDecoder('utf-8');
  const inflate = inflateRaw ?? browserInflateRaw;
  const files = new Map<string, Uint8Array>();
  let totalBytes = 0;
  let cursor = centralOffset;

  for (let index = 0; index < totalEntries; index += 1) {
    if (cursor + 46 > eocd || view.getUint32(cursor, true) !== CENTRAL_SIG) {
      throw new Error('The ZIP archive is damaged (central directory).');
    }
    const flags = view.getUint16(cursor + 8, true);
    if (flags & 0x0001) throw new Error('Encrypted ZIP archives are not supported.');
    const method = view.getUint16(cursor + 10, true);
    const expectedCrc = view.getUint32(cursor + 16, true);
    const compressedSize = view.getUint32(cursor + 20, true);
    const uncompressedSize = view.getUint32(cursor + 24, true);
    const nameLength = view.getUint16(cursor + 28, true);
    const extraLength = view.getUint16(cursor + 30, true);
    const commentLength = view.getUint16(cursor + 32, true);
    const localOffset = view.getUint32(cursor + 42, true);
    if (compressedSize === 0xffffffff || uncompressedSize === 0xffffffff || localOffset === 0xffffffff) {
      throw new Error('ZIP64 archives are not supported.');
    }
    const nameStart = cursor + 46;
    if (nameStart + nameLength > eocd) throw new Error('The ZIP archive is damaged (file name).');
    const rawName = decoder.decode(input.subarray(nameStart, nameStart + nameLength));
    cursor = nameStart + nameLength + extraLength + commentLength;

    if (rawName.endsWith('/')) continue;
    const path = safeZipPath(rawName);
    if (!path) throw new Error(`The ZIP archive has an unsafe file path: ${rawName.slice(0, 80)}`);
    if (path.startsWith('__MACOSX/') || path.endsWith('.DS_Store')) continue;
    if (uncompressedSize > ZIP_LIMITS.entryBytes) {
      throw new Error(`A file in the ZIP archive is too large: ${path}`);
    }
    totalBytes += uncompressedSize;
    if (totalBytes > ZIP_LIMITS.totalBytes) throw new Error('The ZIP archive is too large to import.');

    if (localOffset + 30 > length || view.getUint32(localOffset, true) !== LOCAL_SIG) {
      throw new Error('The ZIP archive is damaged (local header).');
    }
    const localNameLength = view.getUint16(localOffset + 26, true);
    const localExtraLength = view.getUint16(localOffset + 28, true);
    const dataStart = localOffset + 30 + localNameLength + localExtraLength;
    if (dataStart + compressedSize > length) {
      throw new Error('The ZIP archive is damaged (file data).');
    }
    const raw = input.subarray(dataStart, dataStart + compressedSize);
    let data: Uint8Array;
    if (method === 0) {
      if (compressedSize !== uncompressedSize) throw new Error('The ZIP archive is damaged (size).');
      data = raw.slice();
    } else if (method === 8) {
      let inflated: Uint8Array;
      try {
        inflated = await inflate(raw);
      } catch (error) {
        if (error instanceof Error && /too large|DEFLATE/.test(error.message)) throw error;
        throw new Error('The ZIP archive is damaged (compressed data).');
      }
      if (inflated.length !== uncompressedSize) {
        throw new Error('The ZIP archive is damaged (size).');
      }
      data = inflated;
    } else {
      throw new Error(`Unsupported ZIP compression method ${method}.`);
    }
    if (crc32(data) !== expectedCrc) {
      throw new Error(`The ZIP archive is damaged (checksum): ${path}`);
    }
    files.set(path, data);
  }

  if (!files.size) throw new Error('The ZIP archive has no files.');
  return files;
}
