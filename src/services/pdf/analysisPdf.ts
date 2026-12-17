/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { AnalysisModel, AnalysisKpi, BucketRow } from '../allTimeAnalysis';
import { A4, PdfDoc, type PdfImage, type TextStyle } from './pdfWriter';
import {
  CONTENT_RIGHT,
  CONTENT_WIDTH,
  SHEET,
  brandHeader,
  eyebrow,
  longDateLabel,
  pageFooterRight,
  pdfMoney,
  safeFilePart,
  sheetFooter,
} from './kit';

const BOTTOM_LIMIT = A4.height - 58;

const TONE_TEXT: Record<string, string> = {
  pos: SHEET.green,
  neg: SHEET.red,
  neutral: SHEET.ink,
};

const BAR_FILL: Record<BucketRow['tone'], string> = {
  accent: '#0891b2',
  amber: '#d97706',
  green: '#10b981',
  red: '#f05252',
  muted: '#e2e8f0',
};

const BAR_TEXT: Record<BucketRow['tone'], string> = {
  accent: '#0e7490',
  amber: SHEET.amber,
  green: SHEET.green,
  red: SHEET.red,
  muted: SHEET.muted,
};

export function analysisPdfFileName(model: AnalysisModel): string {
  return `Vault Trade - All-Time Analysis - ${safeFilePart(model.rangeTitle)}.pdf`;
}

/** Compact axis label such as "$7.5k" or "-$200". */
function axisMoney(value: number): string {
  const abs = Math.abs(value);
  const base = pdfMoney(abs, false, 0);
  if (abs >= 1000) {
    const match = /^(.*?)([\d,]+)$/.exec(base);
    if (match) {
      const scaled = abs / 1000;
      const text =
        scaled >= 100
          ? scaled.toFixed(0)
          : scaled >= 10
            ? scaled.toFixed(1).replace(/\.0$/, '')
            : scaled.toFixed(2).replace(/\.?0+$/, '');
      return `${value < 0 ? '-' : ''}${match[1]}${text}k`;
    }
  }
  return value < 0 ? `-${base}` : base;
}

/** Top-edge label for a bar, e.g. "+1,214" or "-96". */
function barValueText(value: number): string {
  return pdfMoney(value, true, 0).replace(/([.,]00)$/, '');
}

function niceStep(raw: number): number {
  if (!Number.isFinite(raw) || raw <= 0) return 1;
  const power = Math.pow(10, Math.floor(Math.log10(raw)));
  const fraction = raw / power;
  const nice = fraction <= 1 ? 1 : fraction <= 2 ? 2 : fraction <= 2.5 ? 2.5 : fraction <= 5 ? 5 : 10;
  return nice * power;
}

function drawKpi(doc: PdfDoc, x: number, y: number, w: number, h: number, kpi: AnalysisKpi): void {
  doc.rect(x, y, w, h, { fill: SHEET.soft, stroke: SHEET.line, lineWidth: 0.6, radius: 6 });
  eyebrow(doc, x + 10, y + 9, kpi.label, SHEET.muted);
  // The core PDF fonts have no infinity glyph; spell it out instead of "?".
  doc.text(x + 10, y + 21, kpi.value === '∞' ? 'No losses' : kpi.value, {
    font: 'monoBold',
    size: 12.5,
    color: TONE_TEXT[kpi.tone],
  });
  doc.paragraph(x + 10, y + 38, w - 20, kpi.sub, { size: 6.9, color: SHEET.muted, lineHeight: 9.2 });
}

