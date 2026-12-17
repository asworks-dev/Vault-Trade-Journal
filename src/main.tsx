/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { createRoot } from 'react-dom/client';
import App from './App';
import { VaultProvider } from './store';
import './styles.css';
import './styles-round2.css';
import './styles-consistency.css';
import './styles-polish.css';
import './styles-select.css';
import './styles-playbook.css';
import './styles-analysis.css';
import './styles-watchlist.css';
import './styles-sync.css';

const container = document.getElementById('root');
if (!container) throw new Error('Root container missing');

// The last theme is applied before the first render, so a dark desk never
// flashes light while the journal is still opening.
try {
  if (window.localStorage.getItem('vt122.theme') === 'dark') {
    document.documentElement.dataset.theme = 'dark';
  }
} catch {
  /* index.html already declares the light default. */
}

createRoot(container).render(
  <VaultProvider>
    <App />
  </VaultProvider>,
);
