/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { prepareScreenshot } from './screenshots';

export interface AttachImagesResult {
  urls: string[];
  error: string | null;
}

/**
 * Turns picked or pasted image files into stored vault screenshots. Good images
 * are still kept when one file in the batch is bad; the error names the loss.
 */
export async function attachImageFiles(
  files: File[],
  attach: (dataUrls: string[]) => Promise<string[] | null>,
): Promise<AttachImagesResult> {
  const images = files.filter((file) => file.type.startsWith('image/'));
  if (!images.length) return { urls: [], error: 'No image files were found.' };
  const prepared: string[] = [];
  let failure: string | null = null;
  for (const file of images) {
    try {
      prepared.push(await prepareScreenshot(file));
    } catch (error) {
      failure ??= error instanceof Error ? error.message : String(error);
    }
  }
  if (!prepared.length) return { urls: [], error: failure };
  const urls = await attach(prepared);
  if (!urls) return { urls: [], error: 'The images could not be saved.' };
  return {
    urls,
    error: failure ? `${failure} ${prepared.length === 1 ? 'The other image was' : 'The other images were'} added.` : null,
  };
}
