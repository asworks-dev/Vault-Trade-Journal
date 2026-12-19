/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/*
 * Small PDF 1.4 writer for the Vault Trade report sheets. Every page embeds
 * its own fonts (Roboto for prose, Roboto Mono for numbers) as Type0 /
 * CIDFontType2 TrueType fonts with real glyph widths and a ToUnicode map, so
 * viewers never substitute a system font and never guess at character codes.
 * Text is written as hex-encoded glyph ids. Shapes, JPEG images and layout
 * coordinates are unchanged; coordinates are top-down in points and converted
 * to PDF's bottom-up space.
 */
import { ROBOTO_BOLD, ROBOTO_MONO_BOLD, ROBOTO_MONO_REGULAR, ROBOTO_REGULAR } from './fontData';

export type PdfFont = 'regular' | 'bold' | 'mono' | 'monoBold';
export type PdfAlign = 'left' | 'right' | 'center';

export interface PdfImage {
  /** JPEG bytes (DCTDecode). */
  data: Uint8Array;
  width: number;
  height: number;
}

export interface TextStyle {
  font?: PdfFont;
  size?: number;
  color?: string;
  lineHeight?: number;
  tracking?: number;
  align?: PdfAlign;
}

interface PdfPage {
  width: number;
  height: number;
  ops: string[];
}

const FONT_RES: Record<PdfFont, string> = {
  regular: 'F1',
  bold: 'F2',
  mono: 'F3',
  monoBold: 'F4',
};

const FONT_SOURCES: Record<PdfFont, { name: string; base64: string }> = {
  regular: { name: 'Roboto-Regular', base64: ROBOTO_REGULAR },
  bold: { name: 'Roboto-Bold', base64: ROBOTO_BOLD },
  mono: { name: 'RobotoMono-Regular', base64: ROBOTO_MONO_REGULAR },
  monoBold: { name: 'RobotoMono-Bold', base64: ROBOTO_MONO_BOLD },
};

interface EmbeddedFont {
  /** PDF BaseFont name. */
  name: string;
  /** The complete TrueType file, embedded unchanged as FontFile2. */
  bytes: Uint8Array;
  bbox: [number, number, number, number];
  ascent: number;
  descent: number;
  capHeight: number;
  /** Advance width per glyph id, in thousandths of an em. */
  widths: number[];
  defaultWidth: number;
  /** Unicode code point → glyph id. */
  cmap: Map<number, number>;
  /** Glyph id → Unicode text, for copy and search in viewers. */
  toUnicode: Array<[number, string]>;
}

function base64Bytes(base64: string): Uint8Array {
  const binary = atob(base64);
  const out = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) out[index] = binary.charCodeAt(index);
  return out;
}

function parseCmap(dv: DataView, offset: number): Map<number, number> {
  const map = new Map<number, number>();
  const format = dv.getUint16(offset);
  if (format === 12) {
    const groups = dv.getUint32(offset + 12);
    for (let group = 0; group < groups; group += 1) {
      const go = offset + 16 + group * 12;
      const start = dv.getUint32(go);
      const end = dv.getUint32(go + 4);
      const startGlyph = dv.getUint32(go + 8);
      for (let cp = start; cp <= end; cp += 1) {
        const gid = startGlyph + (cp - start);
        if (gid) map.set(cp, gid);
      }
    }
    return map;
  }
  const segX2 = dv.getUint16(offset + 6);
  const segments = segX2 / 2;
  const endO = offset + 14;
  const startO = endO + segX2 + 2;
  const deltaO = startO + segX2;
  const rangeO = deltaO + segX2;
  for (let seg = 0; seg < segments; seg += 1) {
    const end = dv.getUint16(endO + seg * 2);
    const start = dv.getUint16(startO + seg * 2);
    if (start === 0xffff) continue;
    const delta = dv.getInt16(deltaO + seg * 2);
    const range = dv.getUint16(rangeO + seg * 2);
    for (let cp = start; cp <= end; cp += 1) {
      let gid: number;
      if (range === 0) {
        gid = (cp + delta) & 0xffff;
      } else {
        const gi = rangeO + seg * 2 + range + (cp - start) * 2;
        if (gi + 2 > dv.byteLength) continue;
        gid = dv.getUint16(gi);
        if (gid) gid = (gid + delta) & 0xffff;
      }
      if (gid) map.set(cp, gid);
    }
  }
  return map;
}