function drawEquityPanel(doc: PdfDoc, x: number, y: number, w: number, model: AnalysisModel): number {
  const h = 206;
  doc.rect(x, y, w, h, { fill: SHEET.white, stroke: SHEET.line, lineWidth: 0.7, radius: 8 });
  doc.text(x + 14, y + 12, 'Equity curve', { font: 'bold', size: 10.5, color: SHEET.ink });
  doc.text(x + 14, y + 26, 'Cumulative net P&L with drawdown beneath', {
    size: 7.4,
    color: SHEET.muted,
  });
  const endColor = model.equityEnd >= -0.004 ? SHEET.green : SHEET.red;
  doc.text(x + w - 14, y + 13, `Ends at ${pdfMoney(model.equityEnd)}`, {
    font: 'monoBold',
    size: 9,
    color: endColor,
    align: 'right',
  });

  const plotLeft = x + 46;
  const plotRight = x + w - 16;
  const plotTop = y + 40;
  const plotBottom = y + 136;
  if (!model.count) {
    doc.text(x + w / 2, y + 82, 'No trades in this period yet.', {
      size: 9,
      color: SHEET.muted,
      align: 'center',
    });
    return h;
  }

  const values = model.equity.map((point) => point.value);
  const min = Math.min(0, ...values);
  const max = Math.max(0, ...values);
  const span = Math.max(max - min, 0.01);
  const count = model.count;
  const xAt = (index: number) => plotLeft + (index / count) * (plotRight - plotLeft);
  const yAt = (value: number) => plotBottom - ((value - min) / span) * (plotBottom - plotTop);

  const zeroY = yAt(0);
  const lineColor = model.equityEnd >= -0.004 ? SHEET.greenBright : SHEET.redBright;
  const areaColor = model.equityEnd >= -0.004 ? '#e4f6ef' : '#fdeaea';

  // Area first, so the grid lines and labels stay readable on top of it.
  const areaPoints = [{ x: xAt(0), y: zeroY }]
    .concat(model.equity.map((point, index) => ({ x: xAt(index), y: yAt(point.value) })))
    .concat([{ x: xAt(count), y: zeroY }]);
  doc.polygon(areaPoints, { fill: areaColor });

  // Grid and y labels: roughly five bands so the curve never floats over two ticks.
  const step = niceStep(span / 5);
  const firstTick = Math.ceil(min / step) * step;
  for (let tick = firstTick; tick <= max + step * 0.01; tick += step) {
    const tickY = yAt(tick);
    const isZero = Math.abs(tick) < step * 0.01;
    doc.line(plotLeft, tickY, plotRight, tickY, {
      color: isZero ? '#cbd5e1' : '#d9e3ee',
      width: isZero ? 0.9 : 0.6,
    });
    doc.text(plotLeft - 6, tickY - 3.2, axisMoney(tick), {
      font: 'mono',
      size: 6.4,
      color: SHEET.faint,
      align: 'right',
    });
  }

  doc.polyline(
    model.equity.map((point, index) => ({ x: xAt(index), y: yAt(point.value) })),
    { color: lineColor, width: 1.7 },
  );
  const lastPoint = { x: xAt(count), y: yAt(model.equity[count].value) };
  doc.circle(lastPoint.x, lastPoint.y, 2.3, { fill: lineColor });

  for (const tick of model.monthTicks) {
    doc.text(xAt(tick.point), plotBottom + 7, tick.label, {
      size: 6.6,
      color: SHEET.muted,
      align: 'center',
    });
  }

  // Drawdown strip sits below the month labels with its own label row.
  const ddTop = y + 173;
  const ddBottom = y + 198;
  eyebrow(doc, plotLeft, y + 160, 'Drawdown', SHEET.muted);
  const ddMin = model.maxDrawdown;
  const ddLine = ddMin < -0.004 ? ddMin : 0;
  const ddY = (value: number) => (ddLine === 0 ? ddTop : ddTop + (value / ddLine) * (ddBottom - ddTop));
  const ddPoints = model.equity.map((point, index) => ({ x: xAt(index), y: ddY(point.drawdown) }));
  doc.polygon([{ x: xAt(0), y: ddTop }, ...ddPoints, { x: xAt(count), y: ddTop }], {
    fill: '#fbdcdc',
  });
  doc.polyline(ddPoints, { color: SHEET.redBright, width: 1 });
  return h;
}

