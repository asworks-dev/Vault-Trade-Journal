/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useEffect, useMemo, useRef, useState, type DragEvent } from 'react';
import {
  ArrowLeftRight,
  Check,
  ChevronDown,
  Coins,
  Download,
  FolderOpen,
  Moon,
  Search,
  Sun,
  Upload,
} from 'lucide-react';
import { currencyFor, searchCurrencies } from '../../shared/currencies';
import { Modal } from '../components/Overlay';
import { readDroppedJournalFolder } from '../services/folderDrop';
import { useVault } from '../store';

const VAULT_FILES = [
  { name: 'journal.json', note: 'Trades, results, RR and notes' },
  { name: 'screenshots/', note: 'Trade screenshots, saved locally' },
  { name: 'settings.json', note: 'Theme and display currency' },
];

function CurrencyPicker() {
  const { settings, actions } = useVault();
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');
  const boxRef = useRef<HTMLDivElement>(null);
  const selected = currencyFor(settings.currency);
  const results = useMemo(() => searchCurrencies(query), [query]);

  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => {
      if (boxRef.current && !boxRef.current.contains(event.target as Node)) setOpen(false);
    };
    document.addEventListener('mousedown', onDown);
    return () => document.removeEventListener('mousedown', onDown);
  }, [open]);

  const choose = (code: string) => {
    void actions.updateSettings({ currency: code });
    setOpen(false);
    setQuery('');
  };

  return (
    <div className="currency-field" ref={boxRef}>
      <button
        type="button"
        className={`currency-select${open ? ' is-open' : ''}`}
        onClick={() => setOpen((value) => !value)}
        aria-haspopup="listbox"
        aria-expanded={open}
      >
        <span className="currency-symbol">{selected.symbol.trim()}</span>
        <span className="currency-copy">
          <strong>{selected.code}</strong>
          <span>{selected.name}</span>
        </span>
        <ChevronDown size={15} className={`currency-chevron${open ? ' is-open' : ''}`} />
      </button>

      {open ? (
        <div className="currency-menu">
          <label className="currency-search">
            <Search size={14} />
            <input
              autoFocus
              value={query}
              onChange={(event) => setQuery(event.target.value)}
              placeholder="Search currency or code"
              aria-label="Search currencies"
            />
          </label>
          <div className="currency-options" role="listbox" aria-label="Currencies">
            {results.length === 0 ? (
              <span className="currency-empty">No currency matches “{query}”.</span>
            ) : (
              results.map((currency) => (
                <button
                  key={currency.code}
                  type="button"
                  role="option"
                  aria-selected={currency.code === selected.code}
                  className={`currency-option${currency.code === selected.code ? ' is-active' : ''}`}
                  onClick={() => choose(currency.code)}
                >
                  <span className="currency-symbol">{currency.symbol.trim()}</span>
                  <span className="currency-copy">
                    <strong>{currency.code}</strong>
                    <span>{currency.name}</span>
                  </span>
                  {currency.code === selected.code ? <Check size={14} /> : null}
                </button>
              ))
            )}
          </div>
        </div>
      ) : null}
    </div>
  );
}

function ImportFolderDialog({ onClose }: { onClose: () => void }) {
  const { actions } = useVault();
  const [dragging, setDragging] = useState(false);
  const [busy, setBusy] = useState(false);

  const browse = async () => {
    if (busy) return;
    setBusy(true);
    try {
      await actions.importJournal();
      onClose();
    } finally {
      setBusy(false);
    }
  };

  const handleDrop = async (event: DragEvent<HTMLDivElement>) => {
    event.preventDefault();
    setDragging(false);
    if (busy) return;
    setBusy(true);
    try {
      const payload = await readDroppedJournalFolder(event.dataTransfer);
      if (!payload) {
        actions.notify('Drop the exported journal folder itself, not a file inside it.', 'error');
        return;
      }
      await actions.importJournalPayload(payload);
      onClose();
    } catch (error) {
      actions.notify(error instanceof Error ? error.message : String(error), 'error');
    } finally {
      setBusy(false);
    }
  };

  return (
    <Modal
      title="Import journal folder"
      subtitle="Restore the trades, screenshots and settings from an export."
      onClose={busy ? () => undefined : onClose}
      className="import-modal"
    >
      <div
        className={`import-dropzone${dragging ? ' is-dragging' : ''}${busy ? ' is-busy' : ''}`}
        role="button"
        tabIndex={0}
        onClick={() => void browse()}
        onKeyDown={(event) => {
          if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            void browse();
          }
        }}
        onDragOver={(event) => {
          event.preventDefault();
          event.dataTransfer.dropEffect = 'copy';
          setDragging(true);
        }}
        onDragLeave={(event) => {
          if (event.currentTarget.contains(event.relatedTarget as Node | null)) return;
          setDragging(false);
        }}
        onDrop={(event) => void handleDrop(event)}
      >
        <span className="import-dropzone-icon">
          <Upload size={20} />
        </span>
        <strong>
          {busy
            ? 'Reading the folder…'
            : dragging
              ? 'Drop the folder'
              : 'Drop the exported journal folder here'}
        </strong>
        <span>or click to choose a folder</span>
      </div>
      <div className="import-modal-foot">
        <button type="button" className="btn btn-ghost" onClick={onClose} disabled={busy}>
          Cancel
        </button>
      </div>
    </Modal>
  );
}

