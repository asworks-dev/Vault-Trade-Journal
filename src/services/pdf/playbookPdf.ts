/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { numberedItems, strategyName, type Strategy } from '../../../shared/playbook';
import { A4, PdfDoc, type PdfImage, type TextStyle } from './pdfWriter';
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

const RULE_GROUPS: Array<{ key: 'entry' | 'exit' | 'risk'; title: string; color: string }> = [
  { key: 'entry', title: 'Entry rules', color: SHEET.green },
  { key: 'exit', title: 'Exit rules', color: '#1d4ed8' },
  { key: 'risk', title: 'Risk rules', color: SHEET.red },
];

const EXTRA_GROUPS: Array<{ key: 'manage' | 'nogo' | 'mind' | 'review'; title: string; color: string }> = [
  { key: 'manage', title: 'Trade management', color: SHEET.violet },
  { key: 'nogo', title: 'Do not trade when', color: SHEET.amber },
  { key: 'mind', title: 'Mindset rules', color: SHEET.teal },
  { key: 'review', title: 'Review after every trade', color: SHEET.slate },
];

export function strategyPdfFileName(strategy: Strategy): string {
  return `Vault Trade - ${safeFilePart(strategyName(strategy))} - Strategy.pdf`;
}

/** Height a numbered rule column will need, so it can move to a new page whole. */
function ruleColumnHeight(doc: PdfDoc, width: number, items: Array<{ n: string; t: string }>): number {
  let height = 13;
  for (const item of items) {
    const textHeight = doc.paragraphHeight(item.t, width - 19, { size: 8.6, lineHeight: 11 });
    height += Math.max(11.5, textHeight + 3);
  }
  return height + 1;
}

function drawRuleColumn(
  doc: PdfDoc,
  x: number,
  y: number,
  width: number,
  title: string,
  color: string,
  items: Array<{ n: string; t: string }>,
): number {
  eyebrow(doc, x, y, title, color);
  let cursor = y + 13;
  for (const item of items) {
    doc.text(x, cursor + 0.2, item.n, { font: 'monoBold', size: 8, color });
    const end = doc.paragraph(x + 19, cursor, width - 19, item.t, {
      size: 8.6,
      color: SHEET.body,
      lineHeight: 11,
    });
    cursor = Math.max(cursor + 11.5, end + 3);
  }
  return cursor;
}

function drawProfile(doc: PdfDoc, x: number, y: number, width: number, strategy: Strategy): number {
  eyebrow(doc, x, y, 'Strategy profile', SHEET.muted);
  let cursor = y + 14;
  const rows = strategy.profile.filter((row) => row.v.trim() || row.k.trim());
  if (!rows.length) {
    doc.text(x, cursor, 'No profile filled in yet.', { size: 9, color: SHEET.muted });
    return cursor + 14;
  }
  for (const row of rows) {
    const key = row.k.trim() || '—';
    const value = row.v.trim() || '—';
    const valueWidth = width * 0.56;
    const valueStyle: TextStyle = {
      font: 'bold',
      size: 8.6,
      color: row.v.trim() ? SHEET.ink : SHEET.faint,
      lineHeight: 10.6,
      align: 'right',
    };
    const valueHeight = doc.paragraphHeight(value, valueWidth, valueStyle);
    const rowHeight = Math.max(16, valueHeight + 6);
    doc.paragraph(x + width - valueWidth, cursor, valueWidth, value, valueStyle);
    doc.paragraph(x, cursor, width - valueWidth - 10, key, {
      size: 8.6,
      color: SHEET.muted,
      lineHeight: 10.6,
    });
    doc.line(x, cursor + rowHeight, x + width, cursor + rowHeight, { color: SHEET.hairline, width: 0.7 });
    cursor += rowHeight;
  }
  return cursor;
}

function drawChecklist(doc: PdfDoc, x: number, y: number, width: number, strategy: Strategy): number {
  eyebrow(doc, x, y, 'Pre-trade checklist', SHEET.teal);
  let cursor = y + 15;
  const items = numberedItems(strategy.checklist);
  if (!items.length) {
    doc.text(x, cursor, 'No checklist items yet.', { size: 9, color: SHEET.muted });
    return cursor + 12;
  }
  for (const item of items) {
    const textHeight = doc.paragraphHeight(item.t, width - 17, { size: 8.8, lineHeight: 11.4 });
    doc.rect(x, cursor + 1.3, 8.4, 8.4, { stroke: '#cbd5e1', lineWidth: 0.9, radius: 2 });
    doc.paragraph(x + 17, cursor, width - 17, item.t, { size: 8.8, color: SHEET.body, lineHeight: 11.4 });
    cursor += Math.max(13, textHeight + 3.8);
  }
  return cursor;
}

/**
 * Draws the strategy sheet onto a fresh document. `pageTotal` is null on the
 * probe pass; the final pass passes the measured page count so every footer
 * can show "Page X of Y".
 */