function drawOutcomePanel(doc: PdfDoc, x: number, y: number, w: number, h: number, model: AnalysisModel): void {
  doc.rect(x, y, w, h, { fill: SHEET.white, stroke: SHEET.line, lineWidth: 0.7, radius: 8 });
  doc.text(x + 14, y + 12, 'Outcome mix', { font: 'bold', size: 10.5, color: SHEET.ink });
  doc.text(x + 14, y + 26, 'Every trade in range', { size: 7.4, color: SHEET.muted });
  const cx = x + 54;
  const cy = y + 90;
  const radius = 29;
  const ringW = 9;
  doc.arc(cx, cy, radius, 0, 359.9, { color: SHEET.softAlt, width: ringW, cap: 'butt' });
  const donut = model.donut;
  let cursor = 0;
  if (donut.total > 0) {
    if (donut.winPct > 0.2) {
      doc.arc(cx, cy, radius, cursor, cursor + (donut.winPct / 100) * 360, {
        color: SHEET.greenBright,
        width: ringW,
      });
      cursor += (donut.winPct / 100) * 360;
    }
    if (donut.lossPct > 0.2) {
      doc.arc(cx, cy, radius, cursor, cursor + (donut.lossPct / 100) * 360, {
        color: SHEET.redBright,
        width: ringW,
      });
      cursor += (donut.lossPct / 100) * 360;
    }
    if (donut.bePct > 0.2) {
      doc.arc(cx, cy, radius, cursor, cursor + (donut.bePct / 100) * 360, {
        color: '#94a3b8',
        width: ringW,
      });
    }
  }
  // Both centre lines stay well inside the ring (inner diameter is 49pt).
  doc.text(cx, cy - 15, `${Math.round(donut.winRate)}%`, {
    font: 'monoBold',
    size: 14,
    color: SHEET.ink,
    align: 'center',
  });
  doc.text(cx, cy + 3.4, 'WIN RATE', {
    font: 'bold',
    size: 6.2,
    color: SHEET.muted,
    align: 'center',
    tracking: 0.9,
  });

  const legendX = x + 100;
  const legendRight = x + w - 14;
  const rows: Array<{ label: string; value: number; color: string }> = [
    { label: 'Wins', value: donut.wins, color: SHEET.greenBright },
    { label: 'Losses', value: donut.losses, color: SHEET.redBright },
    { label: 'Breakeven', value: donut.breakeven, color: '#94a3b8' },
  ];
  rows.forEach((row, index) => {
    const rowY = y + 66 + index * 22;
    doc.rect(legendX, rowY + 1.6, 8, 8, { fill: row.color, radius: 2.4 });
    doc.text(legendX + 14, rowY, row.label, { size: 8.8, color: SHEET.body });
    doc.text(legendRight, rowY, String(row.value), {
      font: 'monoBold',
      size: 8.8,
      color: SHEET.ink,
      align: 'right',
    });
  });
}