function parseTtf(bytes: Uint8Array, name: string): EmbeddedFont {
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const numTables = dv.getUint16(4);
  const tables = new Map<string, { offset: number; length: number }>();
  for (let index = 0; index < numTables; index += 1) {
    const o = 12 + index * 16;
    const tag = String.fromCharCode(bytes[o], bytes[o + 1], bytes[o + 2], bytes[o + 3]);
    tables.set(tag, { offset: dv.getUint32(o + 8), length: dv.getUint32(o + 12) });
  }
  const tableOffset = (tag: string): number => {
    const entry = tables.get(tag);
    if (!entry) throw new Error(`The embedded PDF font ${name} has no ${tag} table.`);
    return entry.offset;
  };

  const head = tableOffset('head');
  const unitsPerEm = dv.getUint16(head + 18);
  const scale = (value: number): number => Math.round((value * 1000) / unitsPerEm);
  const bbox: [number, number, number, number] = [
    scale(dv.getInt16(head + 36)),
    scale(dv.getInt16(head + 38)),
    scale(dv.getInt16(head + 40)),
    scale(dv.getInt16(head + 42)),
  ];

  const hhea = tableOffset('hhea');
  const ascent = scale(dv.getInt16(hhea + 4));
  const descent = scale(dv.getInt16(hhea + 6));
  const numberOfHMetrics = dv.getUint16(hhea + 34);
  const numGlyphs = dv.getUint16(tableOffset('maxp') + 4);

  const os2 = tables.get('OS/2')?.offset;
  let capHeight = Math.round(ascent * 0.72);
  if (os2 !== undefined && dv.getUint16(os2) >= 2) {
    const reported = dv.getInt16(os2 + 88);
    if (reported > 0) capHeight = scale(reported);
  }

  const hmtx = tableOffset('hmtx');
  const widths: number[] = [];
  let lastAdvance = 0;
  for (let gid = 0; gid < numGlyphs; gid += 1) {
    if (gid < numberOfHMetrics) {
      lastAdvance = dv.getUint16(hmtx + gid * 4);
    }
    widths.push(scale(lastAdvance));
  }

  const cmapBase = tableOffset('cmap');
  const cmapCount = dv.getUint16(cmapBase + 2);
  let bestCmap: { offset: number; score: number } | null = null;
  for (let index = 0; index < cmapCount; index += 1) {
    const record = cmapBase + 4 + index * 8;
    const platform = dv.getUint16(record);
    const encoding = dv.getUint16(record + 2);
    const offset = cmapBase + dv.getUint32(record + 4);
    const format = dv.getUint16(offset);
    let score = 0;
    if (format === 12) score = platform === 3 ? 5 : platform === 0 ? 4 : 0;
    else if (format === 4) score = platform === 3 && encoding === 1 ? 3 : platform === 0 ? 2 : 0;
    if (score && (!bestCmap || score > bestCmap.score)) bestCmap = { offset, score };
  }
  if (!bestCmap) throw new Error(`The embedded PDF font ${name} has no Unicode character map.`);
  const cmap = parseCmap(dv, bestCmap.offset);

  const toUnicode: Array<[number, string]> = [];
  const seen = new Set<number>();
  const entries = [...cmap.entries()].sort((a, b) => a[0] - b[0]);
  for (const [cp, gid] of entries) {
    if (seen.has(gid) || gid >= widths.length || cp < 0x20 || cp === 0x7f) continue;
    seen.add(gid);
    toUnicode.push([gid, String.fromCodePoint(cp)]);
  }
  toUnicode.sort((a, b) => a[0] - b[0]);

  return {
    name,
    bytes,
    bbox,
    ascent,
    descent,
    capHeight,
    widths,
    defaultWidth: widths[cmap.get(0x20) ?? 0] ?? 600,
    cmap,
    toUnicode,
  };
}

const fontCache = new Map<PdfFont, EmbeddedFont>();

function embedded(font: PdfFont): EmbeddedFont {
  const cached = fontCache.get(font);
  if (cached) return cached;
  const source = FONT_SOURCES[font];
  const parsed = parseTtf(base64Bytes(source.base64), source.name);
  fontCache.set(font, parsed);
  return parsed;
}

/** Spaces that always print as a plain space so wrapping stays predictable. */
const SPACE_CHARS = new Set([
  '\t',
  '\u00a0',
  '\u1680',
  '\u2000',
  '\u2001',
  '\u2002',
  '\u2003',
  '\u2004',
  '\u2005',
  '\u2006',
  '\u2007',
  '\u2008',
  '\u2009',
  '\u200a',
  '\u202f',
  '\u205f',
  '\u3000',
]);

