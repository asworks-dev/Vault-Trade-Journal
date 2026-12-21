/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { contextBridge, ipcRenderer } from 'electron';
import type { Strategy } from '../shared/playbook';
import type { ReminderFiredEvent } from '../shared/reminders';
import type { SyncState } from '../shared/syncState';
import type { Settings, Trade, VaultApi } from '../shared/types';
import type { WatchItem } from '../shared/watchlist';

const api: VaultApi = {
  bootstrap: () => ipcRenderer.invoke('vt:bootstrap'),
  saveJournal: (trades: Trade[]) => ipcRenderer.invoke('vt:journal:save', trades),
  exportVault: () => ipcRenderer.invoke('vt:vault:export'),
  importVault: () => ipcRenderer.invoke('vt:vault:import'),
  importVaultZip: (base64) => ipcRenderer.invoke('vt:vault:import-zip', base64),
  importVaultFolder: (payload) => ipcRenderer.invoke('vt:vault:import-folder', payload),
  attachScreenshots: (dataUrls: string[]) => ipcRenderer.invoke('vt:journal:screenshots', dataUrls),
  saveSettings: (settings: Settings) => ipcRenderer.invoke('vt:settings:save', settings),
  openDataFolder: () => ipcRenderer.invoke('vt:open-data'),
  saveStrategies: (strategies: Strategy[]) => ipcRenderer.invoke('vt:strategies:save', strategies),
  saveWatchlist: (items: WatchItem[]) => ipcRenderer.invoke('vt:watchlist:save', items),
  savePdf: (fileName: string, data: Uint8Array) => ipcRenderer.invoke('vt:pdf:save', fileName, data),
  readImage: (url: string) => ipcRenderer.invoke('vt:image:read', url),
  syncStartLan: (syncSettings: boolean) => ipcRenderer.invoke('vt:sync:start-lan', syncSettings),
  syncSelectPeer: (deviceId: string) => ipcRenderer.invoke('vt:sync:select', deviceId),
  syncStartQrHost: (syncSettings: boolean) => ipcRenderer.invoke('vt:sync:start-qr', syncSettings),
  syncConfirmGuest: (accept: boolean) => ipcRenderer.invoke('vt:sync:confirm-guest', accept),
  syncScanQr: (payload: string) => ipcRenderer.invoke('vt:sync:scan-qr', payload),
  syncCancel: () => ipcRenderer.invoke('vt:sync:cancel'),
  syncReset: () => ipcRenderer.invoke('vt:sync:reset'),
  syncGetState: () => ipcRenderer.invoke('vt:sync:state'),
  onSyncState: (listener: (state: SyncState) => void) => {
    const handler = (_event: Electron.IpcRendererEvent, state: SyncState) => listener(state);
    ipcRenderer.on('vt:sync:state', handler);
    return () => ipcRenderer.removeListener('vt:sync:state', handler);
  },
  onReminderFired: (listener: (event: ReminderFiredEvent) => void) => {
    const handler = (_event: Electron.IpcRendererEvent, event: ReminderFiredEvent) => listener(event);
    ipcRenderer.on('vt:reminder:fired', handler);
    return () => ipcRenderer.removeListener('vt:reminder:fired', handler);
  },
  onNotificationSound: (listener: () => void) => {
    const handler = () => listener();
    ipcRenderer.on('vt:notification:sound', handler);
    return () => ipcRenderer.removeListener('vt:notification:sound', handler);
  },
  showTestReminder: () => ipcRenderer.invoke('vt:reminder:test'),
  loadDemoData: () => ipcRenderer.invoke('vt:demo:load'),
  deleteAllData: () => ipcRenderer.invoke('vt:vault:delete-all'),
};

contextBridge.exposeInMainWorld('vaultTrade', api);