function drawStreaksPanel(doc: PdfDoc, x: number, y: number, w: number, h: number, model: AnalysisModel): void {
  doc.rect(x, y, w, h, { fill: SHEET.white, stroke: SHEET.line, lineWidth: 0.7, radius: 8 });
  doc.text(x + 14, y + 12, 'Streaks & rhythm', { font: 'bold', size: 10.5, color: SHEET.ink });
  doc.text(x + 14, y + 26, 'Last 20 trades, oldest to newest', { size: 7.4, color: SHEET.muted });
  const outcomes = model.streaks.outcomes;
  const dotSize = 8.5;
  const gap = Math.min(5, outcomes.length > 1 ? (w - 28 - outcomes.length * dotSize) / (outcomes.length - 1) : 5);
  outcomes.forEach((outcome, index) => {
    const dotX = x + 14 + index * (dotSize + Math.max(gap, 1));
    const color = outcome === 'win' ? SHEET.greenBright : outcome === 'loss' ? SHEET.redBright : '#94a3b8';
    doc.rect(dotX, y + 38, dotSize, dotSize, { fill: color, radius: 2.4 });
    if (index === outcomes.length - 1) {
      doc.rect(dotX - 1.6, y + 36.4, dotSize + 3.2, dotSize + 3.2, {
        stroke: SHEET.accent,
        lineWidth: 1.1,
        radius: 3.6,
      });
    }
  });
  if (!outcomes.length) {
    doc.text(x + 14, y + 38, 'No closed trades yet.', { size: 8, color: SHEET.muted });
  }
  const cells: Array<{ label: string; value: string; color: string }> = [
    { label: 'Best win streak', value: String(model.streaks.bestWin), color: SHEET.green },
    { label: 'Worst loss streak', value: String(model.streaks.worstLoss), color: SHEET.red },
    { label: 'Current streak', value: model.streaks.currentLabel, color: '#0e7490' },
    { label: 'Avg win streak', value: model.streaks.avgWin, color: SHEET.ink },
  ];
  const cellW = (w - 28 - 8) / 2;
  const cellH = 36;
  cells.forEach((cell, index) => {
    const col = index % 2;
    const row = Math.floor(index / 2);
    const cellX = x + 14 + col * (cellW + 8);
    const cellY = y + 60 + row * (cellH + 7);
    doc.rect(cellX, cellY, cellW, cellH, { fill: SHEET.softAlt, radius: 5 });
    eyebrow(doc, cellX + 9, cellY + 7, cell.label, SHEET.muted);
    doc.text(cellX + 9, cellY + 18, cell.value, { font: 'monoBold', size: 12, color: cell.color });
  });
}

function drawMonthlyPanel(doc: PdfDoc, x: number, y: number, w: number, model: AnalysisModel): number {
  const h = 152;
  doc.rect(x, y, w, h, { fill: SHEET.white, stroke: SHEET.line, lineWidth: 0.7, radius: 8 });
  doc.text(x + 14, y + 12, 'Month by month', { font: 'bold', size: 10.5, color: SHEET.ink });
  doc.text(x + 14, y + 26, model.monthly.subtitle, { size: 7.4, color: SHEET.muted });
  const bestLabel = model.monthly.bestLabel;
  const tagW = doc.measure(bestLabel, 'bold', 7) + 16;
  doc.rect(x + w - 14 - tagW, y + 10, tagW, 17, { fill: '#e4f6ef', radius: 5 });
  doc.text(x + w - 14 - tagW / 2, y + 14.5, bestLabel, {
    font: 'bold',
    size: 7,
    color: SHEET.green,
    align: 'center',
  });

  const months = model.monthly.months;
  if (!months.length) {
    doc.text(x + w / 2, y + 78, 'No monthly data in this period yet.', {
      size: 9,
      color: SHEET.muted,
      align: 'center',
    });
    return h;
  }
  const plotLeft = x + 18;
  const plotRight = x + w - 18;
  const baseline = y + 118;
  const topLimit = y + 46;
  const plotH = baseline - topLimit;
  doc.line(plotLeft, baseline, plotRight, baseline, { color: '#cbd5e1', width: 0.8 });
  const slotW = (plotRight - plotLeft) / months.length;
  const barW = Math.min(24, Math.max(8, slotW * 0.5));
  months.forEach((month, index) => {
    const center = plotLeft + slotW * (index + 0.5);
    if (month.net !== 0) {
      const barH = Math.max(2, (month.heightPct / 100) * plotH);
      const color = month.net < 0 ? SHEET.redBright : month.best ? '#06b6d4' : SHEET.greenBright;
      doc.rect(center - barW / 2, baseline - barH, barW, barH, { fill: color, radius: Math.min(2.5, barW / 2) });
      doc.text(center, baseline - barH - 9, barValueText(month.net), {
        font: 'mono',
        size: 6,
        color: month.net < 0 ? SHEET.red : SHEET.green,
        align: 'center',
      });
    }
    doc.text(center, baseline + 6, month.label, {
      size: 6.8,
      color: SHEET.muted,
      align: 'center',
    });
  });
  return h;
}

