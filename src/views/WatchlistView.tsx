/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useEffect, useMemo, useState } from 'react';
import { Plus, Search, Share2, Star, X } from 'lucide-react';
import type { PdfSaveResult } from '../../shared/types';
import type { WatchItem, WatchSession, WatchStatus } from '../../shared/watchlist';
import { Select } from '../components/Select';
import { loadPdfImages, loadPdfLogo } from '../services/pdf/pdfImages';
import { buildWatchlistPdf, watchlistPdfFileName } from '../services/pdf/watchlistPdf';
import {
  SESSION_FILTER_OPTIONS,
  SESSION_OPTIONS,
  SORT_OPTIONS,
  STATUS_FILTER_OPTIONS,
  STATUS_OPTIONS,
  filterWatchlist,
  sortWatchlist,
  watchCounts,
  type WatchSort,
} from '../services/watchlistUtils';
import { useVault } from '../store';
import { WatchlistDetail } from './WatchlistDetail';
import { WatchlistDrawer } from './WatchlistDrawer';

interface WatchlistViewProps {
  /** Reports the open stock symbol so the header breadcrumb can show it. */
  onDetailChange?: (symbol: string | null) => void;
}

function scrollToTop(): void {
  window.requestAnimationFrame(() => {
    const content = document.querySelector('.app-content');
    if (content) content.scrollTop = 0;
  });
}

function metaLine(item: WatchItem): string {
  const parts: string[] = [];
  if (item.catalyst !== 'None') parts.push(item.catalyst);
  if (item.triggers.length) {
    const done = item.triggers.filter((trigger) => trigger.d).length;
    parts.push(`${done}/${item.triggers.length} triggers`);
  }
  parts.push(`${item.notes.length} note${item.notes.length === 1 ? '' : 's'}`);
  return parts.join(' · ');
}

