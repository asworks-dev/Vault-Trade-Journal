/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useState } from 'react';
import { uid } from '../../shared/defaults';
import {
  WATCH_LIMITS,
  type WatchBias,
  type WatchCatalyst,
  type WatchItem,
  type WatchSession,
  type WatchStatus,
} from '../../shared/watchlist';
import { Select } from '../components/Select';
import { Drawer } from '../components/Overlay';
import {
  BIAS_OPTIONS,
  CATALYST_OPTIONS,
  SESSION_OPTIONS,
  STATUS_OPTIONS,
} from '../services/watchlistUtils';

interface WatchlistDrawerProps {
  /** Symbols already on the list, to block duplicates. */
  symbols: string[];
  onClose: () => void;
  /** Saves the new stock; resolves true when it is on disk. */
  onCreate: (item: WatchItem) => Promise<boolean>;
}

export function WatchlistDrawer({ symbols, onClose, onCreate }: WatchlistDrawerProps) {
  const [symbol, setSymbol] = useState('');
  const [bias, setBias] = useState<WatchBias>('Neutral');
  const [session, setSession] = useState<WatchSession>('Pre-market');
  const [status, setStatus] = useState<WatchStatus>('Watching');
  const [catalyst, setCatalyst] = useState<WatchCatalyst>('None');
  const [review, setReview] = useState('');
  const [entry, setEntry] = useState('');
  const [exit, setExit] = useState('');
  const [stop, setStop] = useState('');
  const [target, setTarget] = useState('');
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [tried, setTried] = useState(false);

  const ticker = symbol.trim().toUpperCase();
  const duplicate = Boolean(ticker) && symbols.includes(ticker);
  const missing = !ticker;
  const error = missing
    ? tried
      ? 'Add a ticker to save this stock.'
      : ''
    : duplicate
      ? `${ticker} is already on the watchlist.`
      : '';

  const submit = async () => {
    setTried(true);
    if (busy || missing || duplicate) return;
    setBusy(true);
    const now = new Date().toISOString();
    const item: WatchItem = {
      id: uid('watch'),
      symbol: ticker,
      session,
      status,
      bias,
      catalyst,
      entry,
      exit,
      stop,
      target,
      reviewDate: review,
      thesis: '',
      triggers: [],
      notes: note.trim() ? [{ id: uid('note'), at: now, text: note.trim() }] : [],
      screenshots: [],
      pinned: false,
      reminderOn: false,
      reminderDate: '',
      reminderTime: '',
      reminderNote: '',
      reminderFiredFor: '',
      createdAt: now,
    };
    try {
      await onCreate(item);
    } finally {
      setBusy(false);
    }
  };

  return (
    <Drawer
      title="Add stock"
      subtitle="Watchlist"
      onClose={busy ? () => undefined : onClose}
      className="wl-drawer"
      footer={
        <div className="wl-drawer-foot">
          <button type="button" className="btn btn-ghost" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          <button type="button" className="btn btn-primary" onClick={() => void submit()} disabled={busy}>
            {busy ? 'Saving…' : 'Save stock'}
          </button>
        </div>
      }
    >
      <div className="wl-form">
        <label className="wl-field">
          <span className="eyebrow">Ticker</span>
          <input
            className="wl-input mono wl-input-lg"
            value={symbol}
            maxLength={WATCH_LIMITS.symbol}
            placeholder="AAPL"
            autoFocus
            autoComplete="off"
            spellCheck={false}
            aria-invalid={Boolean(error)}
            onChange={(event) => setSymbol(event.target.value.toUpperCase())}
          />
        </label>
        <div className="wl-field">
          <span className="eyebrow">Bias</span>
          <Select
            size="md"
            className="is-block"
            ariaLabel="Bias"
            value={bias}
            options={BIAS_OPTIONS}
            onChange={setBias}
          />
        </div>
        <div className="wl-field">
          <span className="eyebrow">Session</span>
          <Select
            size="md"
            className="is-block"
            ariaLabel="Session"
            value={session}
            options={SESSION_OPTIONS}
            onChange={setSession}
          />
        </div>
        <div className="wl-field">
          <span className="eyebrow">Status</span>
          <Select
            size="md"
            className="is-block"
            ariaLabel="Status"
            value={status}
            options={STATUS_OPTIONS}
            onChange={setStatus}
          />
        </div>
        <div className="wl-field">
          <span className="eyebrow">Catalyst</span>
          <Select
            size="md"
            className="is-block"
            ariaLabel="Catalyst"
            value={catalyst}
            options={CATALYST_OPTIONS}
            onChange={setCatalyst}
          />
        </div>
        <label className="wl-field">
          <span className="eyebrow">Review date</span>
          <input
            className="wl-input"
            value={review}
            maxLength={WATCH_LIMITS.reviewDate}
            placeholder="Optional"
            autoComplete="off"
            onChange={(event) => setReview(event.target.value)}
          />
        </label>
        <label className="wl-field">
          <span className="eyebrow">Entry price</span>
          <input
            className="wl-input mono"
            value={entry}
            maxLength={WATCH_LIMITS.price}
            placeholder="Not entered"
            inputMode="decimal"
            autoComplete="off"
            onChange={(event) => setEntry(event.target.value)}
          />
        </label>
        <label className="wl-field">
          <span className="eyebrow">Exit price</span>
          <input
            className="wl-input mono"
            value={exit}
            maxLength={WATCH_LIMITS.price}
            placeholder="Not exited"
            inputMode="decimal"
            autoComplete="off"
            onChange={(event) => setExit(event.target.value)}
          />
        </label>
        <label className="wl-field">
          <span className="eyebrow">Stop</span>
          <input
            className="wl-input mono"
            value={stop}
            maxLength={WATCH_LIMITS.price}
            placeholder="Optional"
            inputMode="decimal"
            autoComplete="off"
            onChange={(event) => setStop(event.target.value)}
          />
        </label>
        <label className="wl-field">
          <span className="eyebrow">Take profit</span>
          <input
            className="wl-input mono"
            value={target}
            maxLength={WATCH_LIMITS.price}
            placeholder="Optional"
            inputMode="decimal"
            autoComplete="off"
            onChange={(event) => setTarget(event.target.value)}
          />
        </label>
        <label className="wl-field wl-field-wide">
          <span className="eyebrow">New note</span>
          <textarea
            className="wl-input wl-textarea"
            rows={3}
            value={note}
            maxLength={WATCH_LIMITS.noteText}
            placeholder="News, plan, why you are holding…"
            onChange={(event) => setNote(event.target.value)}
          />
        </label>
      </div>
      {error ? (
        <p className="wl-form-error" role="alert">
          {error}
        </p>
      ) : null}
    </Drawer>
  );
}
