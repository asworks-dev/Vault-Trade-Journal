/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/*
 * Small PDF 1.4 writer for the Vault Trade report sheets. It uses the core
 * Helvetica and Courier fonts (no embedding, so every reader shows the same
 * text), WinAnsi strings, vector shapes and JPEG images. Layout coordinates are
 * top-down in points; the writer converts them to PDF's bottom-up space.
 */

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

const FONT_BASE: Record<PdfFont, string> = {
  regular: 'Helvetica',
  bold: 'Helvetica-Bold',
  mono: 'Courier',
  monoBold: 'Courier-Bold',
};

/** Helvetica advance widths for ASCII 32..126 (thousandths of an em). */
// prettier-ignore
const HELVETICA_WIDTHS = [
  278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278,
  556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556,
  1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778,
  667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556,
  333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556,
  556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584,
];

/** Helvetica-Bold advance widths for ASCII 32..126. */
// prettier-ignore
const HELVETICA_BOLD_WIDTHS = [
  278, 333, 474, 556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278,
  556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 333, 333, 584, 584, 584, 611,
  975, 722, 722, 722, 722, 667, 611, 778, 722, 278, 556, 722, 611, 833, 722, 778,
  667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 333, 278, 333, 584, 556,
  333, 556, 611, 556, 611, 556, 333, 611, 611, 278, 278, 556, 278, 889, 611, 611,
  611, 611, 389, 556, 333, 611, 556, 778, 556, 556, 500, 389, 280, 389, 584,
];

const EXTRA_WIDTHS: Record<number, number> = {
  0x80: 556, // euro
  0x85: 1000, // ellipsis
  0x91: 333,
  0x92: 333,
  0x93: 333,
  0x94: 333,
  0x95: 350,
  0x96: 556,
  0x97: 1000,
  0x99: 1000,
  0xb7: 278,
  0xd7: 584,
};

const WIN_ANSI_EXTRA: Record<string, number> = {
  '€': 0x80,
  '‚': 0x82,
  'ƒ': 0x83,
  '„': 0x84,
  '…': 0x85,
  '†': 0x86,
  '‡': 0x87,
  'ˆ': 0x88,
  '‰': 0x89,
  'Š': 0x8a,
  '‹': 0x8b,
  'Œ': 0x8c,
  'Ž': 0x8e,
  '‘': 0x91,
  '’': 0x92,
  '“': 0x93,
  '”': 0x94,
  '•': 0x95,
  '–': 0x96,
  '—': 0x97,
  '˜': 0x98,
  '™': 0x99,
  'š': 0x9a,
  '›': 0x9b,
  'œ': 0x9c,
  'ž': 0x9e,
  'Ÿ': 0x9f,
};

/** True when every character can be shown by the core PDF fonts. */
export function canEncodePdfText(input: string): boolean {
  for (const ch of input) if (winAnsiCode(ch) === null) return false;
  return true;
}

function winAnsiCode(ch: string): number | null {
  const code = ch.codePointAt(0) ?? 0;
  if (ch === '\n' || ch === '\r' || ch === '\t') return 0x20;
  if (ch === '−') return 0x2d; // minus sign → hyphen
  if (ch === '–') return 0x96;
  if (ch === '—') return 0x97;
  if (ch === '✓') return null;
  if (code >= 0x20 && code <= 0x7e) return code;
  if (WIN_ANSI_EXTRA[ch] !== undefined) return WIN_ANSI_EXTRA[ch];
  if (code >= 0xa1 && code <= 0xff) return code;
  return null;
}

function encode(str: string): number[] {
  const codes: number[] = [];
  for (const ch of str) {
    const code = winAnsiCode(ch);
    codes.push(code === null ? 0x3f : code);
  }
  return codes;
}

function glyphWidth(font: PdfFont, code: number): number {
  if (font === 'mono' || font === 'monoBold') return 600;
  if (code >= 32 && code <= 126) {
    const table = font === 'bold' ? HELVETICA_BOLD_WIDTHS : HELVETICA_WIDTHS;
    return table[code - 32] ?? 556;
  }
  return EXTRA_WIDTHS[code] ?? 556;
}

export function pdfTextWidth(str: string, font: PdfFont, size: number, tracking = 0): number {
  const codes = encode(str);
  const glyphs = codes.reduce((sum, code) => sum + glyphWidth(font, code), 0);
  return (glyphs / 1000) * size + Math.max(0, codes.length - 1) * tracking;
}

function escapeLiteral(codes: number[]): string {
  let out = '';
  for (const code of codes) {
    if (code === 0x28 || code === 0x29 || code === 0x5c) out += `\\${String.fromCharCode(code)}`;
    else if (code === 0x0a) out += '\\n';
    else out += String.fromCharCode(code);
  }
  return out;
}

function literal(str: string): string {
  return `(${escapeLiteral(encode(str))})`;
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
    // Baseline sits 80% down the line box, which matches Helvetica's cap height.
    const baseline = this.pdfY(y + size * 0.8);
    const codes = encode(clean);
    // Tc is text state that survives BT/ET, so it is always set (0 Tc clears it)
    // or a tracked eyebrow would stretch every line drawn after it.
    const spacing = `${num(tracking)} Tc`;
    this.emit(
      `BT /${FONT_RES[font]} ${num(size)} Tf ${fillOp(color)} ${spacing} 1 0 0 1 ${num(startX)} ${num(
        baseline,
      )} Tm (${escapeLiteral(codes)}) Tj ET`,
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
    const fontIds: Record<PdfFont, number> = {
      regular: nextId++,
      bold: nextId++,
      mono: nextId++,
      monoBold: nextId++,
    };
    const imageIds = this.images.map((entry) => ({ ...entry, id: nextId++ }));
    const pageIds = this.pages.map(() => nextId++);
    const contentIds = this.pages.map(() => nextId++);
    const infoId = nextId++;

    const total = nextId;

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
    const fontRes = Object.entries(fontIds)
      .map(([font, id]) => `/F${font === 'regular' ? 1 : font === 'bold' ? 2 : font === 'mono' ? 3 : 4} ${id} 0 R`)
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

    (Object.keys(fontIds) as PdfFont[]).forEach((font) => {
      objects.push({
        id: fontIds[font],
        write: () =>
          ascii(
            `<< /Type /Font /Subtype /Type1 /BaseFont /${FONT_BASE[font]} /Encoding /WinAnsiEncoding >>`,
          ),
      });
    });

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
          `<< /Title ${literal(this.title)} /Producer ${literal('Vault Trade Journal')} /Creator ${literal(
            'Vault Trade Journal',
          )} /CreationDate (${pdfDate(new Date())}) >>`,
        ),
    });

    objects.sort((a, b) => a.id - b.id);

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

function stream(data: Uint8Array): Uint8Array {
  const header = ascii(`<< /Length ${data.length} >>\nstream\n`);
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
