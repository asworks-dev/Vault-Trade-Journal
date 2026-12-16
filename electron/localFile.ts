/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import fs from 'node:fs';

/**
 * Local data is owned by one person on one machine: the trading journal,
 * its screenshots and the display preferences. The default umask makes those
 * files readable by every account on a shared machine, so they are created and
 * kept owner-only instead.
 *
 * On Windows `chmod` only toggles the read-only bit; the per-user profile ACL
 * is what protects the folder there, and the call is harmless.
 */
export const PRIVATE_FILE_MODE = 0o600;
export const PRIVATE_DIR_MODE = 0o700;

export function privateDir(dir: string): void {
  try {
    fs.mkdirSync(dir, { recursive: true, mode: PRIVATE_DIR_MODE });
    fs.chmodSync(dir, PRIVATE_DIR_MODE);
  } catch {
    /* A read-only or exotic filesystem keeps its own policy. */
  }
}

/** Tightens a file that an older build may have written with the default mode. */
export function privateFile(target: string): void {
  try {
    fs.chmodSync(target, PRIVATE_FILE_MODE);
  } catch {
    /* Missing file, Windows, or a filesystem without modes. */
  }
}

/** Atomic write (temp file + rename) with owner-only permissions. */
export function writePrivate(target: string, contents: string | Buffer): void {
  const temp = `${target}.${process.pid}.tmp`;
  try {
    fs.writeFileSync(temp, contents, { mode: PRIVATE_FILE_MODE });
    fs.renameSync(temp, target);
  } catch (error) {
    try {
      fs.unlinkSync(temp);
    } catch {
      /* The temp file was never created, or is already gone. */
    }
    throw error;
  }
  privateFile(target);
}
