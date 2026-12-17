/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import {
  BookOpen,
  CalendarDays,
  LayoutGrid,
  LineChart,
  PanelLeftClose,
  PanelLeftOpen,
  Settings2,
  Star,
} from 'lucide-react';
import type { LucideIcon } from 'lucide-react';
import monogramOnDark from '../assets/monogram-dark.png';
import monogramOnLight from '../assets/monogram-light.png';
import { useVault } from '../store';

export type Route =
  | 'journal'
  | 'playbook'
  | 'consistency'
  | 'analysis'
  | 'watchlist'
  | 'settings';

interface SidebarProps {
  route: Route;
  collapsed: boolean;
  onToggle: () => void;
  onNavigate: (route: Route) => void;
}

interface NavEntry {
  id: Route;
  label: string;
  icon: LucideIcon;
  hint: string;
}

/** Sidebar order: journal, consistency, playbook, all-time analysis, watchlist. */
const PRIMARY_NAV: NavEntry[] = [
  { id: 'journal', label: 'Trading Journal', icon: CalendarDays, hint: 'Calendar & performance' },
  { id: 'consistency', label: 'Consistency', icon: LayoutGrid, hint: '365-day performance map' },
  { id: 'playbook', label: 'Playbook', icon: BookOpen, hint: 'Playbook & rules' },
  { id: 'analysis', label: 'All-Time Analysis', icon: LineChart, hint: 'All-time & range deep analysis' },
];

const WATCHLIST_NAV: NavEntry = {
  id: 'watchlist',
  label: 'Watchlist',
  icon: Star,
  hint: 'Stocks to stalk, trade or hold',
};

export function Sidebar({ route, collapsed, onToggle, onNavigate }: SidebarProps) {
  const { settings } = useVault();
  const nav = settings.watchlist ? [...PRIMARY_NAV, WATCHLIST_NAV] : PRIMARY_NAV;

  return (
    <aside className={`sidebar${collapsed ? ' is-collapsed' : ''}`}>
      <div className="sidebar-brand">
        {/* Two transparent files, one per theme: white for the dark desk,
            black for the light one. CSS shows exactly one of them. */}
        <span className="brand-mark is-logo" role="img" aria-label="Vault Trade">
          <img className="brand-logo is-on-dark" src={monogramOnDark} alt="" />
          <img className="brand-logo is-on-light" src={monogramOnLight} alt="" />
        </span>
        {!collapsed ? (
          <span className="brand-copy">
            <strong>VAULT TRADE</strong>
            <small>JOURNAL</small>
          </span>
        ) : null}
        <button
          type="button"
          className="sidebar-collapse"
          onClick={onToggle}
          title={collapsed ? 'Expand sidebar' : 'Collapse sidebar'}
          aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'}
        >
          {collapsed ? <PanelLeftOpen size={15} /> : <PanelLeftClose size={15} />}
        </button>
      </div>

      <nav className="sidebar-nav" aria-label="Workspace">
        {!collapsed ? <span className="nav-label">Workspace</span> : null}
        {nav.map((item) => {
          const Icon = item.icon;
          return (
            <button
              key={item.id}
              type="button"
              className={`nav-item${route === item.id ? ' is-active' : ''}`}
              onClick={() => onNavigate(item.id)}
              title={collapsed ? item.label : item.hint}
              aria-current={route === item.id ? 'page' : undefined}
            >
              <Icon size={17} strokeWidth={1.8} />
              {!collapsed ? <span>{item.label}</span> : null}
            </button>
          );
        })}
      </nav>

      <div className="sidebar-fill" />

      <div className="sidebar-foot">
        <button
          type="button"
          className={`sidebar-settings${route === 'settings' ? ' is-active' : ''}`}
          onClick={() => onNavigate('settings')}
          title="Settings"
          aria-label="Settings"
          aria-current={route === 'settings' ? 'page' : undefined}
        >
          <Settings2 size={17} strokeWidth={1.8} />
        </button>
      </div>
    </aside>
  );
}
