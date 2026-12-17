/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { WatchItem } from '../../../shared/watchlist';
import { WATCH_STATUSES } from '../../../shared/watchlist';
import { timestamp } from '../format';
import { A4, PdfDoc, type PdfImage } from './pdfWriter';
import {
  CONTENT_WIDTH,
  SHEET,
  brandHeader,
  eyebrow,
  longDateLabel,
  pageFooterRight,
  safeFilePart,
  sheetFooter,
} from './kit';

const BOTTOM_LIMIT = A4.height - 58;
const PANEL_PAD = 14;

interface Segment {
  height: number;
  draw: (doc: PdfDoc, x: number, y: number, w: number) => void;
}

export function watchlistPdfFileName(items: WatchItem[], single: boolean): string {
  if (single && items[0]) return `Vault Trade - Watchlist - ${safeFilePart(items[0].symbol)}.pdf`;
  return 'Vault Trade - Watchlist.pdf';
}

function biasColor(bias: WatchItem['bias']): string {
  return bias === 'Bullish' ? SHEET.green : bias === 'Bearish' ? SHEET.red : SHEET.muted;
}

/** Only a filled level gets its semantic colour; an empty "—" stays neutral. */
function levelColor(kind: 'entry' | 'stop' | 'target' | 'exit'): string {
  if (kind === 'stop') return SHEET.red;
  if (kind === 'target') return SHEET.green;
  return SHEET.ink;
}

function drawBiasPill(doc: PdfDoc, x: number, y: number, bias: WatchItem['bias']): number {
  const color = biasColor(bias);
  const width = doc.measure(bias, 'bold', 7.6) + 15;
  doc.rect(x, y, width, 15, { stroke: color, lineWidth: 0.7, radius: 7.5 });
  doc.text(x + width / 2, y + 4, bias, { font: 'bold', size: 7.6, color, align: 'center' });
  return width;
}

function drawCheck(doc: PdfDoc, x: number, y: number, size: number, done: boolean): void {
  doc.rect(x, y, size, size, {
    fill: done ? SHEET.teal : SHEET.white,
    stroke: done ? SHEET.teal : '#cbd5e1',
    lineWidth: 0.8,
    radius: 2,
  });
  if (done) {
    const s = size;
    doc.polyline(
      [
        { x: x + s * 0.22, y: y + s * 0.52 },
        { x: x + s * 0.43, y: y + s * 0.72 },
        { x: x + s * 0.8, y: y + s * 0.28 },
      ],
      { color: SHEET.white, width: 1.2 },
    );
  }
}