export function SettingsView() {
  const { settings, mode, appVersion, dataDir, journal, actions } = useVault();
  const screenshots = journal.trades.reduce(
    (total, trade) => total + (trade.screenshots?.length ?? 0),
    0,
  );
  const [importOpen, setImportOpen] = useState(false);

  return (
    <div className="page settings-page">
      <div className="page-head">
        <div>
          <span className="eyebrow">Preferences</span>
          <h1>Settings</h1>
          <p>Appearance, display currency and the local journal that backs the desk.</p>
        </div>
        <span className="pill pill-quiet">{mode === 'preview' ? 'Preview' : 'Desktop'}</span>
      </div>

      <div className="settings-stack">
        <section className="card">
          <header className="card-head">
            <div>
              <h2>Appearance</h2>
              <p>High-contrast terminal or ergonomic light workspace.</p>
            </div>
          </header>
          <div className="appearance-body">
            <div className="theme-toggle" role="group" aria-label="Theme">
              <button
                type="button"
                className={`theme-choice${settings.theme === 'dark' ? ' is-active' : ''}`}
                onClick={() => void actions.updateSettings({ theme: 'dark' })}
                aria-pressed={settings.theme === 'dark'}
              >
                <Moon size={14} />
                Dark
              </button>
              <button
                type="button"
                className={`theme-choice${settings.theme === 'light' ? ' is-active' : ''}`}
                onClick={() => void actions.updateSettings({ theme: 'light' })}
                aria-pressed={settings.theme === 'light'}
              >
                <Sun size={14} />
                Light
              </button>
            </div>
            <p className="fineprint">Applied instantly and saved to settings.json.</p>
          </div>
        </section>

        <section className="card">
          <header className="card-head">
            <div>
              <h2>Display currency</h2>
              <p>The currency every result, metric and journal total is labelled in.</p>
            </div>
            <span className="pill pill-quiet">
              <Coins size={12} /> {settings.currency}
            </span>
          </header>
          <div className="currency-body">
            <CurrencyPicker />
            <p className="fineprint">
              Amounts are labelled, never converted; this applies to the journal, metrics and trade
              inspector instantly.
            </p>
          </div>
        </section>

        <section className="card">
          <header className="card-head">
            <div>
              <h2>Local data vault</h2>
              <p>The journal documents on this machine. No cloud sync.</p>
            </div>
            <button
              type="button"
              className="btn btn-secondary btn-sm"
              onClick={() => void actions.openDataFolder()}
              disabled={mode === 'preview'}
              title={mode === 'preview' ? 'Available in the desktop build' : 'Open the vault folder'}
            >
              <FolderOpen size={13} />
              Open folder
            </button>
          </header>
          <div className="data-path">
            <span className="muted-xs">Location</span>
            <code>{dataDir || 'Desktop app data folder'}</code>
          </div>
          <div className="vault-files">
            {VAULT_FILES.map((file) => (
              <div key={file.name} className="vault-file">
                <span className="vault-file-name mono">{file.name}</span>
                <span>{file.note}</span>
              </div>
            ))}
          </div>
          {mode === 'preview' ? (
            <p className="fineprint">
              Preview mode persists to browser localStorage. The desktop build writes these
              documents to the app data directory.
            </p>
          ) : null}
        </section>

        <section className="card transfer-card">
          <header className="card-head">
            <div>
              <h2>Move the trading journal</h2>
              <p>Export this journal, or bring one back from another machine.</p>
            </div>
            <span className="pill pill-quiet">
              <ArrowLeftRight size={12} />
              {journal.trades.length} trade{journal.trades.length === 1 ? '' : 's'} · {screenshots}{' '}
              screenshot{screenshots === 1 ? '' : 's'}
            </span>
          </header>
          <div className="transfer-simple">
            <button
              type="button"
              className="btn btn-secondary"
              onClick={() => void actions.exportJournal()}
              disabled={journal.trades.length === 0}
              title={
                journal.trades.length === 0
                  ? 'The journal is empty — nothing to export yet'
                  : 'Export the journal folder'
              }
            >
              <Download size={14} />
              Export folder
            </button>
            <button
              type="button"
              className="btn btn-secondary"
              onClick={() => setImportOpen(true)}
            >
              <Upload size={14} />
              Import folder
            </button>
          </div>
        </section>

        {importOpen ? <ImportFolderDialog onClose={() => setImportOpen(false)} /> : null}

        <section className="card about-card">
          <div>
            <span className="eyebrow">Vault Trade Journal</span>
            <h2>Local-first by design.</h2>
            <p>
              Trades, screenshots and preferences stay on this machine. No account, no broker
              connection, no telemetry. Free software under GPL-3.0.
            </p>
          </div>
          <dl className="setting-facts">
            <div>
              <dt>Version</dt>
              <dd>{appVersion || '—'}</dd>
            </div>
            <div>
              <dt>Runtime</dt>
              <dd>{mode === 'preview' ? 'Browser preview' : 'Electron desktop'}</dd>
            </div>
            <div>
              <dt>Scope</dt>
              <dd>Trading journal</dd>
            </div>
            <div>
              <dt>Storage</dt>
              <dd>journal.json</dd>
            </div>
            <div>
              <dt>License</dt>
              <dd>GPL-3.0-only</dd>
            </div>
            <div>
              <dt>Source</dt>
              <dd>Private on GitHub</dd>
            </div>
          </dl>
        </section>
      </div>
    </div>
  );
}