/** Control, zero-width and variation-selector characters that are not printed. */
const DROP_CHARS = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f\u00ad\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff\ufe00-\ufe0f]/;

/** Symbols without a glyph in the embedded fonts, mapped to readable text. */
const SYMBOL_TEXT: Record<string, string> = {
  '→': '->',
  '⟶': '->',
  '➜': '->',
  '←': '<-',
  '⟵': '<-',
  '↔': '<->',
  '⇒': '=>',
  '⇔': '<=>',
  '⇐': '<=',
  '↑': '^',
  '↓': 'v',
  '✓': '[ok]',
  '✔': '[ok]',
  '✅': '[ok]',
  '☑': '[x]',
  '☐': '[ ]',
  '●': '•',
  '◆': '•',
  '◇': '•',
  '▪': '•',
  '▫': '•',
  '■': '•',
  '★': '*',
  '☆': '*',
  '▲': '^',
  '▼': 'v',
  '▸': '>',
  '▾': 'v',
  '►': '>',
  '◄': '<',
  '⚠': '[!]',
  'ℹ': 'i',
  '−': '-',
  '‑': '-',
  '‒': '-',
  '―': '—',
  '⁄': '/',
  '∕': '/',
  '✕': 'x',
  '✗': 'x',
  '✘': 'x',
};

function isEmojiLike(cp: number): boolean {
  return (
    (cp >= 0x1f000 && cp <= 0x1faff) ||
    (cp >= 0x1f1e6 && cp <= 0x1f1ff) ||
    (cp >= 0x2600 && cp <= 0x27bf) ||
    (cp >= 0x2b00 && cp <= 0x2bff) ||
    cp === 0x20e3
  );
}

/**
 * Turns text into the glyph ids of one embedded font. Characters the font
 * knows are used directly; anything else is mapped to readable text, then
 * tried as a Unicode decomposition (fullwidth %, ligatures, accented bases),
 * then dropped when it is an emoji and finally shown as "?".
 */
function glyphsOf(font: EmbeddedFont, str: string): number[] {
  const gids: number[] = [];
  const question = font.cmap.get(0x3f) ?? 0;

  const pushChar = (raw: string): void => {
    const ch = SPACE_CHARS.has(raw) ? ' ' : raw;
    if (DROP_CHARS.test(ch)) return;
    const cp = ch.codePointAt(0) ?? 0;
    const direct = font.cmap.get(cp);
    if (direct !== undefined) {
      gids.push(direct);
      return;
    }
    const mapped = SYMBOL_TEXT[ch];
    if (mapped !== undefined) {
      for (const part of mapped) gids.push(font.cmap.get(part.codePointAt(0) ?? 0x3f) ?? question);
      return;
    }
    const decomposition = ch.normalize('NFKD');
    if (decomposition !== ch) {
      const attempt: number[] = [];
      let ok = true;
      for (const part of decomposition) {
        if (/[\u0300-\u036f]/.test(part) || DROP_CHARS.test(part)) continue;
        const partCh = SPACE_CHARS.has(part) ? ' ' : part;
        const gid = font.cmap.get(partCh.codePointAt(0) ?? 0);
        if (gid === undefined) {
          ok = false;
          break;
        }
        attempt.push(gid);
      }
      if (ok && attempt.length) {
        gids.push(...attempt);
        return;
      }
    }
    if (isEmojiLike(cp)) return;
    gids.push(question);
  };

  for (const ch of str) pushChar(ch);
  return gids;
}

/** Hex string of two-byte glyph ids, e.g. `<00250041>`. */
function hexGids(gids: number[]): string {
  let out = '<';
  for (const gid of gids) out += (gid & 0xffff).toString(16).padStart(4, '0');
  return `${out}>`;
}

/** UTF-16BE hex string with BOM for PDF metadata text strings. */
function infoText(str: string): string {
  let out = '<FEFF';
  for (let index = 0; index < str.length; index += 1) {
    out += str.charCodeAt(index).toString(16).padStart(4, '0').toUpperCase();
  }
  return `${out}>`;
}

export function pdfTextWidth(str: string, font: PdfFont, size: number, tracking = 0): number {
  const def = embedded(font);
  const gids = glyphsOf(def, str);
  let units = 0;
  for (const gid of gids) units += def.widths[gid] ?? def.defaultWidth;
  return (units / 1000) * size + Math.max(0, gids.length - 1) * tracking;
}

