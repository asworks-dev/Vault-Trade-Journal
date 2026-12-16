/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/* Shared contracts between the Electron main process, preload bridge and renderer.
   Journal-only build: no broker, strategy, screener or recovery contracts. */

import type { JournalTransferResult } from './journalTransfer';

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
}

export interface Bootstrap {
  mode: RuntimeMode;
  appVersion: string;
  dataDir: string;
  journal: JournalData;
  settings: Settings;
}

/** A journal folder read in the window when it is dropped onto the app. */
export interface FolderImportPayload {
  journalText: string;
  settingsText: string | null;
  media: Array<{ name: string; base64: string }>;
}

export interface VaultApi {
  bootstrap(): Promise<Bootstrap>;
  saveJournal(trades: Trade[]): Promise<JournalData>;
  /** Writes journal.json, settings.json and screenshots/ into one folder. */
  exportJournal(): Promise<JournalTransferResult>;
  /** Merges an exported journal folder chosen from disk into this one. */
  importJournal(): Promise<JournalTransferResult>;
  /** Merges an exported journal folder dropped onto the window. */
  importJournalPayload(payload: FolderImportPayload): Promise<JournalTransferResult>;
  attachScreenshots(dataUrls: string[]): Promise<ScreenshotAttachment[]>;
  saveSettings(settings: Settings): Promise<Settings>;
  openDataFolder(): Promise<void>;
}