function buildStockSegments(
  doc: PdfDoc,
  item: WatchItem,
  images: Map<string, PdfImage>,
  options: { title: boolean },
): Segment[] {
  const segments: Segment[] = [];
  const headH = options.title ? 36 : 0;

  // Header (list only) + levels strip.
  segments.push({
    height: headH + 44 + 10,
    draw: (doc, x, y, w) => {
      if (options.title) {
        const symbolW = doc.text(x, y, item.symbol, {
          font: 'bold',
          size: 14.5,
          color: SHEET.ink,
        });
        drawBiasPill(doc, x + symbolW + 8, y + 2, item.bias);
        doc.text(x + w, y + 2, item.session, { size: 8.6, color: SHEET.muted, align: 'right' });
        const metaParts = [
          item.catalyst !== 'None' ? item.catalyst : '',
          item.status,
          item.reviewDate ? `Review ${item.reviewDate}` : '',
          item.pinned ? 'Pinned' : '',
        ].filter(Boolean);
        eyebrow(doc, x, y + 20, metaParts.join(' · '), SHEET.muted);
      }

      const stripY = y + headH;
      const stripH = 38;
      doc.rect(x, stripY, w, stripH, { fill: SHEET.softAlt, radius: 6 });
      const cells: Array<{ label: string; text: string; kind: 'entry' | 'stop' | 'target' | 'exit' }> = [
        { label: 'Entry', text: item.entry.trim(), kind: 'entry' },
        { label: 'Stop', text: item.stop.trim(), kind: 'stop' },
        { label: 'Take profit', text: item.target.trim(), kind: 'target' },
        { label: 'Exit', text: item.exit.trim(), kind: 'exit' },
      ];
      const cellW = w / 4;
      cells.forEach((cell, index) => {
        const cellX = x + index * cellW;
        if (index > 0) {
          doc.line(cellX, stripY + 7, cellX, stripY + stripH - 7, { color: SHEET.line, width: 0.7 });
        }
        eyebrow(doc, cellX + 10, stripY + 7, cell.label, SHEET.muted);
        doc.text(cellX + 10, stripY + 19, cell.text || '—', {
          font: 'monoBold',
          size: 10,
          color: cell.text ? levelColor(cell.kind) : SHEET.faint,
        });
      });
    },
  });

  // Thesis.
  if (item.thesis.trim()) {
    const text = item.thesis.trim();
    segments.push({
      height: 15 + doc.paragraphHeight(text, CONTENT_WIDTH - PANEL_PAD * 2, { size: 8.8, lineHeight: 12.4 }) + 8,
      draw: (doc, x, y, w) => {
        eyebrow(doc, x, y, 'Thesis', SHEET.accent);
        doc.paragraph(x, y + 13, w, text, { size: 8.8, color: SHEET.body, lineHeight: 12.4 });
      },
    });
  }

  // Waiting for (triggers).
  if (item.triggers.length) {
    const innerW = CONTENT_WIDTH - PANEL_PAD * 2;
    const done = item.triggers.filter((trigger) => trigger.d).length;
    const textHeights = item.triggers.map((trigger) =>
      doc.paragraphHeight(trigger.t, innerW - 18, { size: 8.6, lineHeight: 11.6 }),
    );
    const rowsH = textHeights.reduce((sum, height) => sum + Math.max(12, height) + 3.5, 0);
    segments.push({
      height: 15 + rowsH + 6,
      draw: (doc, x, y, w) => {
        eyebrow(doc, x, y, `Waiting for · ${done}/${item.triggers.length}`, SHEET.teal);
        let cursor = y + 14;
        item.triggers.forEach((trigger, index) => {
          drawCheck(doc, x, cursor + 1, 8, trigger.d);
          doc.paragraph(x + 17, cursor, w - 17, trigger.t, {
            size: 8.6,
            color: trigger.d ? SHEET.faint : SHEET.body,
            lineHeight: 11.6,
          });
          cursor += Math.max(12, textHeights[index]) + 3.5;
        });
      },
    });
  }

  // Notes.
  if (item.notes.length) {
    const innerW = CONTENT_WIDTH - PANEL_PAD * 2;
    const textHeights = item.notes.map((note) =>
      doc.paragraphHeight(note.text, innerW, { size: 8.6, lineHeight: 12 }),
    );
    const rowsH = textHeights.reduce((sum, height) => sum + 10 + height + 5, 0);
    segments.push({
      height: 15 + rowsH + 4,
      draw: (doc, x, y, w) => {
        eyebrow(doc, x, y, `Notes · ${item.notes.length}`, SHEET.muted);
        let cursor = y + 14;
        item.notes.forEach((note, index) => {
          doc.text(x, cursor, timestamp(note.at), { size: 6.6, color: SHEET.faint });
          doc.paragraph(x, cursor + 9, w, note.text, { size: 8.6, color: SHEET.body, lineHeight: 12 });
          cursor += 10 + textHeights[index] + 5;
        });
      },
    });
  }

  // Screenshots (real loaded images only, up to six per stock).
  const shots = item.screenshots
    .map((url) => images.get(url))
    .filter((image): image is PdfImage => Boolean(image))
    .slice(0, 6);
  if (shots.length) {
    const innerW = CONTENT_WIDTH - PANEL_PAD * 2;
    const gap = 8;
    const colW = (innerW - gap * 2) / 3;
    const rows = Math.ceil(shots.length / 3);
    segments.push({
      height: 15 + rows * (64 + gap) + 4,
      draw: (doc, x, y) => {
        eyebrow(doc, x, y, 'Screenshots', SHEET.muted);
        shots.forEach((image, index) => {
          const col = index % 3;
          const row = Math.floor(index / 3);
          doc.image(x + col * (colW + gap), y + 14 + row * (64 + gap), colW, 64, image, 4);
        });
      },
    });
  }

  return segments;
}