interface Rgb {
  r: number;
  g: number;
  b: number;
}

const colorCache = new Map<string, Rgb>();

export function rgb(hex: string): Rgb {
  const cached = colorCache.get(hex);
  if (cached) return cached;
  let clean = hex.replace('#', '').trim();
  if (clean.length === 3) clean = clean.split('').map((c) => c + c).join('');
  const value = Number.parseInt(clean, 16);
  const parsed: Rgb = Number.isFinite(value)
    ? { r: ((value >> 16) & 255) / 255, g: ((value >> 8) & 255) / 255, b: (value & 255) / 255 }
    : { r: 0, g: 0, b: 0 };
  colorCache.set(hex, parsed);
  return parsed;
}

function fillOp(color: string): string {
  const c = rgb(color);
  return `${c.r.toFixed(3)} ${c.g.toFixed(3)} ${c.b.toFixed(3)} rg`;
}

function strokeOp(color: string): string {
  const c = rgb(color);
  return `${c.r.toFixed(3)} ${c.g.toFixed(3)} ${c.b.toFixed(3)} RG`;
}

function num(value: number): string {
  return (Math.round(value * 100) / 100).toString();
}

export interface ShapeStyle {
  fill?: string;
  stroke?: string;
  lineWidth?: number;
}

export interface Point {
  x: number;
  y: number;
}

/** Wraps text to a pixel/pt width using the real glyph widths of the font. */
export function wrapPdfText(str: string, font: PdfFont, size: number, maxWidth: number): string[] {
  const lines: string[] = [];
  const paragraphs = str.replace(/\r/g, '').split('\n');
  for (const paragraph of paragraphs) {
    const words = paragraph.split(/\s+/).filter(Boolean);
    if (!words.length) {
      lines.push('');
      continue;
    }
    let line = '';
    for (const word of words) {
      const attempt = line ? `${line} ${word}` : word;
      if (pdfTextWidth(attempt, font, size) <= maxWidth) {
        line = attempt;
        continue;
      }
      if (line) {
        lines.push(line);
        line = '';
      }
      if (pdfTextWidth(word, font, size) <= maxWidth) {
        line = word;
        continue;
      }
      // A single word wider than the column is split by characters.
      let chunk = '';
      for (const ch of word) {
        if (chunk && pdfTextWidth(chunk + ch, font, size) > maxWidth) {
          lines.push(chunk);
          chunk = ch;
        } else {
          chunk += ch;
        }
      }
      line = chunk;
    }
    if (line) lines.push(line);
  }
  return lines;
}

export class PdfDoc {
  readonly pageWidth: number;
  readonly pageHeight: number;
  private readonly title: string;
  private readonly pages: PdfPage[] = [];
  private readonly images: Array<{ name: string; image: PdfImage }> = [];
  private readonly imageNames = new Map<PdfImage, string>();
  private current: PdfPage;

  constructor(options: { width: number; height: number; title: string }) {
    this.pageWidth = options.width;
    this.pageHeight = options.height;
    this.title = options.title;
    this.current = { width: options.width, height: options.height, ops: [] };
    this.pages.push(this.current);
  }

  get pageCount(): number {
    return this.pages.length;
  }

  /** Starts a new page and makes it the drawing target. */
  addPage(): void {
    this.current = { width: this.pageWidth, height: this.pageHeight, ops: [] };
    this.pages.push(this.current);
  }

  private emit(op: string): void {
    this.current.ops.push(op);
  }

  private pdfY(topDownY: number): number {
    return this.current.height - topDownY;
  }

  /** Draws one line of text. `y` is the top of the line box. */
  text(x: number, y: number, str: string, style: TextStyle = {}): number {
    const font = style.font ?? 'regular';
    const size = style.size ?? 10;
    const color = style.color ?? '#0f172a';
    const tracking = style.tracking ?? 0;
    const align = style.align ?? 'left';
    const clean = str.replace(/[\r\n]+/g, ' ');
    const width = pdfTextWidth(clean, font, size, tracking);
    const startX = align === 'right' ? x - width : align === 'center' ? x - width / 2 : x;
    // Baseline sits 80% down the line box, which matches the fonts' cap height.
    const baseline = this.pdfY(y + size * 0.8);
    const gids = glyphsOf(embedded(font), clean);
    // Tc is text state that survives BT/ET, so it is always set (0 Tc clears it)
    // or a tracked eyebrow would stretch every line drawn after it.
    const spacing = `${num(tracking)} Tc`;
    this.emit(
      `BT /${FONT_RES[font]} ${num(size)} Tf ${fillOp(color)} ${spacing} 1 0 0 1 ${num(startX)} ${num(
        baseline,
      )} Tm ${hexGids(gids)} Tj ET`,
    );
    return width;
  }

