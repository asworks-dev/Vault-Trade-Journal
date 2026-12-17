/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { ChevronRight, Moon, QrCode, RefreshCw, Sun } from 'lucide-react';
import type { Route } from './Sidebar';
import { useVault } from '../store';

const TITLES: Record<Route, string> = {
  journal: 'Trading Journal',
  playbook: 'Playbook',
  consistency: 'Consistency',
  analysis: 'All-Time Analysis',
  watchlist: 'Watchlist',
  settings: 'Settings',
};

interface HeaderProps {
  route: Route;
  /** Open watchlist stock: the breadcrumb reads Watchlist › SYMBOL. */
  watchSymbol?: string | null;
  onOpenSync: (tab: 'lan' | 'qr') => void;
}

export function Header({ route, watchSymbol, onOpenSync }: HeaderProps) {
  const { settings, actions } = useVault();
  const dark = settings.theme === 'dark';
  const inStock = route === 'watchlist' && Boolean(watchSymbol);

  return (
    <header className="app-header">
      <div className="breadcrumb">
        <span>Vault Trade</span>
        <ChevronRight size={12} />
        {inStock ? (
          <>
            <span>Watchlist</span>
            <ChevronRight size={12} />
            <strong className="mono">{watchSymbol}</strong>
          </>
        ) : (
          <strong>{TITLES[route]}</strong>
        )}
      </div>

      <div className="header-actions">
        <button
          type="button"
          className="header-tool"
          onClick={() => onOpenSync('lan')}
          title="Sync with a device on this network"
          aria-label="Sync with a device on this network"
        >
          <RefreshCw size={14} />
          <span>Sync</span>
        </button>
        <button
          type="button"
          className="header-tool"
          onClick={() => onOpenSync('qr')}
          title="Sync with a QR invite"
          aria-label="Sync with a QR invite"
        >
          <QrCode size={14} />
          <span>QR</span>
        </button>
        <button
          type="button"
          className="header-theme"
          onClick={() => void actions.updateSettings({ theme: dark ? 'light' : 'dark' })}
          title={dark ? 'Switch to light mode' : 'Switch to dark mode'}
          aria-label={dark ? 'Switch to light mode' : 'Switch to dark mode'}
        >
          {dark ? <Sun size={15} /> : <Moon size={15} />}
        </button>
      </div>
    </header>
  );
}
