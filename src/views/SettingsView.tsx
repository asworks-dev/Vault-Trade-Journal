/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useEffect, useMemo, useRef, useState, type DragEvent } from 'react';
import {
  ArrowLeftRight,
  BellRing,
  Check,
  ChevronDown,
  Coins,
  Download,
  FolderOpen,
  Moon,
  Search,
  Sparkles,
  Sun,
  Trash2,
  Upload,
} from 'lucide-react';
import { currencyFor, searchCurrencies } from '../../shared/currencies';
import { Modal } from '../components/Overlay';
import { getApi } from '../services/api';
import { readDroppedVaultFolder, readDroppedZipBase64 } from '../services/folderDrop';
import { useVault } from '../store';

const VAULT_FILES = [
  { name: 'journal.json', note: 'Trades, results, RR and notes' },
  { name: 'strategies.json', note: 'Playbook strategies, rules and checklists' },
  { name: 'watchlist.json', note: 'Watched stocks, levels and notes' },
  { name: 'screenshots/', note: 'Trade and reference screenshots, saved locally' },
  { name: 'settings.json', note: 'Theme, display currency and sidebar pages' },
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

function ImportBackupDialog({ onClose }: { onClose: () => void }) {
  const { actions } = useVault();
  const [dragging, setDragging] = useState(false);
  const [busy, setBusy] = useState(false);

  const browse = async () => {
    if (busy) return;
    setBusy(true);
    try {
      await actions.importVault();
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
      const zip = await readDroppedZipBase64(event.dataTransfer);
      if (zip) {
        await actions.importVaultZip(zip);
        onClose();
        return;
      }
      const payload = await readDroppedVaultFolder(event.dataTransfer);
      if (!payload) {
        actions.notify(
          'Drop a Vault Trade backup ZIP (or an exported folder), not a single file inside it.',
          'error',
        );
        return;
      }
      await actions.importVaultFolder(payload);
      onClose();
    } catch (error) {
      actions.notify(error instanceof Error ? error.message : String(error), 'error');
    } finally {
      setBusy(false);
    }
  };

  return (
    <Modal
      title="Import vault backup"
      subtitle="Restore trades, playbook, watchlist, screenshots and settings from a ZIP backup."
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
            ? 'Reading the backup…'
            : dragging
              ? 'Drop the backup'
              : 'Drop the backup ZIP here'}
        </strong>
        <span>or click to choose a ZIP file · an exported folder also works</span>
      </div>
      <div className="import-modal-foot">
        <button type="button" className="btn btn-ghost" onClick={onClose} disabled={busy}>
          Cancel
        </button>
      </div>
    </Modal>
  );
}

function DeleteAllDataDialog({ onClose }: { onClose: () => void }) {
  const { journal, strategies, watchlist, actions } = useVault();
  const [busy, setBusy] = useState(false);

  const confirm = async () => {
    if (busy) return;
    setBusy(true);
    try {
      const ok = await actions.deleteAllData();
      if (ok) onClose();
    } finally {
      setBusy(false);
    }
  };

  return (
    <Modal
      title="Delete all data?"
      subtitle="Start fresh on this computer. This cannot be undone."
      onClose={busy ? () => undefined : onClose}
      className="import-modal"
    >
      <p className="delete-all-lead">
        This removes everything below from this computer and resets the theme, display currency
        and watchlist preference to their defaults:
      </p>
      <ul className="delete-all-list">
        <li>
          <strong>{journal.trades.length}</strong>{' '}
          {journal.trades.length === 1 ? 'trade' : 'trades'} — journal entries, results, notes and
          review screenshots
        </li>
        <li>
          <strong>{strategies.length}</strong>{' '}
          {strategies.length === 1 ? 'strategy' : 'strategies'} — playbook rules, checklists and
          reference screenshots
        </li>
        <li>
          <strong>{watchlist.length}</strong>{' '}
          {watchlist.length === 1 ? 'watchlist stock' : 'watchlist stocks'} — levels, notes and every
          reminder
        </li>
        <li>Local backup copies and scratch files in the vault folder</li>
      </ul>
      <p className="fineprint">
        Want a copy first? Cancel and use Export ZIP. Once deleted, the files cannot be recovered.
      </p>
      <div className="import-modal-foot">
        <button type="button" className="btn btn-ghost" onClick={onClose} disabled={busy}>
          Cancel
        </button>
        <button
          type="button"
          className="btn btn-danger"
          onClick={() => void confirm()}
          disabled={busy}
        >
          <Trash2 size={14} />
          {busy ? 'Deleting…' : 'Delete everything'}
        </button>
      </div>
    </Modal>
  );
}