  measure(str: string, font: PdfFont, size: number, tracking = 0): number {
    return pdfTextWidth(str, font, size, tracking);
  }

  /** Height a wrapped paragraph will take. */
  paragraphHeight(str: string, width: number, style: TextStyle = {}): number {
    const font = style.font ?? 'regular';
    const size = style.size ?? 10;
    const lineHeight = style.lineHeight ?? size * 1.45;
    const lines = wrapPdfText(str, font, size, width);
    return lines.length * lineHeight;
  }

  /** Draws a wrapped paragraph and returns the y position below its last line. */
  paragraph(x: number, y: number, width: number, str: string, style: TextStyle = {}): number {
    const font = style.font ?? 'regular';
    const size = style.size ?? 10;
    const lineHeight = style.lineHeight ?? size * 1.45;
    const lines = wrapPdfText(str, font, size, width);
    const align = style.align ?? 'left';
    const anchor = align === 'right' ? x + width : align === 'center' ? x + width / 2 : x;
    lines.forEach((line, index) => {
      if (line) {
        this.text(anchor, y + index * lineHeight, line, { ...style, align });
      }
    });
    return y + lines.length * lineHeight;
  }

  private pathRoundRect(x: number, y: number, w: number, h: number, radius: number): void {
    const r = Math.max(0, Math.min(radius, w / 2, h / 2));
    const k = r * 0.5523;
    const bottom = this.pdfY(y + h);
    const top = this.pdfY(y);
    if (!r) {
      this.emit(`${num(x)} ${num(bottom)} ${num(w)} ${num(h)} re`);
      return;
    }
    this.emit(
      [
        `${num(x + r)} ${num(bottom)} m`,
        `${num(x + w - r)} ${num(bottom)} l`,
        `${num(x + w - r + k)} ${num(bottom)} ${num(x + w)} ${num(bottom + r - k)} ${num(x + w)} ${num(bottom + r)} c`,
        `${num(x + w)} ${num(top - r)} l`,
        `${num(x + w)} ${num(top - r + k)} ${num(x + w - r + k)} ${num(top)} ${num(x + w - r)} ${num(top)} c`,
        `${num(x + r)} ${num(top)} l`,
        `${num(x + r - k)} ${num(top)} ${num(x)} ${num(top - r + k)} ${num(x)} ${num(top - r)} c`,
        `${num(x)} ${num(bottom + r)} l`,
        `${num(x)} ${num(bottom + r - k)} ${num(x + r - k)} ${num(bottom)} ${num(x + r)} ${num(bottom)} c`,
        'h',
      ].join(' '),
    );
  }

  private paint(style: ShapeStyle, close: boolean): void {
    const hasFill = Boolean(style.fill);
    const hasStroke = Boolean(style.stroke);
    if (!hasFill && !hasStroke) return;
    if (hasFill) this.emit(fillOp(style.fill!));
    if (hasStroke) {
      this.emit(`${num(style.lineWidth ?? 1)} w ${strokeOp(style.stroke!)}`);
    }
    if (close) this.emit('h');
    this.emit(hasFill && hasStroke ? 'B' : hasFill ? 'f' : 'S');
  }

  rect(x: number, y: number, w: number, h: number, style: ShapeStyle & { radius?: number } = {}): void {
    const radius = style.radius ?? 0;
    if (radius > 0) {
      this.emit('q');
      this.pathRoundRect(x, y, w, h, radius);
      this.paint(style, true);
      this.emit('Q');
      return;
    }
    this.emit('q');
    this.pathRoundRect(x, y, w, h, 0);
    this.paint(style, true);
    this.emit('Q');
  }

  line(
    x1: number,
    y1: number,
    x2: number,
    y2: number,
    options: { color?: string; width?: number } = {},
  ): void {
    const color = options.color ?? '#e2e8f0';
    this.emit(
      `q ${num(options.width ?? 1)} w ${strokeOp(color)} ${num(x1)} ${num(this.pdfY(y1))} m ${num(x2)} ${num(
        this.pdfY(y2),
      )} l S Q`,
    );
  }

