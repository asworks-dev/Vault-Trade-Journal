/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { contextBridge, ipcRenderer } from 'electron';
import type { Settings, Trade, VaultApi } from '../shared/types';

const api: VaultApi = {
  bootstrap: () => ipcRenderer.invoke('vt:bootstrap'),
  saveJournal: (trades: Trade[]) => ipcRenderer.invoke('vt:journal:save', trades),
  exportJournal: () => ipcRenderer.invoke('vt:journal:export'),
  importJournal: () => ipcRenderer.invoke('vt:journal:import'),
  importJournalPayload: (payload) => ipcRenderer.invoke('vt:journal:import-payload', payload),
  attachScreenshots: (dataUrls: string[]) => ipcRenderer.invoke('vt:journal:screenshots', dataUrls),
  saveSettings: (settings: Settings) => ipcRenderer.invoke('vt:settings:save', settings),
  openDataFolder: () => ipcRenderer.invoke('vt:open-data'),
};

contextBridge.exposeInMainWorld('vaultTrade', api);
