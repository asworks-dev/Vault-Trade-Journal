/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { ChevronRight, Moon, Sun } from 'lucide-react';
import type { Route } from './Sidebar';
import { useVault } from '../store';

const TITLES: Record<Route, string> = {
  journal: 'Trading Journal',
  consistency: 'Consistency',
  settings: 'Settings',
};

interface HeaderProps {
  route: Route;
}

export function Header({ route }: HeaderProps) {
  const { settings, actions } = useVault();
  const dark = settings.theme === 'dark';

  return (
    <header className="app-header">
      <div className="breadcrumb">
        <span>Vault Trade</span>
        <ChevronRight size={12} />
        <strong>{TITLES[route]}</strong>
      </div>

      <div className="header-actions">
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