  polygon(points: Point[], style: ShapeStyle = {}): void {
    if (!points.length) return;
    this.emit('q');
    points.forEach((point, index) => {
      this.emit(`${num(point.x)} ${num(this.pdfY(point.y))} ${index === 0 ? 'm' : 'l'}`);
    });
    this.paint(style, true);
    this.emit('Q');
  }

  polyline(points: Point[], style: { color?: string; width?: number } = {}): void {
    if (points.length < 2) return;
    this.emit('q');
    points.forEach((point, index) => {
      this.emit(`${num(point.x)} ${num(this.pdfY(point.y))} ${index === 0 ? 'm' : 'l'}`);
    });
    this.emit(
      `${num(style.width ?? 1)} w ${strokeOp(style.color ?? '#0f172a')} 1 J 1 j S Q`,
    );
  }

  circle(cx: number, cy: number, radius: number, style: ShapeStyle = {}): void {
    const k = radius * 0.5523;
    const y = this.pdfY(cy);
    this.emit('q');
    this.emit(
      [
        `${num(cx + radius)} ${num(y)} m`,
        `${num(cx + radius)} ${num(y + k)} ${num(cx + k)} ${num(y + radius)} ${num(cx)} ${num(y + radius)} c`,
        `${num(cx - k)} ${num(y + radius)} ${num(cx - radius)} ${num(y + k)} ${num(cx - radius)} ${num(y)} c`,
        `${num(cx - radius)} ${num(y - k)} ${num(cx - k)} ${num(y - radius)} ${num(cx)} ${num(y - radius)} c`,
        `${num(cx + k)} ${num(y - radius)} ${num(cx + radius)} ${num(y - k)} ${num(cx + radius)} ${num(y)} c`,
      ].join(' '),
    );
    this.paint(style, true);
    this.emit('Q');
  }

  /**
   * Strokes an arc around (cx, cy). Angles are degrees clockwise from 12
   * o'clock (0 = top, 90 = right, 180 = bottom, 270 = left).
   */
  arc(
    cx: number,
    cy: number,
    radius: number,
    startDeg: number,
    endDeg: number,
    options: { color?: string; width?: number; cap?: 'butt' | 'round' } = {},
  ): void {
    const sweep = endDeg - startDeg;
    if (Math.abs(sweep) < 0.01) return;
    const steps = Math.max(1, Math.ceil(Math.abs(sweep) / 90));
    const delta = (sweep * Math.PI) / 180 / steps;
    const start = (startDeg * Math.PI) / 180;
    const point = (angle: number): Point => ({
      x: cx + radius * Math.sin(angle),
      y: cy - radius * Math.cos(angle),
    });
    this.emit('q');
    this.emit(
      `${num(options.width ?? 2)} w ${strokeOp(options.color ?? '#0f172a')} ${
        options.cap === 'round' ? '1 J' : '0 J'
      }`,
    );
    const first = point(start);
    this.emit(`${num(first.x)} ${num(this.pdfY(first.y))} m`);
    for (let step = 0; step < steps; step += 1) {
      const a1 = start + step * delta;
      const a2 = a1 + delta;
      const p1 = point(a1);
      const p2 = point(a2);
      const k = (4 / 3) * Math.tan(delta / 4) * radius;
      const c1 = { x: p1.x + k * Math.cos(a1), y: p1.y + k * Math.sin(a1) };
      const c2 = { x: p2.x - k * Math.cos(a2), y: p2.y - k * Math.sin(a2) };
      this.emit(
        `${num(c1.x)} ${num(this.pdfY(c1.y))} ${num(c2.x)} ${num(this.pdfY(c2.y))} ${num(p2.x)} ${num(
          this.pdfY(p2.y),
        )} c`,
      );
    }
    this.emit('S Q');
  }

  /** Draws a JPEG image; the optional radius clips rounded corners. */
  image(x: number, y: number, w: number, h: number, image: PdfImage, radius = 0): void {
    let name = this.imageNames.get(image);
    if (!name) {
      name = `Im${this.images.length + 1}`;
      this.imageNames.set(image, name);
      this.images.push({ name, image });
    }
    // Cover-fit the picture inside the box without distorting it.
    const boxRatio = w / h;
    const imageRatio = image.width / image.height;
    let drawW = w;
    let drawH = h;
    let drawX = x;
    let drawY = y;
    if (imageRatio > boxRatio) {
      drawW = h * imageRatio;
      drawX = x - (drawW - w) / 2;
    } else {
      drawH = w / imageRatio;
      drawY = y - (drawH - h) / 2;
    }
    this.emit('q');
    if (radius > 0) {
      this.pathRoundRect(x, y, w, h, radius);
      this.emit('W n');
    } else {
      this.emit(`${num(x)} ${num(this.pdfY(y + h))} ${num(w)} ${num(h)} re W n`);
    }
    this.emit(
      `${num(drawW)} 0 0 ${num(drawH)} ${num(drawX)} ${num(this.pdfY(drawY + drawH))} cm /${name} Do`,
    );
    this.emit('Q');
  }