function drawBucketPanel(
  doc: PdfDoc,
  x: number,
  y: number,
  w: number,
  title: string,
  subtitle: string,
  rows: BucketRow[],
  note: string,
): number {
  const noteStyle: TextStyle = { size: 7.1, color: SHEET.muted, lineHeight: 10.4 };
  const noteH = doc.paragraphHeight(note, w - 28, noteStyle);
  const rowsH = rows.length * 17;
  const h = 38 + rowsH + 4 + noteH + 10;
  doc.rect(x, y, w, h, { fill: SHEET.white, stroke: SHEET.line, lineWidth: 0.7, radius: 8 });
  doc.text(x + 14, y + 12, title, { font: 'bold', size: 10.5, color: SHEET.ink });
  doc.text(x + 14, y + 26, subtitle, { size: 7.4, color: SHEET.muted });

  const labelW = 48;
  const trackLeft = x + 14 + labelW;
  const trackRight = x + w - 62;
  const trackW = trackRight - trackLeft;
  rows.forEach((row, index) => {
    const rowY = y + 40 + index * 17;
    doc.text(x + 14, rowY, row.label, {
      size: row.label.length > 8 ? 6.9 : 8.2,
      color: SHEET.body,
    });
    doc.rect(trackLeft, rowY + 1.5, trackW, 6, { fill: SHEET.hairline, radius: 3 });
    if (row.barPct > 0) {
      doc.rect(trackLeft, rowY + 1.5, Math.max(3, (row.barPct / 100) * trackW), 6, {
        fill: BAR_FILL[row.tone],
        radius: 3,
      });
    }
    doc.text(x + w - 14, rowY, row.count ? pdfMoney(row.net, true, 0) : '—', {
      font: 'monoBold',
      size: 7.6,
      color: row.count ? BAR_TEXT[row.tone] : SHEET.faint,
      align: 'right',
    });
  });
  doc.paragraph(x + 14, y + 42 + rowsH, w - 28, note, noteStyle);
  return h;
}

function drawRPanel(doc: PdfDoc, x: number, y: number, w: number, model: AnalysisModel): number {
  const noteStyle: TextStyle = { size: 7.1, color: SHEET.muted, lineHeight: 10.4 };
  const noteH = doc.paragraphHeight(model.rMultiple.note, w - 28, noteStyle);
  const h = 44 + 96 + noteH + 12;
  doc.rect(x, y, w, h, { fill: SHEET.white, stroke: SHEET.line, lineWidth: 0.7, radius: 8 });
  doc.text(x + 14, y + 12, 'R-multiple distribution', { font: 'bold', size: 10.5, color: SHEET.ink });
  doc.text(x + 14, y + 26, 'Result measured in units of risk', { size: 7.4, color: SHEET.muted });
  const baseline = y + 126;
  const topLimit = y + 48;
  const plotH = baseline - topLimit;
  doc.line(x + 14, baseline, x + w - 14, baseline, { color: '#cbd5e1', width: 0.8 });
  const buckets = model.rMultiple.buckets;
  const slotW = (w - 28) / buckets.length;
  const barW = Math.min(22, slotW * 0.5);
  buckets.forEach((bucket, index) => {
    const center = x + 14 + slotW * (index + 0.5);
    if (bucket.count > 0) {
      const barH = Math.max(2, (bucket.barPct / 100) * plotH);
      doc.rect(center - barW / 2, baseline - barH, barW, barH, { fill: BAR_FILL[bucket.tone], radius: 2 });
      doc.text(center, baseline - barH - 9, String(bucket.count), {
        font: 'mono',
        size: 6.6,
        color: SHEET.body,
        align: 'center',
      });
    }
    doc.text(center, baseline + 8, bucket.label, {
      font: 'mono',
      size: 6.4,
      color: SHEET.muted,
      align: 'center',
    });
  });
  doc.paragraph(x + 14, baseline + 20, w - 28, model.rMultiple.note, noteStyle);
  return h;
}

