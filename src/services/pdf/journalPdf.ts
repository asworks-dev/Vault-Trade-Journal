/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { Trade } from '../../../shared/types';
import {
  dayTitle,
  outcomeLabel,
  percent,
  tradeMovePct,
  tradeOutcome,
  type TradeOutcome,
} from '../format';
import { aggregate } from '../metrics';
import { A4, PdfDoc, type PdfImage, type TextStyle } from './pdfWriter';
import {
  CONTENT_RIGHT,
  CONTENT_WIDTH,
  SHEET,
  brandHeader,
  eyebrow,
  pageFooterRight,
  pdfMoney,
  safeFilePart,
  sheetFooter,
} from './kit';

const BOTTOM_LIMIT = A4.height - 58;
const PANEL_PAD = 14;
const INNER_WIDTH = CONTENT_WIDTH - PANEL_PAD * 2;

const OUTCOME_TONE: Record<TradeOutcome, { color: string; bg: string }> = {
  WIN: { color: SHEET.green, bg: '#e4f6ef' },
  LOSS: { color: SHEET.red, bg: '#fdeaea' },
  BREAKEVEN: { color: SHEET.slate, bg: '#eef2f7' },
};

interface Segment {
  height: number;
  draw: (doc: PdfDoc, x: number, y: number, w: number) => void;
}

export function dayPdfFileName(date: string): string {
  return `Vault Trade - Trading Day - ${date}.pdf`;
}

export function tradePdfFileName(trade: Trade): string {
  return `Vault Trade - Trade - ${safeFilePart(trade.symbol)} - ${trade.date}.pdf`;
}

function tradeRisk(trade: Trade): number | null {
  return trade.stopLoss != null && trade.stopLoss > 0 && trade.stopLoss < trade.entryPrice
    ? trade.entryPrice - trade.stopLoss
    : null;
}

function tradeTargetR(trade: Trade): number | null {
  const risk = tradeRisk(trade);
  const targets = trade.takeProfits ?? [];
  const highest = targets.length ? Math.max(...targets) : null;
  return risk && highest !== null ? (highest - trade.entryPrice) / risk : null;
}

function tradeTimeRange(trade: Trade): string {
  // En dash, not an arrow: the core PDF fonts only cover WinAnsi glyphs.
  return trade.entryTime || trade.exitTime
    ? `${trade.entryTime ?? '—'} – ${trade.exitTime ?? '—'}`
    : 'Times not recorded';
}

function drawPill(
  doc: PdfDoc,
  x: number,
  y: number,
  text: string,
  color: string,
  bg: string,
  outline = false,
): number {
  const width = doc.measure(text, 'bold', 7.2, 0.4) + 12;
  doc.rect(
    x,
    y,
    width,
    14,
    outline ? { stroke: SHEET.line, lineWidth: 0.7, radius: 4 } : { fill: bg, radius: 4 },
  );
  doc.text(x + width / 2, y + 3.6, text, {
    font: 'bold',
    size: 7.2,
    color,
    align: 'center',
    tracking: 0.4,
  });
  return width;
}

function drawStatCard(
  doc: PdfDoc,
  x: number,
  y: number,
  w: number,
  h: number,
  label: string,
  value: string,
  color: string,
  sub: string,
): void {
  doc.rect(x, y, w, h, { fill: SHEET.soft, stroke: SHEET.line, lineWidth: 0.6, radius: 6 });
  eyebrow(doc, x + 10, y + 8, label, SHEET.muted);
  doc.text(x + 10, y + 18, value, { font: 'monoBold', size: 12.5, color });
  doc.paragraph(x + 10, y + 36, w - 20, sub, { size: 6.8, color: SHEET.muted, lineHeight: 9 });
}