  /** Serializes every page, font, image and the trailer into PDF bytes. */
  build(): Uint8Array {
    const objects: Array<{ id: number; write: () => Uint8Array }> = [];
    const catalogId = 1;
    const pagesId = 2;
    let nextId = 3;
    const imageIds = this.images.map((entry) => ({ ...entry, id: nextId++ }));
    const pageIds = this.pages.map(() => nextId++);
    const contentIds = this.pages.map(() => nextId++);
    const infoId = nextId++;
    const fontIds = {} as Record<
      PdfFont,
      { type0: number; cid: number; descriptor: number; file: number; toUnicode: number }
    >;
    for (const font of Object.keys(FONT_SOURCES) as PdfFont[]) {
      fontIds[font] = {
        type0: nextId++,
        cid: nextId++,
        descriptor: nextId++,
        file: nextId++,
        toUnicode: nextId++,
      };
    }

    // Page trees and pages.
    objects.push({
      id: catalogId,
      write: () => ascii(`<< /Type /Catalog /Pages ${pagesId} 0 R >>`),
    });
    objects.push({
      id: pagesId,
      write: () =>
        ascii(
          `<< /Type /Pages /Kids [${pageIds.map((id) => `${id} 0 R`).join(' ')}] /Count ${pageIds.length} >>`,
        ),
    });
    const fontRes = (Object.keys(FONT_SOURCES) as PdfFont[])
      .map((font, index) => `/F${index + 1} ${fontIds[font].type0} 0 R`)
      .join(' ');
    const xObjectRes = imageIds.length
      ? `/XObject << ${imageIds.map((entry) => `/${entry.name} ${entry.id} 0 R`).join(' ')} >>`
      : '';
    this.pages.forEach((page, index) => {
      objects.push({
        id: pageIds[index],
        write: () =>
          ascii(
            `<< /Type /Page /Parent ${pagesId} 0 R /MediaBox [0 0 ${num(page.width)} ${num(page.height)}] /Resources << /Font << ${fontRes} >> ${xObjectRes} >> /Contents ${contentIds[index]} 0 R >>`,
          ),
      });
      const content = page.ops.join('\n');
      objects.push({
        id: contentIds[index],
        write: () => stream(ascii(content)),
      });
    });

    // Four embedded fonts, five objects each: Type0, CIDFont, descriptor,
    // the TrueType file and the ToUnicode character map.
    for (const font of Object.keys(FONT_SOURCES) as PdfFont[]) {
      const def = embedded(font);
      const { type0: type0Id, cid: cidId, descriptor: descriptorId, file: fileId, toUnicode: toUnicodeId } =
        fontIds[font];
      objects.push({
        id: type0Id,
        write: () =>
          ascii(
            `<< /Type /Font /Subtype /Type0 /BaseFont /${def.name} /Encoding /Identity-H /DescendantFonts [${cidId} 0 R] /ToUnicode ${toUnicodeId} 0 R >>`,
          ),
      });
      objects.push({
        id: cidId,
        write: () =>
          ascii(
            `<< /Type /Font /Subtype /CIDFontType2 /BaseFont /${def.name} /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor ${descriptorId} 0 R /CIDToGIDMap /Identity /DW ${def.defaultWidth} /W [0 [${def.widths.join(' ')}]] >>`,
          ),
      });
      objects.push({
        id: descriptorId,
        write: () =>
          ascii(
            `<< /Type /FontDescriptor /FontName /${def.name} /Flags 4 /FontBBox [${def.bbox.join(' ')}] /ItalicAngle 0 /Ascent ${def.ascent} /Descent ${def.descent} /CapHeight ${def.capHeight} /StemV 80 /FontFile2 ${fileId} 0 R >>`,
          ),
      });
      objects.push({
        id: fileId,
        write: () => stream(def.bytes, `<< /Length ${def.bytes.length} /Length1 ${def.bytes.length} >>`),
      });
      objects.push({
        id: toUnicodeId,
        write: () => stream(ascii(toUnicodeCMap(def))),
      });
    }

    for (const entry of imageIds) {
      const image = entry.image;
      objects.push({
        id: entry.id,
        write: () => {
          const header = ascii(
            `<< /Type /XObject /Subtype /Image /Width ${image.width} /Height ${image.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${image.data.length} >>\nstream\n`,
          );
          const footer = ascii('\nendstream');
          const out = new Uint8Array(header.length + image.data.length + footer.length);
          out.set(header, 0);
          out.set(image.data, header.length);
          out.set(footer, header.length + image.data.length);
          return out;
        },
      });
    }

    objects.push({
      id: infoId,
      write: () =>
        ascii(
          `<< /Title ${infoText(this.title)} /Producer ${infoText('Vault Trade Journal')} /Creator ${infoText(
            'Vault Trade Journal',
          )} /CreationDate (${pdfDate(new Date())}) >>`,
        ),
    });

    objects.sort((a, b) => a.id - b.id);
    const total = nextId;

    const parts: Uint8Array[] = [];
    const offsets = new Array<number>(total).fill(0);
    let length = 0;
    const push = (bytes: Uint8Array) => {
      parts.push(bytes);
      length += bytes.length;
    };

    push(ascii('%PDF-1.4\n'));
    push(new Uint8Array([0x25, 0xe2, 0xe3, 0xcf, 0xd3, 0x0a]));

    for (const object of objects) {
      offsets[object.id] = length;
      push(ascii(`${object.id} 0 obj\n`));
      push(object.write());
      push(ascii('\nendobj\n'));
    }

    const xrefOffset = length;
    let xref = `xref\n0 ${total}\n0000000000 65535 f \n`;
    for (let id = 1; id < total; id += 1) {
      xref += `${String(offsets[id]).padStart(10, '0')} 00000 n \n`;
    }
    xref += `trailer\n<< /Size ${total} /Root ${catalogId} 0 R /Info ${infoId} 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`;
    push(ascii(xref));

    const result = new Uint8Array(length);
    let cursor = 0;
    for (const part of parts) {
      result.set(part, cursor);
      cursor += part.length;
    }
    return result;
  }
}