function drawLeaderPanel(doc: PdfDoc, x: number, y: number, w: number, model: AnalysisModel): number {
  const rows = model.leaders;
  const h = 44 + 16 + Math.max(rows.length, 1) * 18 + 10;
  doc.rect(x, y, w, h, { fill: SHEET.white, stroke: SHEET.line, lineWidth: 0.7, radius: 8 });
  doc.text(x + 14, y + 12, 'Symbol leaderboard', { font: 'bold', size: 10.5, color: SHEET.ink });
  doc.text(x + 14, y + 26, 'Where the profit comes from', { size: 7.4, color: SHEET.muted });
  const colSymbol = x + 14;
  const colTrackLeft = x + 58;
  const colTrackRight = x + w - 150;
  const colTrades = x + w - 124;
  const colWin = x + w - 84;
  const colNet = x + w - 14;
  eyebrow(doc, colSymbol, y + 44, 'Symbol', SHEET.muted);
  eyebrow(doc, colTrackLeft, y + 44, 'Share of trades', SHEET.muted);
  eyebrow(doc, colTrades, y + 44, 'Trades', SHEET.muted);
  eyebrow(doc, colWin, y + 44, 'Win', SHEET.muted);
  eyebrow(doc, colNet, y + 44, 'Net', SHEET.muted, 'right');
  if (!rows.length) {
    doc.text(x + 14, y + 62, 'No symbols traded in this period.', { size: 8.4, color: SHEET.muted });
    return h;
  }
  rows.forEach((row, index) => {
    const rowY = y + 62 + index * 18;
    doc.line(x + 14, rowY - 5, x + w - 14, rowY - 5, { color: SHEET.hairline, width: 0.7 });
    doc.text(colSymbol, rowY, row.symbol, { font: 'monoBold', size: 8.2, color: SHEET.ink });
    const trackW = colTrackRight - colTrackLeft;
    doc.rect(colTrackLeft, rowY + 1.2, trackW, 6, { fill: SHEET.hairline, radius: 3 });
    doc.rect(colTrackLeft, rowY + 1.2, Math.max(3, (row.barPct / 100) * trackW), 6, {
      fill: row.positive ? SHEET.greenBright : SHEET.redBright,
      radius: 3,
    });
    doc.text(colTrades, rowY, String(row.count), { font: 'mono', size: 7.8, color: SHEET.body });
    doc.text(colWin, rowY, `${Math.round(row.winRate)}%`, { font: 'mono', size: 7.8, color: SHEET.body });
    doc.text(colNet, rowY, pdfMoney(row.net, true, 0), {
      font: 'monoBold',
      size: 7.8,
      color: row.positive ? SHEET.green : SHEET.red,
      align: 'right',
    });
  });
  return h;
}

function drawInsights(doc: PdfDoc, x: number, y: number, w: number, model: AnalysisModel): number {
  const gap = 8;
  const cardW = (w - gap * 2) / 3;
  const toneColor: Record<string, string> = { accent: '#0e7490', amber: SHEET.amber, green: SHEET.green };
  const bodyStyle: TextStyle = { size: 7.4, color: SHEET.body, lineHeight: 10.6 };
  const titleHeights = model.insights.map((insight) =>
    doc.paragraphHeight(insight.title, cardW - 20, { font: 'bold', size: 9, lineHeight: 12 }),
  );
  const bodyHeights = model.insights.map((insight) => doc.paragraphHeight(insight.body, cardW - 20, bodyStyle));
  const h = 12 + 12 + Math.max(...titleHeights, 12) + 5 + Math.max(...bodyHeights, 10) + 12;
  model.insights.forEach((insight, index) => {
    const cardX = x + index * (cardW + gap);
    doc.rect(cardX, y, cardW, h, { fill: SHEET.soft, stroke: SHEET.line, lineWidth: 0.6, radius: 7 });
    eyebrow(doc, cardX + 10, y + 10, insight.tag, toneColor[insight.tone] ?? SHEET.muted);
    const afterTitle = doc.paragraph(cardX + 10, y + 23, cardW - 20, insight.title, {
      font: 'bold',
      size: 9,
      color: SHEET.ink,
      lineHeight: 12,
    });
    doc.paragraph(cardX + 10, afterTitle + 4, cardW - 20, insight.body, bodyStyle);
  });
  return h;
}