/** Draws the watchlist, stamping footers once the page count is known. */
function renderWatchlistPdf(
  items: WatchItem[],
  images: Map<string, PdfImage>,
  single: boolean,
  logo: PdfImage | null,
  pageTotal: number | null,
): PdfDoc {
  const title = single && items[0] ? `Vault Trade - Watchlist - ${items[0].symbol}` : 'Vault Trade - Watchlist';
  const doc = new PdfDoc({ width: A4.width, height: A4.height, title });
  const dateLabel = longDateLabel();
  const footerLeft =
    single && items[0]
      ? `Watchlist · ${items[0].symbol} · ${dateLabel}`
      : `Watchlist · ${items.length} stock${items.length === 1 ? '' : 's'} · ${dateLabel}`;
  const footerRight = 'Made by AS Works';
  const drawFooter = () => sheetFooter(doc, footerLeft, pageFooterRight(footerRight, doc.pageCount, pageTotal));
  let y = brandHeader(doc, 'Watchlist', logo);
  const newPage = () => {
    drawFooter();
    doc.addPage();
    y = brandHeader(doc, 'Watchlist', logo);
  };
  const ensure = (height: number) => {
    if (y + height > BOTTOM_LIMIT) newPage();
  };

  // Title block. A single stock is its own hero, so the card below skips its header.
  y += 6;
  eyebrow(doc, SHEET.margin, y, single && items[0] ? 'Watchlist stock' : 'Market prep', SHEET.muted);
  y += 14;
  if (single && items[0]) {
    const item = items[0];
    const symbolW = doc.text(SHEET.margin, y, item.symbol, {
      font: 'bold',
      size: 24,
      color: SHEET.ink,
    });
    drawBiasPill(doc, SHEET.margin + symbolW + 10, y + 7, item.bias);
    y += 32;
    const metaParts = [
      item.session,
      item.status,
      item.catalyst !== 'None' ? item.catalyst : '',
      item.reviewDate ? `Review ${item.reviewDate}` : '',
      item.pinned ? 'Pinned' : '',
    ].filter(Boolean);
    y = doc.paragraph(SHEET.margin, y, CONTENT_WIDTH - 40, metaParts.join(' · '), {
      size: 9.5,
      color: SHEET.muted,
      lineHeight: 13,
    });
  } else {
    doc.text(SHEET.margin, y, 'Watchlist', {
      font: 'bold',
      size: 24,
      color: SHEET.ink,
    });
    y += 30;
    y = doc.paragraph(
      SHEET.margin,
      y,
      CONTENT_WIDTH - 40,
      'The names you are stalking, trading or holding.',
      { size: 9.5, color: SHEET.muted, lineHeight: 13 },
    );
  }
  y += 12;

  // Summary strip for the full watchlist.
  if (!single) {
    const panelH = 40;
    ensure(panelH + 10);
    doc.rect(SHEET.margin, y, CONTENT_WIDTH, panelH, {
      fill: SHEET.soft,
      stroke: SHEET.line,
      lineWidth: 0.7,
      radius: 8,
    });
    const cells = [
      { label: 'Marked', value: items.length },
      ...WATCH_STATUSES.map((status) => ({
        label: status,
        value: items.filter((item) => item.status === status).length,
      })),
    ];
    const cellW = CONTENT_WIDTH / cells.length;
    cells.forEach((cell, index) => {
      const cellX = SHEET.margin + index * cellW;
      if (index > 0) {
        doc.line(cellX, y + 8, cellX, y + panelH - 8, { color: SHEET.line, width: 0.7 });
      }
      eyebrow(doc, cellX + 12, y + 8, cell.label, SHEET.muted);
      doc.text(cellX + 12, y + 20, String(cell.value), {
        font: 'monoBold',
        size: 12,
        color: SHEET.ink,
      });
    });
    y += panelH + 12;
  }

  if (!items.length) {
    doc.text(SHEET.margin, y + 10, 'No stocks on the watchlist yet.', { size: 10, color: SHEET.muted });
    drawFooter();
    return doc;
  }

  const innerX = SHEET.margin + PANEL_PAD;
  const innerW = CONTENT_WIDTH - PANEL_PAD * 2;
  const maxPanel = BOTTOM_LIMIT - (SHEET.margin + 47);

  for (const item of items) {
    const segments = buildStockSegments(doc, item, images, { title: !single });
    const contentH = segments.reduce((sum, segment) => sum + segment.height, 0);
    const totalH = PANEL_PAD + contentH + PANEL_PAD;
    if (totalH <= maxPanel) {
      // Keep a normal stock block together on one page.
      if (y + totalH > BOTTOM_LIMIT) newPage();
      doc.rect(SHEET.margin, y, CONTENT_WIDTH, totalH, {
        fill: SHEET.white,
        stroke: SHEET.line,
        lineWidth: 0.7,
        radius: 8,
      });
      let cursor = y + PANEL_PAD;
      for (const segment of segments) {
        segment.draw(doc, innerX, cursor, innerW);
        cursor += segment.height;
      }
      y += totalH + 10;
    } else {
      // A very long stock entry flows across pages, segment by segment.
      let cursor = y;
      for (const segment of segments) {
        if (cursor + segment.height > BOTTOM_LIMIT) {
          y = cursor;
          newPage();
          cursor = y;
        }
        segment.draw(doc, innerX, cursor, innerW);
        cursor += segment.height;
      }
      y = cursor + 14;
    }
  }

  drawFooter();
  return doc;
}

/** Builds the Watchlist PDF: all stocks, or one stock when `single` is true. */
export function buildWatchlistPdf(
  items: WatchItem[],
  images: Map<string, PdfImage>,
  single: boolean,
  logo: PdfImage | null,
): Uint8Array {
  const probe = renderWatchlistPdf(items, images, single, logo, null);
  if (probe.pageCount <= 1) return probe.build();
  return renderWatchlistPdf(items, images, single, logo, probe.pageCount).build();
}