function toUnicodeCMap(def: EmbeddedFont): string {
  const lines = [
    '/CIDInit /ProcSet findresource begin',
    '12 dict begin',
    'begincmap',
    '/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def',
    `/CMapName /Adobe-Identity-UCS-${def.name} def`,
    '/CMapType 2 def',
    '1 begincodespacerange',
    '<0000> <FFFF>',
    'endcodespacerange',
  ];
  for (let start = 0; start < def.toUnicode.length; start += 100) {
    const chunk = def.toUnicode.slice(start, start + 100);
    lines.push(`${chunk.length} beginbfchar`);
    for (const [gid, value] of chunk) {
      let hex = '';
      for (let index = 0; index < value.length; index += 1) {
        hex += value.charCodeAt(index).toString(16).padStart(4, '0');
      }
      lines.push(`<${gid.toString(16).padStart(4, '0')}> <${hex}>`);
    }
    lines.push('endbfchar');
  }
  lines.push('endcmap', 'CMapName currentdict /CMap defineresource pop', 'end', 'end');
  return `${lines.join('\n')}\n`;
}

function stream(data: Uint8Array, dictionary = `<< /Length ${data.length} >>`): Uint8Array {
  const header = ascii(`${dictionary}\nstream\n`);
  const footer = ascii('\nendstream');
  const out = new Uint8Array(header.length + data.length + footer.length);
  out.set(header, 0);
  out.set(data, header.length);
  out.set(footer, header.length + data.length);
  return out;
}

/** Latin-1 bytes for an ASCII/latin1 string. */
function ascii(str: string): Uint8Array {
  const out = new Uint8Array(str.length);
  for (let index = 0; index < str.length; index += 1) out[index] = str.charCodeAt(index) & 0xff;
  return out;
}

function pdfDate(date: Date): string {
  const pad = (value: number) => String(value).padStart(2, '0');
  return `D:${date.getUTCFullYear()}${pad(date.getUTCMonth() + 1)}${pad(date.getUTCDate())}${pad(
    date.getUTCHours(),
  )}${pad(date.getUTCMinutes())}${pad(date.getUTCSeconds())}Z`;
}

/** A4 portrait in points. */
export const A4 = { width: 595.28, height: 841.89 } as const;
