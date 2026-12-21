/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* Shared contracts between the Electron main process, preload bridge and renderer.
   Journal-only build: no broker, strategy, screener or recovery contracts. */

import type { Strategy } from './playbook';
import type { ReminderFiredEvent } from './reminders';
import type { SyncState } from './syncState';
import type { VaultFolderPayload, VaultTransferResult } from './vaultTransfer';
import type { WatchItem } from './watchlist';

export type Theme = 'dark' | 'light';
export type RuntimeMode = 'native' | 'preview';

export interface Trade {
  id: string;
  date: string; // YYYY-MM-DD
  symbol: string;
  entryPrice: number;
  /** Derived from the highest take profit; kept for journal compatibility. */
  exitPrice: number;
  stopLoss?: number;
  takeProfits?: number[];
  /** Shares that actually filled at each take profit, in the same order. */
  filledTargets?: number[];
  shares?: number;
  entryTime?: string; // HH:MM
  exitTime?: string; // HH:MM
  result: number; // Net dollar result, already signed
  percentage?: number; // Share of the available move captured
  /** Planned risk/reward for this trade, canonical `risk:reward` (e.g. `1:2`). */
  rr?: string;
  notes: string;
  /** Every image attached to this trade, in the order it was added. */
  screenshots?: string[]; // Local vt-media URLs in the desktop app, data URLs in preview
}

export interface JournalData {
  trades: Trade[];
  updatedAt: string;
}

export interface JournalFolderDocument {
  format: 'vault-trade.journal.folder';
  version: number;
  exportedAt: string;
  updatedAt: string;
  trades: Trade[];
}

export interface ScreenshotAttachment {
  url: string;
}

export interface Settings {
  theme: Theme;
  currency: string; // ISO 4217 code, e.g. USD, EUR, CHF
  /** Show the Watchlist page in the sidebar. Stored stocks are kept when off. */
  watchlist: boolean;
  /** Stock symbols saved in the trade ticket for one-click reuse. */
  savedSymbols: string[];
}

export interface Bootstrap {
  mode: RuntimeMode;
  appVersion: string;
  dataDir: string;
  journal: JournalData;
  settings: Settings;
  strategies: Strategy[];
  watchlist: WatchItem[];
}

/** Outcome of writing an exported PDF. */
export interface PdfSaveResult {
  saved: boolean;
  canceled?: boolean;
  path?: string;
}

export interface VaultApi {
  bootstrap(): Promise<Bootstrap>;
  saveJournal(trades: Trade[]): Promise<JournalData>;
  /** Writes one ZIP with every page: journal, playbook, watchlist, screenshots and settings. */
  exportVault(): Promise<VaultTransferResult>;
  /** Merges a backup ZIP chosen from disk into this vault. */
  importVault(): Promise<VaultTransferResult>;
  /** Merges a backup ZIP dropped onto the window (base64 text). */
  importVaultZip(base64: string): Promise<VaultTransferResult>;
  /** Merges an exported folder dropped onto the window (legacy folder format). */
  importVaultFolder(payload: VaultFolderPayload): Promise<VaultTransferResult>;
  attachScreenshots(dataUrls: string[]): Promise<ScreenshotAttachment[]>;
  saveSettings(settings: Settings): Promise<Settings>;
  openDataFolder(): Promise<void>;
  saveStrategies(strategies: Strategy[]): Promise<Strategy[]>;
  saveWatchlist(items: WatchItem[]): Promise<WatchItem[]>;
  /** Writes a generated PDF file. Preview downloads it; desktop opens a save dialog. */
  savePdf(fileName: string, data: Uint8Array): Promise<PdfSaveResult>;
  /** Returns a data URL for a stored image so it can be embedded in a PDF. */
  readImage(url: string): Promise<string>;
  /** Same-network sync: opens the temporary listener and starts discovery beacons. */
  syncStartLan(syncSettings: boolean): Promise<SyncState>;
  /** Same-network sync: selects one discovered device (mutual selection follows). */
  syncSelectPeer(deviceId: string): Promise<void>;
  /** QR invite: Start opens a 5-minute session and returns the QR payload. */
  syncStartQrHost(syncSettings: boolean): Promise<SyncState>;
  /** QR host: accepts or rejects the guest that scanned the QR. */
  syncConfirmGuest(accept: boolean): Promise<void>;
  /** QR guest: validates and joins the invite encoded in a scanned QR. */
  syncScanQr(payload: string): Promise<void>;
  /** Stops any running sync session and wipes its credentials. */
  syncCancel(): Promise<void>;
  syncReset(): Promise<void>;
  syncGetState(): Promise<SyncState>;
  /** Subscribes to sync state updates; returns the unsubscribe function. */
  onSyncState(listener: (state: SyncState) => void): () => void;
  /** Subscribes to reminders fired by the main process; returns the unsubscribe function. */
  onReminderFired(listener: (event: ReminderFiredEvent) => void): () => void;
  /** Fires whenever the app shows a system notification, so the UI can play its sound. */
  onNotificationSound(listener: () => void): () => void;
  /** Shows a test reminder notification through the real alert path. */
  showTestReminder(): Promise<{ ok: boolean; error?: string }>;
  /** Loads the built-in sample vault (December 2026, 3 strategies, 6 stocks). */
  loadDemoData(): Promise<VaultTransferResult>;
  /** Deletes every vault document, screenshot and preference on this device. */
  deleteAllData(): Promise<VaultTransferResult>;
}