/** Draws the analysis sheet; the probe pass measures pages before footers are stamped. */
function renderAnalysisPdf(model: AnalysisModel, logo: PdfImage | null, pageTotal: number | null): PdfDoc {
  const doc = new PdfDoc({
    width: A4.width,
    height: A4.height,
    title: `Vault Trade - All-Time Analysis - ${model.rangeTitle}`,
  });
  const dateLabel = longDateLabel();
  const footerLeft = `All-Time Analysis · ${model.rangeTitle} · ${dateLabel}`;
  const footerRight = 'Made by AS Works';
  const drawFooter = () => sheetFooter(doc, footerLeft, pageFooterRight(footerRight, doc.pageCount, pageTotal));
  let y = brandHeader(doc, 'All-time analysis', logo);
  const newPage = () => {
    drawFooter();
    doc.addPage();
    y = brandHeader(doc, 'All-time analysis', logo);
  };
  const ensure = (height: number) => {
    if (y + height > BOTTOM_LIMIT) newPage();
  };

  // Title block.
  y += 6;
  eyebrow(doc, SHEET.margin, y, 'Lifetime performance', SHEET.muted);
  y += 14;
  doc.text(SHEET.margin, y, 'All-Time Analysis', { font: 'bold', size: 24, color: SHEET.ink });
  const edgeText = model.edgeLabel;
  const edgeW = doc.measure(edgeText, 'bold', 7.6) + 16;
  doc.rect(CONTENT_RIGHT - edgeW, y + 3, edgeW, 18, { fill: '#e0f5f9', radius: 5 });
  doc.text(CONTENT_RIGHT - edgeW / 2, y + 8, edgeText, {
    font: 'bold',
    size: 7.6,
    color: '#0e7490',
    align: 'center',
  });
  y += 30;
  const intro =
    model.range === 'all'
      ? 'Every trade you have ever recorded, distilled into edge, risk, rhythm and where your money is made.'
      : `The last ${model.rangeTitle.toLowerCase()} of trading, distilled into edge, risk, rhythm and where your money is made.`;
  y = doc.paragraph(SHEET.margin, y, CONTENT_WIDTH - 30, intro, {
    size: 9.5,
    color: SHEET.muted,
    lineHeight: 13.5,
  });
  y += 12;

  // Showing panel with the export range.
  {
    const panelH = 40;
    doc.rect(SHEET.margin, y, CONTENT_WIDTH, panelH, {
      fill: SHEET.soft,
      stroke: SHEET.line,
      lineWidth: 0.7,
      radius: 8,
    });
    eyebrow(doc, SHEET.margin + 14, y + 8, 'Showing', SHEET.muted);
    doc.text(SHEET.margin + 14, y + 19, model.showing, { font: 'bold', size: 11, color: SHEET.ink });
    y += panelH + 8;
  }

  // KPI grid: 4 x 3.
  {
    const gap = 8;
    const cellW = (CONTENT_WIDTH - gap * 3) / 4;
    const cellH = 59;
    for (let row = 0; row < 3; row += 1) {
      ensure(cellH + gap);
      for (let col = 0; col < 4; col += 1) {
        const kpi = model.kpis[row * 4 + col];
        if (kpi) drawKpi(doc, SHEET.margin + col * (cellW + gap), y, cellW, cellH, kpi);
      }
      y += cellH + gap;
    }
    y += 1;
  }

  // Equity curve.
  ensure(206);
  y += drawEquityPanel(doc, SHEET.margin, y, CONTENT_WIDTH, model);
  y += 8;

  // Outcome mix + streaks.
  {
    const outcomeW = 196;
    const gap = 10;
    const streaksW = CONTENT_WIDTH - outcomeW - gap;
    const rowH = 152;
    ensure(rowH);
    drawOutcomePanel(doc, SHEET.margin, y, outcomeW, rowH, model);
    drawStreaksPanel(doc, SHEET.margin + outcomeW + gap, y, streaksW, rowH, model);
    y += rowH + 10;
  }

  // Month by month.
  ensure(152);
  y += drawMonthlyPanel(doc, SHEET.margin, y, CONTENT_WIDTH, model);
  y += 10;

  // Day of week + time of day.
  {
    const gap = 10;
    const colW = (CONTENT_WIDTH - gap) / 2;
    const weekdaysNoteH = doc.paragraphHeight(model.weekdays.note, colW - 28, { size: 7.1, lineHeight: 10.4 });
    const timeNoteH = doc.paragraphHeight(model.timeOfDay.note, colW - 28, { size: 7.1, lineHeight: 10.4 });
    const weekdaysH = 38 + model.weekdays.rows.length * 17 + 4 + weekdaysNoteH + 10;
    const timeH = 38 + model.timeOfDay.rows.length * 17 + 4 + timeNoteH + 10;
    const rowH = Math.max(weekdaysH, timeH);
    ensure(rowH);
    drawBucketPanel(
      doc,
      SHEET.margin,
      y,
      colW,
      'Day of week',
      'Net P&L and win rate',
      model.weekdays.rows,
      model.weekdays.note,
    );
    drawBucketPanel(
      doc,
      SHEET.margin + colW + gap,
      y,
      colW,
      'Time of day',
      'When your edge shows up',
      model.timeOfDay.rows,
      model.timeOfDay.note,
    );
    y += rowH + 10;
  }

  // R-multiple distribution + symbol leaderboard.
  {
    const gap = 10;
    const leftW = (CONTENT_WIDTH - gap) * (1 / 2.4);
    const rightW = CONTENT_WIDTH - gap - leftW;
    const leftH = 44 + 96 + doc.paragraphHeight(model.rMultiple.note, leftW - 28, { size: 7.1, lineHeight: 10.4 }) + 12;
    const rightH = 44 + 16 + Math.max(model.leaders.length, 1) * 18 + 10;
    ensure(Math.max(leftH, rightH));
    drawRPanel(doc, SHEET.margin, y, leftW, model);
    drawLeaderPanel(doc, SHEET.margin + leftW + gap, y, rightW, model);
    y += Math.max(leftH, rightH) + 10;
  }

  // Insights.
  {
    const bodyStyle: TextStyle = { size: 7.4, color: SHEET.body, lineHeight: 10.6 };
    const cardW = (CONTENT_WIDTH - 16) / 3;
    const h =
      12 +
      12 +
      Math.max(
        ...model.insights.map((insight) =>
          doc.paragraphHeight(insight.title, cardW - 20, { font: 'bold', size: 9, lineHeight: 12 }),
        ),
        12,
      ) +
      5 +
      Math.max(...model.insights.map((insight) => doc.paragraphHeight(insight.body, cardW - 20, bodyStyle)), 10) +
      12;
    ensure(h);
    y += drawInsights(doc, SHEET.margin, y, CONTENT_WIDTH, model);
  }

  drawFooter();
  return doc;
}

/** Builds the All-Time Analysis PDF for the selected range. */
export function buildAnalysisPdf(model: AnalysisModel, logo: PdfImage | null): Uint8Array {
  const probe = renderAnalysisPdf(model, logo, null);
  if (probe.pageCount <= 1) return probe.build();
  return renderAnalysisPdf(model, logo, probe.pageCount).build();
}