export function SettingsView() {
  const { settings, mode, appVersion, dataDir, journal, strategies, watchlist, actions } = useVault();
  // One image can be used by more than one page; the backup stores it once.
  const screenshotUrls = new Set<string>();
  for (const trade of journal.trades) {
    for (const url of trade.screenshots ?? []) screenshotUrls.add(url);
  }
  for (const strategy of strategies) {
    for (const shot of strategy.screenshots) if (shot.url) screenshotUrls.add(shot.url);
  }
  for (const item of watchlist) {
    for (const url of item.screenshots) screenshotUrls.add(url);
  }
  const screenshots = screenshotUrls.size;
  const hasVaultData = journal.trades.length > 0 || strategies.length > 0 || watchlist.length > 0;
  const [importOpen, setImportOpen] = useState(false);
  const [deleteOpen, setDeleteOpen] = useState(false);
  const [demoBusy, setDemoBusy] = useState(false);

  const testReminder = async () => {
    try {
      const result = await getApi().showTestReminder();
      if (result.ok) {
        actions.notify('Test reminder sent — check your system notifications.', 'success');
      } else {
        actions.notify(result.error ?? 'The test reminder could not be shown.', 'error');
      }
    } catch (error) {
      actions.notify(error instanceof Error ? error.message : String(error), 'error');
    }
  };

  const loadSample = async () => {
    if (demoBusy) return;
    setDemoBusy(true);
    try {
      await actions.loadDemoData();
    } finally {
      setDemoBusy(false);
    }
  };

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
          <header className="card-head settings-watchlist-head">
            <div>
              <h2>Watchlist</h2>
              <p>Show the Watchlist page in the sidebar. Your stocks are kept.</p>
            </div>
            <button
              type="button"
              role="switch"
              aria-checked={settings.watchlist}
              aria-label="Show Watchlist in the sidebar"
              className={`switch${settings.watchlist ? ' is-on' : ''}`}
              onClick={() => void actions.updateSettings({ watchlist: !settings.watchlist })}
              title={settings.watchlist ? 'Hide Watchlist from the sidebar' : 'Show Watchlist in the sidebar'}
            >
              <span className="switch-thumb" />
            </button>
          </header>
          <p className="fineprint settings-watchlist-note">
            On by default for the fifth sidebar slot. Turn it off and the page leaves the sidebar;
            nothing in watchlist.json is deleted.
          </p>
        </section>

        <section className="card">
          <header className="card-head">
            <div>
              <h2>Reminders &amp; alerts</h2>
              <p>
                Watchlist reminders fire at their set time while Vault Trade is running, including
                when the window is closed to the tray. A system notification and an in-app popup
                both appear; the tray menu has Quit when you want to stop reminders.
              </p>
            </div>
            <button type="button" className="btn btn-secondary btn-sm" onClick={() => void testReminder()}>
              <BellRing size={13} /> Test alert
            </button>
          </header>
          <p className="fineprint">
            If no alert appears, open Windows Settings → System → Notifications and turn on
            notifications for Vault Trade Journal.
          </p>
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
              <p>Local JSON files on this machine. Sync is opt-in; there is no cloud account.</p>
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
              <h2>Backup &amp; restore</h2>
              <p>
                Export every page as one ZIP, or restore a ZIP on another machine. Trades,
                strategies, stocks, screenshots and settings travel together.
              </p>
            </div>
            <span className="pill pill-quiet">
              <ArrowLeftRight size={12} />
              {journal.trades.length} trade{journal.trades.length === 1 ? '' : 's'} ·{' '}
              {strategies.length} strateg{strategies.length === 1 ? 'y' : 'ies'} ·{' '}
              {watchlist.length} stock{watchlist.length === 1 ? '' : 's'} · {screenshots}{' '}
              screenshot{screenshots === 1 ? '' : 's'}
            </span>
          </header>
          <div className="transfer-simple">
            <button
              type="button"
              className="btn btn-secondary"
              onClick={() => void actions.exportVault()}
              disabled={!hasVaultData}
              title={
                hasVaultData
                  ? 'Export the whole vault as one ZIP backup'
                  : 'The vault is empty — nothing to export yet'
              }
            >
              <Download size={14} />
              Export ZIP
            </button>
            <button
              type="button"
              className="btn btn-secondary"
              onClick={() => setImportOpen(true)}
            >
              <Upload size={14} />
              Import ZIP
            </button>
            <button
              type="button"
              className="btn btn-secondary"
              onClick={() => void loadSample()}
              disabled={demoBusy}
              title="Adds every weekday of December 2026, 3 strategies and 6 watchlist stocks with reminders"
            >
              <Sparkles size={14} /> {demoBusy ? 'Loading…' : 'Load sample data'}
            </button>
          </div>
          <p className="fineprint transfer-note">
            The ZIP holds journal.json, strategies.json, watchlist.json, settings.json and the
            screenshots folder. Importing adds new items and fills in reminder fields for stocks
            already here; every other field of an existing item is kept. Sample data adds December
            2026 trades, 3 strategies and 6 watchlist stocks (3 with upcoming reminders).
          </p>
        </section>

        {importOpen ? <ImportBackupDialog onClose={() => setImportOpen(false)} /> : null}
        {deleteOpen ? <DeleteAllDataDialog onClose={() => setDeleteOpen(false)} /> : null}

        <section className="card delete-card">
          <header className="card-head">
            <div>
              <h2>Start fresh</h2>
              <p>
                Delete all data and begin again with an empty journal. Every trade, strategy,
                watchlist stock, screenshot and preference on this computer is removed.
              </p>
            </div>
            <button
              type="button"
              className="btn btn-danger btn-sm"
              onClick={() => setDeleteOpen(true)}
            >
              <Trash2 size={13} />
              Delete all data
            </button>
          </header>
          <p className="fineprint">
            The vault folder is emptied and the app returns to its default settings. This cannot
            be undone; export a ZIP backup first if you may want your history later.
          </p>
        </section>

        <section className="card about-card">
          <div>
            <span className="eyebrow">Vault Trade Journal</span>
            <h2>Local-first by design.</h2>
            <p>
              Trades, screenshots and preferences stay on this machine. No account, no broker
              connection, no telemetry. Direct sync is optional and starts only when you ask.
              Free software under GPL-3.0.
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
              <dd>Local JSON files</dd>
            </div>
            <div>
              <dt>License</dt>
              <dd>GPL-3.0-only</dd>
            </div>
            <div>
              <dt>Source</dt>
              <dd>Open source on GitHub</dd>
            </div>
          </dl>
        </section>
      </div>
    </div>
  );
}
