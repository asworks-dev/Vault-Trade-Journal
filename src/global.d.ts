/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { VaultApi } from '../shared/types';

declare global {
  /** Injected by Vite from package.json so the preview reports the real version. */
  const __APP_VERSION__: string;

  interface Window {
    vaultTrade?: VaultApi;
  }
}

export {};
