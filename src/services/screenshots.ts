/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
const MAX_DIMENSION = 2000;
const MAX_FILE_BYTES = 20 * 1024 * 1024;
const ALLOWED_TYPES = new Set(['image/png', 'image/jpeg', 'image/webp']);

/**
 * Reads a local image, scales it down and returns a compact WebP data URL.
 * The desktop bridge turns that into a file in the local vault; preview mode
 * keeps the data URL in its browser store.
 */
export async function prepareScreenshot(file: File): Promise<string> {
  if (!ALLOWED_TYPES.has(file.type)) {
    throw new Error('Attach a PNG, JPEG, or WebP screenshot.');
  }
  if (file.size > MAX_FILE_BYTES) {
    throw new Error('That screenshot is too large. Use an image under 20 MB.');
  }

  let bitmap: ImageBitmap;
  try {
    bitmap = await createImageBitmap(file);
  } catch {
    throw new Error('That image could not be opened.');
  }

  try {
    if (!bitmap.width || !bitmap.height) throw new Error('That image has no visible content.');
    const scale = Math.min(1, MAX_DIMENSION / Math.max(bitmap.width, bitmap.height));
    const width = Math.max(1, Math.round(bitmap.width * scale));
    const height = Math.max(1, Math.round(bitmap.height * scale));
    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    const context = canvas.getContext('2d');
    if (!context) throw new Error('This system cannot process the screenshot.');
    context.drawImage(bitmap, 0, 0, width, height);
    const dataUrl = canvas.toDataURL('image/webp', 0.9);
    if (!dataUrl.startsWith('data:image/webp')) {
      throw new Error('This system cannot encode the screenshot.');
    }
    return dataUrl;
  } finally {
    bitmap.close();
  }
}