function buildTradeSegments(
  doc: PdfDoc,
  trade: Trade,
  images: Map<string, PdfImage>,
  headerLabel: string | null,
): Segment[] {
  const segments: Segment[] = [];
  const outcome = tradeOutcome(trade);
  const tone = OUTCOME_TONE[outcome];
  const risk = tradeRisk(trade);
  const targetR = tradeTargetR(trade);
  const movePct = tradeMovePct(trade);
  const targets = trade.takeProfits ?? [];

  // Header: symbol, outcome / RR tags and net P&L. Skipped on the single-trade
  // sheet, where the hero above already shows them.
  if (headerLabel !== null) {
    segments.push({
      height: 34,
      draw: (doc, x, y, w) => {
        const symbolW = doc.text(x, y, trade.symbol, {
          font: 'bold',
          size: 13.5,
          color: SHEET.ink,
        });
        let tagX = x + symbolW + 7;
        tagX += drawPill(doc, tagX, y + 1.5, outcomeLabel(outcome).toUpperCase(), tone.color, tone.bg) + 5;
        if (trade.rr) drawPill(doc, tagX, y + 1.5, `RR ${trade.rr}`, SHEET.muted, '', true);
        doc.text(x + w, y - 0.5, pdfMoney(trade.result), {
          font: 'monoBold',
          size: 13,
          color: tone.color,
          align: 'right',
        });
        eyebrow(doc, x, y + 19, `${headerLabel} · ${tradeTimeRange(trade)}`, SHEET.muted);
      },
    });
  }

  // Price strip: entry, stop, targets.
  {
    const cells: Array<{ label: string; value: string; sub: string; color: string }> = [
      {
        label: 'Entry',
        value: pdfMoney(trade.entryPrice, false),
        sub: trade.entryTime ? `at ${trade.entryTime}` : '',
        color: SHEET.ink,
      },
      {
        label: 'Stop loss',
        value: trade.stopLoss != null ? pdfMoney(trade.stopLoss, false) : '—',
        sub: risk != null ? `${pdfMoney(risk, false)} risk` : 'No stop recorded',
        color: trade.stopLoss != null ? SHEET.red : SHEET.faint,
      },
      {
        label: targets.length > 1 ? 'Take profits' : 'Take profit',
        value: targets.length ? targets.map((target) => pdfMoney(target, false)).join(' · ') : '—',
        sub: (() => {
          const filled = (trade.filledTargets ?? []).filter((value) => value > 0).reduce((sum, value) => sum + value, 0);
          return filled > 0 ? `${filled} shares filled` : '';
        })(),
        color: targets.length ? SHEET.green : SHEET.faint,
      },
    ];
    const widths = [INNER_WIDTH * 0.22, INNER_WIDTH * 0.24, INNER_WIDTH * 0.54];
    segments.push({
      height: 42 + 8,
      draw: (doc, x, y) => {
        const stripH = 42;
        doc.rect(x, y, INNER_WIDTH, stripH, { fill: SHEET.softAlt, radius: 6 });
        let cellX = x;
        cells.forEach((cell, index) => {
          if (index > 0) {
            doc.line(cellX, y + 7, cellX, y + stripH - 7, { color: SHEET.line, width: 0.7 });
          }
          eyebrow(doc, cellX + 10, y + 7, cell.label, SHEET.muted);
          const valueSize = index === 2 && cell.value.length > 14 ? 8.4 : 9.6;
          doc.text(cellX + 10, y + 18, cell.value, {
            font: 'monoBold',
            size: valueSize,
            color: cell.color,
          });
          if (cell.sub) {
            doc.text(cellX + 10, y + 31, cell.sub, { size: 6.4, color: SHEET.faint });
          }
          cellX += widths[index];
        });
      },
    });
  }

  // Stats row: move, captured, planned RR, target R, shares.
  {
    const statsCells: Array<{ label: string; value: string; color: string }> = [
      {
        label: 'Move',
        value: percent(movePct, 2),
        color: movePct >= 0.004 ? SHEET.green : movePct < -0.004 ? SHEET.red : SHEET.ink,
      },
      {
        label: 'Captured',
        value: trade.percentage != null ? percent(trade.percentage, 0) : '—',
        color: SHEET.ink,
      },
      { label: 'Planned RR', value: trade.rr ?? '—', color: SHEET.ink },
      {
        label: 'Target R',
        value: targetR != null ? `${targetR.toFixed(2)}R` : '—',
        color: targetR != null && targetR >= 1 ? SHEET.green : SHEET.ink,
      },
      { label: 'Shares', value: trade.shares != null ? String(trade.shares) : '—', color: SHEET.ink },
    ];
    const cellW = INNER_WIDTH / statsCells.length;
    segments.push({
      height: 28 + 6,
      draw: (doc, x, y) => {
        doc.line(x, y, x + INNER_WIDTH, y, { color: SHEET.hairline, width: 0.7 });
        statsCells.forEach((cell, index) => {
          const cellX = x + index * cellW;
          if (index > 0) {
            doc.line(cellX, y + 5, cellX, y + 23, { color: SHEET.hairline, width: 0.7 });
          }
          eyebrow(doc, cellX + 8, y + 5, cell.label, SHEET.muted);
          doc.text(cellX + 8, y + 14, cell.value, {
            font: 'monoBold',
            size: 8.6,
            color: cell.color,
          });
        });
        doc.line(x, y + 28, x + INNER_WIDTH, y + 28, { color: SHEET.hairline, width: 0.7 });
      },
    });
  }

  // Notes.
  {
    const noteText = trade.notes.trim();
    const hasNotes = Boolean(noteText);
    const noteStyle: TextStyle = { size: 8.5, color: hasNotes ? SHEET.body : SHEET.faint, lineHeight: 11.6 };
    const noteH = doc.paragraphHeight(noteText || 'No notes recorded for this trade.', INNER_WIDTH, noteStyle);
    segments.push({
      height: 13 + noteH + 5,
      draw: (doc, x, y) => {
        eyebrow(doc, x, y, 'Notes', SHEET.muted);
        doc.paragraph(x, y + 12, INNER_WIDTH, noteText || 'No notes recorded for this trade.', noteStyle);
      },
    });
  }

  // Screenshots: two per row, up to six per trade.
  const shots = (trade.screenshots ?? [])
    .map((url) => images.get(url))
    .filter((image): image is PdfImage => Boolean(image))
    .slice(0, 6);
  if (shots.length) {
    const gapX = 8;
    const gapY = 8;
    const colW = (INNER_WIDTH - gapX) / 2;
    const imageH = (colW * 10) / 16;
    const rows = Math.ceil(shots.length / 2);
    segments.push({
      height: 13 + rows * imageH + (rows - 1) * gapY + 6,
      draw: (doc, x, y) => {
        eyebrow(doc, x, y, `Screenshots · ${shots.length}`, SHEET.muted);
        shots.forEach((image, index) => {
          const col = index % 2;
          const row = Math.floor(index / 2);
          doc.image(x + col * (colW + gapX), y + 13 + row * (imageH + gapY), colW, imageH, image, 5);
        });
      },
    });
  }

  return segments;
}

