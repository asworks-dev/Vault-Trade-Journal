/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { currencyFor } from '../../../shared/currencies';
import { formatMoney } from '../../../shared/format';
import { getDisplayCurrency, money, percent } from '../format';
import type { PdfDoc, PdfImage } from './pdfWriter';

/** Shared look for the exported A4 report sheets (always printed light). */
export const SHEET = {
  margin: 42,
  width: 595.28,
  height: 841.89,
  ink: '#0f172a',
  body: '#334155',
  dim: '#475569',
  muted: '#5a697e',
  faint: '#7f8da2',
  line: '#e2e8f0',
  hairline: '#eef2f7',
  soft: '#f8fafc',
  softAlt: '#f1f5f9',
  accent: '#2563eb',
  accentSoft: '#eef3ff',
  accentBorder: '#c7d7fb',
  cyan: '#0e7490',
  green: '#047857',
  greenBright: '#10b981',
  red: '#dc2626',
  redBright: '#f05252',
  violet: '#7c3aed',
  amber: '#b45309',
  amberBright: '#f59e0b',
  teal: '#0f766e',
  slate: '#334155',
  white: '#ffffff',
} as const;

export const CONTENT_WIDTH = SHEET.width - SHEET.margin * 2;
export const CONTENT_RIGHT = SHEET.width - SHEET.margin;

/** Money text the core PDF fonts can always show, with a code fallback. */
export function pdfMoney(value: number, signed = true, decimals = 2): string {
  const code = getDisplayCurrency();
  const symbol = currencyFor(code).symbol;
  const text = money(value, signed, decimals);
  // A symbol outside WinAnsi (₹, ₩, ﷼ ...) is swapped for the currency code.
  if (/^[\x20-\x7e£¥€]+$/.test(symbol)) return text;
  return formatMoney(value, 'USD', signed, decimals).replace('$', `${code} `);
}

export function pdfPercent(value: number, decimals = 0): string {
  return percent(value, decimals);
}

export function longDateLabel(date = new Date()): string {
  return date.toLocaleDateString('en-US', { month: 'long', day: 'numeric', year: 'numeric' });
}

export function shortDateLabel(date = new Date()): string {
  return date.toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' });
}

/**
 * Product mark + optional right caption + hairline. Returns the next free y.
 * The badge holds the real Vault Trade monogram when `logo` is loaded.
 */
export function brandHeader(
  doc: PdfDoc,
  rightLabel: string,
  logo: PdfImage | null,
  top = SHEET.margin,
): number {
  const badge = 26;
  doc.rect(SHEET.margin, top, badge, badge, { fill: SHEET.ink, radius: 6.5 });
  if (logo) {
    // The logo JPEG is flattened onto the badge ink, so its edges blend in.
    const logoW = Math.min(19, badge - 6);
    const logoH = logoW * (logo.height / logo.width);
    doc.image(
      SHEET.margin + (badge - logoW) / 2,
      top + (badge - logoH) / 2,
      logoW,
      logoH,
      logo,
      0,
    );
  }
  doc.text(SHEET.margin + badge + 8, top + 7.4, 'VAULT TRADE', {
    font: 'bold',
    size: 9.6,
    color: SHEET.ink,
    tracking: 1.35,
  });
  doc.text(CONTENT_RIGHT, top + 8.4, rightLabel.toUpperCase(), {
    font: 'bold',
    size: 7,
    color: SHEET.muted,
    align: 'right',
    tracking: 1.25,
  });
  doc.line(SHEET.margin, top + 33, CONTENT_RIGHT, top + 33, { color: SHEET.line, width: 0.8 });
  return top + 47;
}

/** Right footer text; multi-page sheets carry "Page X of Y" on every page. */
export function pageFooterRight(base: string, page: number, total: number | null): string {
  return total && total > 1 ? `${base} · Page ${page} of ${total}` : base;
}

/** Tracked uppercase section label. Returns the y after the label. */
export function eyebrow(
  doc: PdfDoc,
  x: number,
  y: number,
  text: string,
  color: string = SHEET.muted,
  align: 'left' | 'right' | 'center' = 'left',
): number {
  doc.text(x, y, text.toUpperCase(), { font: 'bold', size: 7, color, tracking: 1.15, align });
  return y + 11;
}

/** Footer rule with optional notes. Drawn on the current page. */
export function sheetFooter(doc: PdfDoc, leftText: string, rightText: string, bottom = SHEET.height - 36): void {
  doc.line(SHEET.margin, bottom, CONTENT_RIGHT, bottom, { color: SHEET.line, width: 0.8 });
  doc.text(SHEET.margin, bottom + 8, leftText, { size: 7.4, color: SHEET.muted });
  doc.text(CONTENT_RIGHT, bottom + 8, rightText, { size: 7.4, color: SHEET.muted, align: 'right' });
}


/** File-name-safe version of a report title. */
export function safeFilePart(input: string): string {
  const cleaned = input
    .replace(/[\\/:*?"<>|]+/g, '')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 80);
  return cleaned || 'Report';
}
