/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import brandMonogram from '../../assets/monogram-dark.png';
import { SHEET } from './kit';
import type { PdfImage } from './pdfWriter';

function loadHtmlImage(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const image = new Image();
    image.decoding = 'async';
    image.onload = () => resolve(image);
    image.onerror = () => reject(new Error('The image could not be decoded.'));
    image.src = src;
  });
}

async function toPdfJpeg(dataUrl: string): Promise<PdfImage | null> {
  const image = await loadHtmlImage(dataUrl);
  const sourceW = image.naturalWidth || image.width;
  const sourceH = image.naturalHeight || image.height;
  if (!sourceW || !sourceH) return null;
  const maxDim = 1400;
  const scale = Math.min(1, maxDim / Math.max(sourceW, sourceH));
  const width = Math.max(1, Math.round(sourceW * scale));
  const height = Math.max(1, Math.round(sourceH * scale));
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const context = canvas.getContext('2d');
  if (!context) return null;
  // JPEG has no alpha channel: flatten transparent charts onto white paper.
  context.fillStyle = '#ffffff';
  context.fillRect(0, 0, width, height);
  context.drawImage(image, 0, 0, width, height);
  const jpegUrl = canvas.toDataURL('image/jpeg', 0.86);
  const base64 = jpegUrl.slice(jpegUrl.indexOf(',') + 1);
  if (!base64) return null;
  const binary = atob(base64);
  const data = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) data[index] = binary.charCodeAt(index);
  return { data, width, height };
}

/**
 * Resolves every image reference (embedded data URL or stored vault image) to
 * JPEG bytes for the PDF writer. References that cannot be read are skipped.
 */
export async function loadPdfImages(
  urls: string[],
  readImage: (url: string) => Promise<string | null>,
): Promise<Map<string, PdfImage>> {
  const result = new Map<string, PdfImage>();
  const unique = [...new Set(urls.filter(Boolean))];
  for (const url of unique) {
    try {
      const dataUrl = url.startsWith('data:') ? url : await readImage(url);
      if (!dataUrl) continue;
      const image = await toPdfJpeg(dataUrl);
      if (image) result.set(url, image);
    } catch {
      /* A missing or unreadable picture must not block the report. */
    }
  }
  return result;
}

function canvasToJpeg(canvas: HTMLCanvasElement, quality: number): PdfImage | null {
  const jpegUrl = canvas.toDataURL('image/jpeg', quality);
  const base64 = jpegUrl.slice(jpegUrl.indexOf(',') + 1);
  if (!base64) return null;
  const binary = atob(base64);
  const data = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) data[index] = binary.charCodeAt(index);
  return { data, width: canvas.width, height: canvas.height };
}

/**
 * The real Vault Trade monogram (white mark) flattened onto the dark badge
 * colour for the PDF header. Returns null when the artwork cannot be read;
 * the header then shows the plain badge instead of a placeholder glyph.
 */
export async function loadPdfLogo(): Promise<PdfImage | null> {
  try {
    const image = await loadHtmlImage(brandMonogram);
    const sourceW = image.naturalWidth || image.width;
    const sourceH = image.naturalHeight || image.height;
    if (!sourceW || !sourceH) return null;
    // 2x the drawn badge width keeps the mark sharp in print and on screen.
    const width = 352;
    const height = Math.round((width * sourceH) / sourceW);
    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    const context = canvas.getContext('2d');
    if (!context) return null;
    context.fillStyle = SHEET.ink;
    context.fillRect(0, 0, width, height);
    context.drawImage(image, 0, 0, width, height);
    return canvasToJpeg(canvas, 0.94);
  } catch {
    return null;
  }
}
