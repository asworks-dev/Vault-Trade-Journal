/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useCallback, useEffect, useState } from 'react';
import { ShieldCheck } from 'lucide-react';
import { Header } from './components/Header';
import { ReminderHost } from './components/ReminderHost';
import { Sidebar, type Route } from './components/Sidebar';
import { StatusBar } from './components/StatusBar';
import { SyncModal } from './components/SyncModal';
import { ToastHost } from './components/ToastHost';
import { getApi } from './services/api';
import { useVault } from './store';
import { AllTimeAnalysisView } from './views/AllTimeAnalysisView';
import { ConsistencyView } from './views/ConsistencyView';
import { JournalView } from './views/JournalView';
import { PlaybookView } from './views/PlaybookView';
import { SettingsView } from './views/SettingsView';
import { WatchlistView } from './views/WatchlistView';

export default function App() {
  const { ready, error, settings } = useVault();
  const [route, setRoute] = useState<Route>('journal');
  const [watchSymbol, setWatchSymbol] = useState<string | null>(null);
  const [syncTab, setSyncTab] = useState<'lan' | 'qr' | null>(null);
  const [journalJump, setJournalJump] = useState<{ date: string; nonce: number } | null>(null);
  const [collapsed, setCollapsed] = useState(() => {
    try {
      return window.localStorage.getItem('vt122.sidebar') === 'collapsed';
    } catch {
      return false;
    }
  });

  useEffect(() => {
    // Held back until the real settings arrive, so the default never overwrites
    // the theme the user chose on their last launch.
    if (!ready) return;
    document.documentElement.dataset.theme = settings.theme;
    try {
      window.localStorage.setItem('vt122.theme', settings.theme);
    } catch {
      /* Storage can be blocked; the theme still applies for this session. */
    }
  }, [ready, settings.theme]);

  useEffect(() => {
    try {
      window.localStorage.setItem('vt122.sidebar', collapsed ? 'collapsed' : 'expanded');
    } catch {
      /* Storage can be blocked; the sidebar still works for this session. */
    }
  }, [collapsed]);

  // Another device asked to sync: open the Sync dialog so the approval card
  // (Accept & sync) is on screen even if the dialog was closed before.
  useEffect(() => {
    return getApi().onSyncState((state) => {
      if (state.phase !== 'confirming') return;
      setSyncTab((current) => current ?? (state.mode === 'qr' ? 'qr' : 'lan'));
    });
  }, []);

  // The Watchlist page leaves the app when its Settings toggle is off.
  useEffect(() => {
    if (ready && !settings.watchlist && route === 'watchlist') {
      setRoute('journal');
      setWatchSymbol(null);
    }
  }, [ready, settings.watchlist, route]);

  const handleWatchDetail = useCallback((symbol: string | null) => {
    setWatchSymbol(symbol);
  }, []);

  const navigate = (next: Route) => {
    if (next !== 'watchlist') setWatchSymbol(null);
    setRoute(next);
  };

  if (error) {
    return (
      <div className="splash">
        <div className="splash-inner">
          <span className="brand-mark brand-mark-xl">
            <ShieldCheck size={26} />
          </span>
          <h1>The journal could not open</h1>
          <p>{error}</p>
          <button className="btn btn-primary" onClick={() => window.location.reload()}>
            Retry
          </button>
          <span className="maker-mark splash-maker">Made by AS Works</span>
        </div>
      </div>
    );
  }

  if (!ready) {
    return (
      <div className="splash">
        <div className="splash-inner">
          <span className="brand-mark brand-mark-xl">
            <ShieldCheck size={26} />
          </span>
          <h1>Vault Trade</h1>
          <p>Opening the local trading journal…</p>
          <span className="splash-loader" />
          <span className="maker-mark splash-maker">Made by AS Works</span>
        </div>
      </div>
    );
  }

  const openJournalDay = (date: string) => {
    setJournalJump({ date, nonce: Date.now() });
    setWatchSymbol(null);
    setRoute('journal');
  };

  return (
    <div className="app-shell">
      <Sidebar
        route={route}
        collapsed={collapsed}
        onToggle={() => setCollapsed((value) => !value)}
        onNavigate={navigate}
      />
      <div className="app-main">
        <Header
          route={route}
          watchSymbol={route === 'watchlist' ? watchSymbol : null}
          onOpenSync={setSyncTab}
        />
        <main className="app-content">
          {route === 'journal' ? (
            <JournalView jump={journalJump} onJumpConsumed={() => setJournalJump(null)} />
          ) : null}
          {route === 'playbook' ? <PlaybookView /> : null}
          {route === 'consistency' ? <ConsistencyView onOpenDay={openJournalDay} /> : null}
          {route === 'analysis' ? <AllTimeAnalysisView /> : null}
          {route === 'watchlist' && settings.watchlist ? (
            <WatchlistView onDetailChange={handleWatchDetail} />
          ) : null}
          {route === 'settings' ? <SettingsView /> : null}
        </main>
        <StatusBar />
      </div>
      <ToastHost />
      <ReminderHost />
      {syncTab ? <SyncModal initialTab={syncTab} onClose={() => setSyncTab(null)} /> : null}
    </div>
  );
}
