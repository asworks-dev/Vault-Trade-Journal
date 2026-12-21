/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/*
 * Demo content for the browser preview (npm run dev:web). It is used only when
 * the preview has no saved data in localStorage yet, so every page can be
 * reviewed with realistic numbers. The desktop app loads the same sample rows
 * only when the user chooses "Load sample data" in Settings.
 */
import { buildDemoRows } from '../../shared/demoData';

export interface PreviewDemoState {
  journal: unknown;
  settings: { theme: 'dark' | 'light'; currency: string; watchlist: boolean; savedSymbols: string[] };
  strategies: unknown;
  watchlist: unknown;
}

const rows = buildDemoRows(new Date());

export const PREVIEW_DEMO_STATE: PreviewDemoState = {
  journal: { trades: rows.trades, updatedAt: new Date().toISOString() },
  settings: { theme: 'dark', currency: 'USD', watchlist: true, savedSymbols: ['AAPL', 'MSFT', 'NVDA'] },
  strategies: rows.strategies,
  watchlist: rows.watchlist,
};
