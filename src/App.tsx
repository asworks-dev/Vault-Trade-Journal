/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useEffect, useState } from 'react';
import { ShieldCheck } from 'lucide-react';
import { Header } from './components/Header';
import { Sidebar, type Route } from './components/Sidebar';
import { StatusBar } from './components/StatusBar';
import { ToastHost } from './components/ToastHost';
import { useVault } from './store';
import { ConsistencyView } from './views/ConsistencyView';
import { JournalView } from './views/JournalView';
import { SettingsView } from './views/SettingsView';

export default function App() {
  const { ready, error, settings } = useVault();
  const [route, setRoute] = useState<Route>('journal');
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
    setRoute('journal');
  };

  return (
    <div className="app-shell">
      <Sidebar
        route={route}
        collapsed={collapsed}
        onToggle={() => setCollapsed((value) => !value)}
        onNavigate={setRoute}
      />
      <div className="app-main">
        <Header route={route} />
        <main className="app-content">
          {route === 'journal' ? (
            <JournalView jump={journalJump} onJumpConsumed={() => setJournalJump(null)} />
          ) : null}
          {route === 'consistency' ? <ConsistencyView onOpenDay={openJournalDay} /> : null}
          {route === 'settings' ? <SettingsView /> : null}
        </main>
        <StatusBar />
      </div>
      <ToastHost />
    </div>
  );
}