/** Draws the full trading day (all trades, oldest first) with a day summary. */
function renderDayPdf(
  trades: Trade[],
  date: string,
  images: Map<string, PdfImage>,
  logo: PdfImage | null,
  pageTotal: number | null,
): PdfDoc {
  const ordered = trades
    .slice()
    .sort((a, b) => (a.entryTime ?? '99:99').localeCompare(b.entryTime ?? '99:99'));
  const stats = aggregate(ordered);
  const doc = new PdfDoc({ width: A4.width, height: A4.height, title: `Vault Trade - Trading Day - ${date}` });
  const footerLeft = `Trading Journal · ${dayTitle(date)}`;
  const footerRight = 'Made by AS Works';
  const drawFooter = () => sheetFooter(doc, footerLeft, pageFooterRight(footerRight, doc.pageCount, pageTotal));
  let y = brandHeader(doc, 'Trading journal', logo);
  const newPage = () => {
    drawFooter();
    doc.addPage();
    y = brandHeader(doc, 'Trading journal', logo);
  };
  const ensure = (height: number) => {
    if (y + height > BOTTOM_LIMIT) newPage();
  };

  // Title block.
  y += 6;
  eyebrow(doc, SHEET.margin, y, 'Trading journal · Day log', SHEET.accent);
  y += 14;
  doc.text(SHEET.margin, y, dayTitle(date), { font: 'bold', size: 22, color: SHEET.ink });
  y += 30;
  const tally = `${ordered.length} trade${ordered.length === 1 ? '' : 's'} · ${stats.wins}W / ${stats.losses}L${
    stats.breakeven ? ` / ${stats.breakeven}BE` : ''
  } · oldest first`;
  y = doc.paragraph(SHEET.margin, y, CONTENT_WIDTH - 30, tally, { size: 9.5, color: SHEET.muted, lineHeight: 13 });
  y += 12;

  if (!ordered.length) {
    doc.text(SHEET.margin, y + 10, 'No trades logged for this day.', { size: 10, color: SHEET.muted });
    drawFooter();
    return doc;
  }

  // Day summary cards.
  {
    const gap = 8;
    const cardW = (CONTENT_WIDTH - gap * 3) / 4;
    const cardH = 54;
    ensure(cardH + 10);
    const pf =
      stats.profitFactor === null
        ? stats.grossWin > 0
          ? 'No losses'
          : '—'
        : stats.profitFactor.toFixed(2);
    const netColor = stats.net > 0.004 ? SHEET.green : stats.net < -0.004 ? SHEET.red : SHEET.ink;
    drawStatCard(doc, SHEET.margin, y, cardW, cardH, 'Net P&L', pdfMoney(stats.net), netColor, 'Session result');
    drawStatCard(
      doc,
      SHEET.margin + cardW + gap,
      y,
      cardW,
      cardH,
      'Win rate',
      percent(stats.winRate, 0),
      SHEET.ink,
      `${stats.wins} W · ${stats.losses} L · ${stats.breakeven} BE`,
    );
    drawStatCard(
      doc,
      SHEET.margin + (cardW + gap) * 2,
      y,
      cardW,
      cardH,
      'Profit factor',
      pf,
      SHEET.ink,
      'Gross win ÷ gross loss',
    );
    drawStatCard(
      doc,
      SHEET.margin + (cardW + gap) * 3,
      y,
      cardW,
      cardH,
      'Total trades',
      String(stats.count),
      SHEET.ink,
      `${stats.count === 1 ? 'Trade' : 'Trades'} this session`,
    );
    y += cardH + 12;
  }

  // Trade log heading.
  eyebrow(doc, SHEET.margin, y, 'Trade log', SHEET.muted);
  doc.text(CONTENT_RIGHT, y, `${ordered.length} trade${ordered.length === 1 ? '' : 's'}`, {
    size: 7.4,
    color: SHEET.muted,
    align: 'right',
  });
  y += 14;

  const innerX = SHEET.margin + PANEL_PAD;
  const maxPanel = BOTTOM_LIMIT - (SHEET.margin + 47);

  ordered.forEach((trade, index) => {
    const segments = buildTradeSegments(doc, trade, images, `Trade ${index + 1} of ${ordered.length}`);
    const contentH = segments.reduce((sum, segment) => sum + segment.height, 0);
    const totalH = PANEL_PAD + contentH + PANEL_PAD;
    if (totalH <= maxPanel) {
      if (y + totalH > BOTTOM_LIMIT) newPage();
      doc.rect(SHEET.margin, y, CONTENT_WIDTH, totalH, {
        fill: SHEET.white,
        stroke: SHEET.line,
        lineWidth: 0.7,
        radius: 8,
      });
      let cursor = y + PANEL_PAD;
      for (const segment of segments) {
        segment.draw(doc, innerX, cursor, INNER_WIDTH);
        cursor += segment.height;
      }
      y += totalH + 10;
    } else {
      // A very long trade entry flows across pages instead of being clipped.
      let cursor = y;
      for (const segment of segments) {
        if (cursor + segment.height > BOTTOM_LIMIT) {
          y = cursor;
          newPage();
          cursor = y;
        }
        segment.draw(doc, innerX, cursor, INNER_WIDTH);
        cursor += segment.height;
      }
      y = cursor + 14;
    }
  });

  drawFooter();
  return doc;
}