function renderStrategyPdf(
  strategy: Strategy,
  images: Map<string, PdfImage>,
  logo: PdfImage | null,
  pageTotal: number | null,
): PdfDoc {
  const doc = new PdfDoc({ width: A4.width, height: A4.height, title: `Vault Trade - ${strategyName(strategy)}` });
  const dateLabel = longDateLabel();
  const footerLeft = 'Made with Vault Trade Journal';
  const drawFooter = () => sheetFooter(doc, footerLeft, pageFooterRight(dateLabel, doc.pageCount, pageTotal));
  let y = brandHeader(doc, 'Strategy playbook', logo);

  const newPage = () => {
    drawFooter();
    doc.addPage();
    y = brandHeader(doc, 'Strategy playbook', logo);
  };
  const ensure = (height: number) => {
    if (y + height > BOTTOM_LIMIT) newPage();
  };

  // Title block: eyebrow, name, thesis.
  y += 5;
  eyebrow(doc, SHEET.margin, y, 'Strategy', SHEET.accent);
  y += 14;
  ensure(40);
  y = doc.paragraph(SHEET.margin, y, CONTENT_WIDTH, strategyName(strategy), {
    font: 'bold',
    size: 26,
    color: SHEET.ink,
    lineHeight: 29,
  });
  y += 4;
  y = doc.paragraph(
    SHEET.margin,
    y,
    CONTENT_WIDTH - 30,
    strategy.thesis.trim() || 'No thesis written yet.',
    { size: 10.2, color: strategy.thesis.trim() ? SHEET.body : SHEET.muted, lineHeight: 14.4 },
  );
  y += 12;

  // Profile | Pre-trade checklist.
  {
    const gap = 24;
    const colW = (CONTENT_WIDTH - gap) / 2;
    const top = y;
    const leftBottom = drawProfile(doc, SHEET.margin, top, colW, strategy);
    const rightBottom = drawChecklist(doc, SHEET.margin + colW + gap, top, colW, strategy);
    y = Math.max(leftBottom, rightBottom) + 12;
  }

  // Entry / Exit / Risk rules.
  {
    const gap = 16;
    const colW = (CONTENT_WIDTH - gap * 2) / 3;
    const groups = RULE_GROUPS.map((group) => ({
      ...group,
      items: numberedItems(strategy[group.key]),
    })).filter((group) => group.items.length);
    if (groups.length) {
      const needed = Math.max(...groups.map((group) => ruleColumnHeight(doc, colW, group.items)));
      ensure(needed);
      const top = y;
      let bottom = top;
      groups.forEach((group) => {
        // Keep the original 3-column slots even when one list is empty.
        const slot = RULE_GROUPS.findIndex((entry) => entry.key === group.key);
        const x = SHEET.margin + slot * (colW + gap);
        bottom = Math.max(bottom, drawRuleColumn(doc, x, top, colW, group.title, group.color, group.items));
      });
      y = bottom + 11;
    }
  }

  // Extra rules in pairs: management | do-not-trade, mindset | review.
  {
    const gap = 22;
    const colW = (CONTENT_WIDTH - gap) / 2;
    for (let pair = 0; pair < EXTRA_GROUPS.length; pair += 2) {
      const groups = EXTRA_GROUPS.slice(pair, pair + 2)
        .map((group) => ({ ...group, items: numberedItems(strategy[group.key]) }))
        .filter((group) => group.items.length);
      if (!groups.length) continue;
      const needed = Math.max(...groups.map((group) => ruleColumnHeight(doc, colW, group.items)));
      ensure(needed);
      const top = y;
      let bottom = top;
      groups.forEach((group) => {
        const slot = EXTRA_GROUPS.findIndex((entry) => entry.key === group.key) % 2;
        const x = SHEET.margin + slot * (colW + gap);
        bottom = Math.max(bottom, drawRuleColumn(doc, x, top, colW, group.title, group.color, group.items));
      });
      y = bottom + 9;
    }
  }

  // Reference screenshots (only real attached images are printed).
  const shots = strategy.screenshots
    .map((shot) => ({ ...shot, image: images.get(shot.url) }))
    .filter((shot): shot is { url: string; caption: string; image: PdfImage } => Boolean(shot.image));
  if (shots.length) {
    const gap = 14;
    const colW = (CONTENT_WIDTH - gap) / 2;
    const imageH = (colW * 10) / 16;
    const rowHeight = (row: typeof shots) => {
      const captionHeights = row.map((shot) =>
        shot.caption.trim()
          ? doc.paragraphHeight(shot.caption.trim(), colW, { font: 'bold', size: 8.6, lineHeight: 11 })
          : 0,
      );
      return imageH + 5 + Math.max(...captionHeights, 0) + 9;
    };
    y += 2;
    ensure(13 + rowHeight(shots.slice(0, 2)));
    eyebrow(doc, SHEET.margin, y, 'Reference screenshots', SHEET.muted);
    y += 13;
    for (let index = 0; index < shots.length; index += 2) {
      const row = shots.slice(index, index + 2);
      const height = rowHeight(row);
      ensure(height);
      row.forEach((shot, column) => {
        const x = SHEET.margin + column * (colW + gap);
        doc.image(x, y, colW, imageH, shot.image, 6);
        if (shot.caption.trim()) {
          doc.paragraph(x, y + imageH + 5, colW, shot.caption.trim(), {
            font: 'bold',
            size: 8.6,
            color: SHEET.body,
            lineHeight: 11,
          });
        }
      });
      y += height;
    }
  }

  drawFooter();
  return doc;
}

/**
 * Builds the A4 strategy sheet. A typical strategy with two reference
 * screenshots fits one page; long checklists, rule lists or screenshot grids
 * continue on extra pages instead of being clipped.
 */
export function buildStrategyPdf(
  strategy: Strategy,
  images: Map<string, PdfImage>,
  logo: PdfImage | null,
): Uint8Array {
  const probe = renderStrategyPdf(strategy, images, logo, null);
  if (probe.pageCount <= 1) return probe.build();
  return renderStrategyPdf(strategy, images, logo, probe.pageCount).build();
}
