/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* QR rendering and decoding for the in-app scanner. Codes are always drawn
   dark-on-white (even in the dark theme) so any phone camera or the other
   device's scanner reads them reliably. */
import qrcode from 'qrcode-generator';
import jsQR from 'jsqr';

const QUIET_ZONE_MODULES = 4;
const MAX_UPLOAD_BYTES = 12 * 1024 * 1024;
const MAX_DECODE_SIDE = 1000;

/** Draws `text` into the canvas at a whole-pixel module size. */
export function renderQr(canvas: HTMLCanvasElement, text: string, pixelSize = 420): void {
  const qr = qrcode(0, 'M');
  qr.addData(text);
  qr.make();
  const count = qr.getModuleCount();
  const total = count + QUIET_ZONE_MODULES * 2;
  const cell = Math.max(1, Math.floor(pixelSize / total));
  const size = cell * total;
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('The QR canvas is not available.');
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, size, size);
  ctx.fillStyle = '#000000';
  for (let row = 0; row < count; row += 1) {
    for (let col = 0; col < count; col += 1) {
      if (qr.isDark(row, col)) {
        ctx.fillRect(
          (col + QUIET_ZONE_MODULES) * cell,
          (row + QUIET_ZONE_MODULES) * cell,
          cell,
          cell,
        );
      }
    }
  }
}

function decodeImageData(data: ImageData): string | null {
  if (!data || data.width <= 0 || data.height <= 0) return null;
  try {
    const found = jsQR(data.data, data.width, data.height, { inversionAttempts: 'attemptBoth' });
    return found?.data ?? null;
  } catch {
    return null;
  }
}

function drawScaled(
  ctx: CanvasRenderingContext2D,
  source: CanvasImageSource,
  width: number,
  height: number,
): { width: number; height: number } {
  const scale = Math.min(1, MAX_DECODE_SIDE / Math.max(width, height));
  const w = Math.max(1, Math.round(width * scale));
  const h = Math.max(1, Math.round(height * scale));
  ctx.canvas.width = w;
  ctx.canvas.height = h;
  ctx.drawImage(source, 0, 0, w, h);
  return { width: w, height: h };
}

/** Decodes a QR code from the current frame of a video or canvas. */
export function decodeQrFrame(source: HTMLVideoElement | HTMLCanvasElement): string | null {
  const width = source instanceof HTMLVideoElement ? source.videoWidth : source.width;
  const height = source instanceof HTMLVideoElement ? source.videoHeight : source.height;
  if (!width || !height) return null;
  const off = document.createElement('canvas');
  const ctx = off.getContext('2d', { willReadFrequently: true });
  if (!ctx) return null;
  const size = drawScaled(ctx, source, width, height);
  return decodeImageData(ctx.getImageData(0, 0, size.width, size.height));
}

/** Decodes a QR code from a saved image file chosen in the scanner. */
export async function decodeQrFile(file: File): Promise<string | null> {
  if (!file.type.startsWith('image/')) {
    throw new Error('Choose a PNG, JPEG or WebP image of the QR code.');
  }
  if (file.size <= 0 || file.size > MAX_UPLOAD_BYTES) {
    throw new Error('That image is empty or too large to read.');
  }
  const bitmap = await createImageBitmap(file).catch(() => null);
  if (!bitmap) throw new Error('That image could not be read.');
  try {
    const off = document.createElement('canvas');
    const ctx = off.getContext('2d', { willReadFrequently: true });
    if (!ctx) throw new Error('The image scanner is not available.');
    const size = drawScaled(ctx, bitmap, bitmap.width, bitmap.height);
    return decodeImageData(ctx.getImageData(0, 0, size.width, size.height));
  } finally {
    bitmap.close();
  }
}