/** Draws one trade as its own branded sheet. */
function renderTradePdf(
  trade: Trade,
  images: Map<string, PdfImage>,
  logo: PdfImage | null,
  pageTotal: number | null,
): PdfDoc {
  const outcome = tradeOutcome(trade);
  const tone = OUTCOME_TONE[outcome];
  const doc = new PdfDoc({
    width: A4.width,
    height: A4.height,
    title: `Vault Trade - Trade - ${trade.symbol} - ${trade.date}`,
  });
  const footerLeft = `Trading Journal · ${trade.symbol} · ${trade.date}`;
  const footerRight = 'Made by AS Works';
  const drawFooter = () => sheetFooter(doc, footerLeft, pageFooterRight(footerRight, doc.pageCount, pageTotal));
  let y = brandHeader(doc, 'Trading journal', logo);
  const newPage = () => {
    drawFooter();
    doc.addPage();
    y = brandHeader(doc, 'Trading journal', logo);
  };

  // Hero: symbol, outcome + RR tags on the left, net P&L on the right.
  y += 6;
  eyebrow(doc, SHEET.margin, y, 'Trading journal · Trade', SHEET.accent);
  y += 14;
  const symbolW = doc.text(SHEET.margin, y, trade.symbol, { font: 'bold', size: 26, color: SHEET.ink });
  let tagX = SHEET.margin + symbolW + 10;
  tagX += drawPill(doc, tagX, y + 8, outcomeLabel(outcome).toUpperCase(), tone.color, tone.bg) + 5;
  if (trade.rr) drawPill(doc, tagX, y + 8, `RR ${trade.rr}`, SHEET.muted, '', true);
  doc.text(CONTENT_RIGHT, y, pdfMoney(trade.result), {
    font: 'monoBold',
    size: 20,
    color: tone.color,
    align: 'right',
  });
  y += 36;
  y = doc.paragraph(
    SHEET.margin,
    y,
    CONTENT_WIDTH - 40,
    `${dayTitle(trade.date)} · ${tradeTimeRange(trade)}`,
    { size: 9.5, color: SHEET.muted, lineHeight: 13 },
  );
  y += 12;

  const segments = buildTradeSegments(doc, trade, images, null);
  const innerX = SHEET.margin + PANEL_PAD;
  const contentH = segments.reduce((sum, segment) => sum + segment.height, 0);
  const totalH = PANEL_PAD + contentH + PANEL_PAD;
  const maxPanel = BOTTOM_LIMIT - (SHEET.margin + 47);
  if (totalH <= maxPanel) {
    doc.rect(SHEET.margin, y, CONTENT_WIDTH, totalH, {
      fill: SHEET.white,
      stroke: SHEET.line,
      lineWidth: 0.7,
      radius: 8,
    });
    let cursor = y + PANEL_PAD;
    for (const segment of segments) {
      segment.draw(doc, innerX, cursor, INNER_WIDTH);
      cursor += segment.height;
    }
  } else {
    let cursor = y;
    for (const segment of segments) {
      if (cursor + segment.height > BOTTOM_LIMIT) {
        newPage();
        cursor = y;
      }
      segment.draw(doc, innerX, cursor, INNER_WIDTH);
      cursor += segment.height;
    }
  }

  drawFooter();
  return doc;
}

/** Builds the full-day PDF: every trade of one day, plus the session summary. */
export function buildDayPdf(
  trades: Trade[],
  date: string,
  images: Map<string, PdfImage>,
  logo: PdfImage | null,
): Uint8Array {
  const probe = renderDayPdf(trades, date, images, logo, null);
  if (probe.pageCount <= 1) return probe.build();
  return renderDayPdf(trades, date, images, logo, probe.pageCount).build();
}

/** Builds the single-trade PDF. */
export function buildTradePdf(trade: Trade, images: Map<string, PdfImage>, logo: PdfImage | null): Uint8Array {
  const probe = renderTradePdf(trade, images, logo, null);
  if (probe.pageCount <= 1) return probe.build();
  return renderTradePdf(trade, images, logo, probe.pageCount).build();
}