export function WatchlistView({ onDetailChange }: WatchlistViewProps) {
  const { watchlist, actions, mode } = useVault();
  const [openId, setOpenId] = useState<string | null>(null);
  const [query, setQuery] = useState('');
  const [sessionFilter, setSessionFilter] = useState<WatchSession | 'all'>('all');
  const [statusFilter, setStatusFilter] = useState<WatchStatus | 'all'>('all');
  const [sort, setSort] = useState<WatchSort>('recent');
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [removed, setRemoved] = useState<{ item: WatchItem; index: number } | null>(null);
  const [pdfBusy, setPdfBusy] = useState<'list' | 'single' | null>(null);

  const openItem = openId ? watchlist.find((item) => item.id === openId) ?? null : null;

  useEffect(() => {
    if (openId && !openItem) setOpenId(null);
  }, [openId, openItem]);

  useEffect(() => {
    onDetailChange?.(openItem ? openItem.symbol : null);
  }, [openItem, onDetailChange]);

  useEffect(() => () => onDetailChange?.(null), [onDetailChange]);

  const counts = useMemo(() => watchCounts(watchlist), [watchlist]);
  const visible = useMemo(
    () => sortWatchlist(filterWatchlist(watchlist, query, sessionFilter, statusFilter), sort),
    [watchlist, query, sessionFilter, statusFilter, sort],
  );

  const updateItem = (id: string, patch: Partial<WatchItem>) => {
    const next = watchlist.map((item) => (item.id === id ? { ...item, ...patch } : item));
    void actions.saveWatchlist(next);
  };

  const removeItem = async (id: string) => {
    const index = watchlist.findIndex((item) => item.id === id);
    if (index < 0) return;
    const item = watchlist[index];
    const ok = await actions.saveWatchlist(watchlist.filter((entry) => entry.id !== id));
    if (!ok) return;
    setRemoved({ item, index });
    if (openId === id) setOpenId(null);
  };

  const undoRemove = async () => {
    if (!removed) return;
    const pending = removed;
    setRemoved(null);
    const next = [...watchlist];
    next.splice(Math.min(pending.index, next.length), 0, pending.item);
    const ok = await actions.saveWatchlist(next);
    if (!ok) setRemoved(pending);
    else actions.notify(`${pending.item.symbol} is back on the watchlist.`, 'success');
  };

  const createItem = async (item: WatchItem): Promise<boolean> => {
    const ok = await actions.saveWatchlist([...watchlist, item]);
    if (ok) {
      actions.notify(`Added ${item.symbol} to the watchlist.`, 'success');
      setDrawerOpen(false);
    }
    return ok;
  };

  const reportPdf = (result: PdfSaveResult | null, label: string) => {
    if (!result) return;
    if (result.saved) {
      actions.notify(
        mode === 'preview' ? `${label} downloaded.` : `Saved to ${result.path ?? 'the selected folder'}.`,
        'success',
      );
    } else if (!result.canceled) {
      actions.notify('The PDF was not saved.', 'error');
    }
  };

  const shareListPdf = async () => {
    if (pdfBusy || !visible.length) return;
    setPdfBusy('list');
    try {
      const items = visible;
      const [images, logo] = await Promise.all([
        loadPdfImages(items.flatMap((item) => item.screenshots), actions.readImage),
        loadPdfLogo(),
      ]);
      const bytes = buildWatchlistPdf(items, images, false, logo);
      const result = await actions.savePdf(watchlistPdfFileName(items, false), bytes);
      reportPdf(result, 'Watchlist PDF');
    } finally {
      setPdfBusy(null);
    }
  };

  const shareSinglePdf = async (item: WatchItem) => {
    if (pdfBusy) return;
    setPdfBusy('single');
    try {
      const [images, logo] = await Promise.all([
        loadPdfImages(item.screenshots, actions.readImage),
        loadPdfLogo(),
      ]);
      const bytes = buildWatchlistPdf([item], images, true, logo);
      const result = await actions.savePdf(watchlistPdfFileName([item], true), bytes);
      reportPdf(result, `${item.symbol} PDF`);
    } finally {
      setPdfBusy(null);
    }
  };

  const openDetail = (id: string) => {
    setOpenId(id);
    scrollToTop();
  };

  const backToList = () => {
    setOpenId(null);
    scrollToTop();
  };

  const summaryCells: Array<{ label: string; value: number }> = [
    { label: 'Marked', value: counts.marked },
    { label: 'Planned', value: counts.status.Planned },
    { label: 'Entered', value: counts.status.Entered },
    { label: 'Exited', value: counts.status.Exited },
    { label: 'Passed', value: counts.status.Passed },
  ];

  return (
    <>
      {openItem ? (
        <WatchlistDetail
          key={openItem.id}
          item={openItem}
          onBack={backToList}
          onUpdate={(patch) => updateItem(openItem.id, patch)}
          onRemove={() => void removeItem(openItem.id)}
          onSharePdf={() => void shareSinglePdf(openItem)}
          pdfBusy={pdfBusy === 'single'}
        />
      ) : (
        <div className="page watchlist-page">
          <div className="page-head">
            <div>
              <span className="eyebrow">Market prep</span>
              <h1>Watchlist</h1>
              <p>The names you are stalking, trading or holding.</p>
            </div>
            <div className="page-head-actions">
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => void shareListPdf()}
                disabled={pdfBusy === 'list' || visible.length === 0}
                title={
                  visible.length === 0
                    ? 'Nothing to export yet'
                    : 'Export the stocks shown below as a PDF'
                }
              >
                <Share2 size={14} />
                {pdfBusy === 'list' ? 'Building PDF…' : 'Share PDF'}
              </button>
              <button type="button" className="btn btn-primary" onClick={() => setDrawerOpen(true)}>
                <Plus size={14} />
                Add stock
              </button>
            </div>
          </div>

          <section className="card wl-summary" aria-label="Watchlist summary">
            {summaryCells.map((cell) => (
              <div className="wl-summary-cell" key={cell.label}>
                <span className="eyebrow">{cell.label}</span>
                <strong className="mono">{cell.value}</strong>
              </div>
            ))}
          </section>

          <section className="card wl-table-card">
            <div className="wl-toolbar">
              <label className="wl-search">
                <Search size={14} aria-hidden="true" />
                <input
                  value={query}
                  placeholder="Search ticker"
                  aria-label="Search ticker"
                  spellCheck={false}
                  autoComplete="off"
                  onChange={(event) => setQuery(event.target.value)}
                />
              </label>
              <div className="wl-filters">
                <Select
                  ariaLabel="Filter by session"
                  value={sessionFilter}
                  options={SESSION_FILTER_OPTIONS}
                  onChange={setSessionFilter}
                  className="wl-filter-select"
                />
                <Select
                  ariaLabel="Filter by status"
                  value={statusFilter}
                  options={STATUS_FILTER_OPTIONS}
                  onChange={setStatusFilter}
                  className="wl-filter-select"
                />
                <Select
                  ariaLabel="Sort watchlist"
                  value={sort}
                  options={SORT_OPTIONS}
                  onChange={setSort}
                  className="wl-filter-select"
                />
              </div>
            </div>

            <div className="wl-table-scroll">
              <div className={`wl-table${visible.length === 0 ? ' is-empty' : ''}`}>
                <div className="wl-row wl-row-head" aria-hidden="true">
                  <span />
                  <span className="eyebrow">Stock</span>
                  <span className="eyebrow">Session</span>
                  <span className="eyebrow">Status</span>
                  <span className="eyebrow">Entry</span>
                  <span className="eyebrow">Stop</span>
                  <span className="eyebrow">Take profit</span>
                  <span className="eyebrow">Exit</span>
                  <span />
                </div>
                {visible.map((item) => (
                  <div className="wl-row" key={item.id}>
                    <button
                      type="button"
                      className={`wl-pin${item.pinned ? ' is-pinned' : ''}`}
                      onClick={() => updateItem(item.id, { pinned: !item.pinned })}
                      aria-label={item.pinned ? `Unpin ${item.symbol}` : `Pin ${item.symbol} to the top`}
                      aria-pressed={item.pinned}
                      title={item.pinned ? 'Unpin' : 'Pin to top'}
                    >
                      <Star size={15} fill={item.pinned ? 'currentColor' : 'none'} />
                    </button>
                    <button
                      type="button"
                      className="wl-stock"
                      onClick={() => openDetail(item.id)}
                      title={`Open ${item.symbol}`}
                    >
                      <span className="wl-stock-top">
                        <strong className="mono">{item.symbol}</strong>
                        <span className={`wl-bias is-${item.bias.toLowerCase()}`}>{item.bias}</span>
                      </span>
                      <span className="wl-stock-sub">{metaLine(item)}</span>
                    </button>
                    <Select
                      size="sm"
                      className="wl-cell-select"
                      ariaLabel={`${item.symbol} session`}
                      value={item.session}
                      options={SESSION_OPTIONS}
                      onChange={(value) => updateItem(item.id, { session: value })}
                    />
                    <Select
                      size="sm"
                      className="wl-cell-select"
                      ariaLabel={`${item.symbol} status`}
                      value={item.status}
                      options={STATUS_OPTIONS}
                      onChange={(value) => updateItem(item.id, { status: value })}
                    />
                    <span className="mono wl-level">{item.entry.trim() || '—'}</span>
                    <span className={`mono wl-level${item.stop.trim() ? ' is-negative' : ''}`}>
                      {item.stop.trim() || '—'}
                    </span>
                    <span className={`mono wl-level${item.target.trim() ? ' is-positive' : ''}`}>
                      {item.target.trim() || '—'}
                    </span>
                    <span className="mono wl-level">{item.exit.trim() || '—'}</span>
                    <button
                      type="button"
                      className="icon-btn wl-remove"
                      onClick={() => void removeItem(item.id)}
                      aria-label={`Remove ${item.symbol} from the watchlist`}
                      title="Remove from watchlist"
                    >
                      <X size={14} />
                    </button>
                  </div>
                ))}
                {visible.length === 0 ? (
                  <div className="wl-empty">
                    <p>
                      {watchlist.length === 0
                        ? 'Your watchlist is empty. Add a stock to track its levels, thesis and notes.'
                        : 'No stocks here. Change the filters or add one.'}
                    </p>
                    {watchlist.length === 0 ? (
                      <button
                        type="button"
                        className="btn btn-primary btn-sm"
                        onClick={() => setDrawerOpen(true)}
                      >
                        <Plus size={14} />
                        Add stock
                      </button>
                    ) : null}
                  </div>
                ) : null}
              </div>
            </div>
          </section>

          {removed ? (
            <section className="card wl-undo" role="status">
              <span>
                <strong className="mono">{removed.item.symbol}</strong> removed from the watchlist.
              </span>
              <button type="button" className="btn btn-secondary btn-sm" onClick={() => void undoRemove()}>
                Undo
              </button>
            </section>
          ) : null}
        </div>
      )}

      {drawerOpen ? (
        <WatchlistDrawer
          symbols={watchlist.map((item) => item.symbol)}
          onClose={() => setDrawerOpen(false)}
          onCreate={createItem}
        />
      ) : null}
    </>
  );
}
