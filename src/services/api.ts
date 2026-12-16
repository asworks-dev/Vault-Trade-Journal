/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import type { VaultApi } from '../../shared/types';
import { createPreviewApi } from './previewApi';

let instance: VaultApi | null = null;

export function getApi(): VaultApi {
  if (!instance) {
    instance = window.vaultTrade ?? createPreviewApi();
  }
  return instance;
}

export function isNativeRuntime(): boolean {
  return Boolean(window.vaultTrade);
}
