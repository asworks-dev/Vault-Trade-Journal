/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { Fragment, useEffect, useRef, useState, type DragEvent, type KeyboardEvent } from 'react';
import { ArrowLeft, Bell, Check, ImagePlus, Share2, Star, Trash2, X } from 'lucide-react';
import { uid } from '../../shared/defaults';
import { WATCH_LIMITS, type WatchItem } from '../../shared/watchlist';
import { Select } from '../components/Select';
import { timestamp } from '../services/format';
import { formatReminderSlot, parseReminderSlot } from '../services/reminders';
import { attachImageFiles } from '../services/imageAttach';
import {
  BIAS_OPTIONS,
  CATALYST_OPTIONS,
  SESSION_OPTIONS,
  STATUS_OPTIONS,
  parsePrice,
} from '../services/watchlistUtils';
import { useVault } from '../store';
import { ScreenshotViewer } from './TradeDrawer';

interface WatchlistDetailProps {
  item: WatchItem;
  onBack: () => void;
  onUpdate: (patch: Partial<WatchItem>) => void;
  onRemove: () => void;
  onSharePdf: () => void;
  pdfBusy: boolean;
}

const PRICE_FIELDS: Array<{
  key: 'entry' | 'stop' | 'target' | 'exit';
  label: string;
  placeholder: string;
}> = [
  { key: 'entry', label: 'Entry price', placeholder: 'Not entered' },
  { key: 'stop', label: 'Stop', placeholder: 'Optional' },
  { key: 'target', label: 'Take profit', placeholder: 'Optional' },
  { key: 'exit', label: 'Exit price', placeholder: 'Not exited' },
];

interface LadderLevel {
  key: string;
  value: number;
  tone: 'stop' | 'entry' | 'target' | 'exit';
  up: boolean;
}

function PriceLadder({ item }: { item: WatchItem }) {
  const entry = parsePrice(item.entry);
  const stop = parsePrice(item.stop);
  const target = parsePrice(item.target);
  const exit = parsePrice(item.exit);
  const levels: LadderLevel[] = [];
  if (stop !== null) levels.push({ key: 'Stop', value: stop, tone: 'stop', up: true });
  if (entry !== null) levels.push({ key: 'Entry', value: entry, tone: 'entry', up: false });
  if (target !== null) levels.push({ key: 'Target', value: target, tone: 'target', up: true });
  if (exit !== null) levels.push({ key: 'Exit', value: exit, tone: 'exit', up: false });

  if (levels.length < 2) {
    return (
      <div className="wl-ladder-empty">
        Add at least two levels (entry, stop, take profit) to see them here.
      </div>
    );
  }

  const values = levels.map((level) => level.value);
  const min = Math.min(...values);
  const max = Math.max(...values);
  const range = max - min || 1;
  const position = (value: number) => 8 + ((value - min) / range) * 84;
  const zone = (a: number | null, b: number | null, className: string) => {
    if (a === null || b === null || Math.abs(a - b) < 0.0001) return null;
    const left = Math.min(position(a), position(b));
    const width = Math.abs(position(a) - position(b));
    return (
      <span
        className={`wl-ladder-zone ${className}`}
        style={{ left: `${left}%`, width: `${width}%` }}
      />
    );
  };

  return (
    <div
      className="wl-ladder"
      role="img"
      aria-label={levels.map((level) => `${level.key} ${level.value.toFixed(2)}`).join(', ')}
    >
      <span className="wl-ladder-line" />
      {zone(stop, entry, 'is-stop-zone')}
      {zone(entry, target, 'is-target-zone')}
      {levels.map((level) => (
        <Fragment key={level.key}>
          <div
            className={`wl-ladder-label is-${level.tone} ${level.up ? 'is-up' : 'is-down'}`}
            style={{ left: `${position(level.value)}%` }}
          >
            <span className="eyebrow">{level.key}</span>
            <strong className="mono">{level.value.toFixed(2)}</strong>
          </div>
          <span
            className={`wl-ladder-tick is-${level.tone} ${level.up ? 'is-up' : 'is-down'}`}
            style={{ left: `${position(level.value)}%` }}
          />
          <span
            className={`wl-ladder-dot is-${level.tone}`}
            style={{ left: `${position(level.value)}%` }}
          />
        </Fragment>
      ))}
    </div>
  );
}

function ReminderCard({ item, onUpdate }: { item: WatchItem; onUpdate: (patch: Partial<WatchItem>) => void }) {
  const slot = parseReminderSlot(item.reminderDate, item.reminderTime);
  const key = slot ? slot.key : '';
  const sent = item.reminderOn && key !== '' && item.reminderFiredFor === key;
  const past = slot !== null && slot.at.getTime() < Date.now();
  // Editing any reminder field re-arms it: the fired marker is cleared.
  const update = (patch: Partial<WatchItem>) => onUpdate({ ...patch, reminderFiredFor: '' });

  let status = 'Turn on the switch and pick a date and time.';
  let tone = 'is-muted';
  if (item.reminderOn) {
    if (!slot) {
      status =
        item.reminderDate || item.reminderTime
          ? 'Add both a date and a time.'
          : 'Pick a date and time for this reminder.';
      tone = 'is-warn';
    } else if (sent) {
      status = `Reminder sent for ${formatReminderSlot(slot)}.`;
    } else if (past) {
      status = `${formatReminderSlot(slot)} has passed. Pick a new date or time to re-arm it.`;
      tone = 'is-warn';
    } else {
      status = `Scheduled for ${formatReminderSlot(slot)}.`;
    }
  }

  return (
    <section className="card wl-detail-card wl-reminder-card">
      <header className="wl-card-head">
        <h3>
          <Bell size={13} className="wl-reminder-icon" />
          Reminder
        </h3>
        <label
          className={`switch${item.reminderOn ? ' is-on' : ''}`}
          title={item.reminderOn ? 'Turn this reminder off' : 'Turn this reminder on'}
        >
          <input
            type="checkbox"
            role="switch"
            checked={item.reminderOn}
            aria-label={`Remind me about ${item.symbol}`}
            onChange={(event) => {
              const on = event.target.checked;
              if (on && typeof Notification !== 'undefined' && Notification.permission === 'default') {
                void Notification.requestPermission().catch(() => undefined);
              }
              update({ reminderOn: on });
            }}
          />
          <span className="switch-thumb" />
        </label>
      </header>
      <div className="wl-card-body wl-reminder-body">
        <div className="wl-reminder-row">
          <label className="wl-field">
            <span className="eyebrow">Date</span>
            <input
              className="wl-input"
              type="date"
              value={item.reminderDate}
              aria-label="Reminder date"
              onChange={(event) => update({ reminderDate: event.target.value })}
            />
          </label>
          <label className="wl-field">
            <span className="eyebrow">Time</span>
            <input
              className="wl-input mono"
              type="time"
              value={item.reminderTime}
              aria-label="Reminder time"
              onChange={(event) => update({ reminderTime: event.target.value })}
            />
          </label>
        </div>
        <label className="wl-field">
          <span className="eyebrow">Note (optional)</span>
          <input
            className="wl-input"
            value={item.reminderNote}
            maxLength={WATCH_LIMITS.reminderNote}
            placeholder="e.g. Check the open above 112.40"
            aria-label="Reminder note"
            autoComplete="off"
            onChange={(event) => update({ reminderNote: event.target.value })}
          />
        </label>
        <p className={`wl-reminder-status ${tone}`} role="status">
          {status}
        </p>
        <p className="wl-reminder-hint">
          Uses this computer&apos;s clock while Vault Trade is open. The mobile app will schedule the same
          reminder.
        </p>
      </div>
    </section>
  );
}

export function WatchlistDetail({
  item,
  onBack,
  onUpdate,
  onRemove,
  onSharePdf,
  pdfBusy,
}: WatchlistDetailProps) {
  const { actions } = useVault();
  const [noteDraft, setNoteDraft] = useState('');
  const [triggerDraft, setTriggerDraft] = useState('');
  const [shotBusy, setShotBusy] = useState(false);
  const [dragShots, setDragShots] = useState(false);
  const [viewerIndex, setViewerIndex] = useState<number | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const itemRef = useRef(item);
  itemRef.current = item;

  const addShots = async (files: File[]) => {
    if (shotBusy) return;
    const room = WATCH_LIMITS.screenshots - itemRef.current.screenshots.length;
    if (room <= 0) {
      actions.notify(`A stock holds up to ${WATCH_LIMITS.screenshots} screenshots.`, 'error');
      return;
    }
    setShotBusy(true);
    try {
      const result = await attachImageFiles(files, actions.attachScreenshots);
      if (result.error) actions.notify(result.error, 'error');
      if (!result.urls.length) return;
      const kept = result.urls.slice(0, room);
      if (result.urls.length > room) {
        actions.notify(
          `Kept the first ${room} new screenshot${room === 1 ? '' : 's'}; the rest did not fit.`,
          'info',
        );
      }
      onUpdate({ screenshots: [...itemRef.current.screenshots, ...kept] });
    } finally {
      setShotBusy(false);
    }
  };
  const addShotsRef = useRef(addShots);
  addShotsRef.current = addShots;

  // Charts copied to the clipboard land in the screenshots card while a stock is open.
  useEffect(() => {
    const onPaste = (event: ClipboardEvent) => {
      const files = [...(event.clipboardData?.files ?? [])].filter((file) =>
        file.type.startsWith('image/'),
      );
      if (!files.length) return;
      event.preventDefault();
      void addShotsRef.current(files);
    };
    window.addEventListener('paste', onPaste);
    return () => window.removeEventListener('paste', onPaste);
  }, []);

  const addNote = () => {
    const text = noteDraft.trim();
    if (!text) return;
    if (item.notes.length >= WATCH_LIMITS.notes) {
      actions.notify(`A stock holds up to ${WATCH_LIMITS.notes} notes.`, 'error');
      return;
    }
    onUpdate({
      notes: [{ id: uid('note'), at: new Date().toISOString(), text }, ...item.notes],
    });
    setNoteDraft('');
  };

  const addTrigger = () => {
    const text = triggerDraft.trim();
    if (!text) return;
    if (item.triggers.length >= WATCH_LIMITS.triggers) {
      actions.notify(`A stock holds up to ${WATCH_LIMITS.triggers} triggers.`, 'error');
      return;
    }
    onUpdate({ triggers: [...item.triggers, { t: text, d: false }] });
    setTriggerDraft('');
  };

  const triggerDone = item.triggers.filter((trigger) => trigger.d).length;
  const levels: Array<{ label: string; value: string; tone: string }> = [
    { label: 'Entry', value: item.entry.trim() || '—', tone: '' },
    { label: 'Stop', value: item.stop.trim() || '—', tone: item.stop.trim() ? 'is-negative' : '' },
    { label: 'Take profit', value: item.target.trim() || '—', tone: item.target.trim() ? 'is-positive' : '' },
    { label: 'Exit', value: item.exit.trim() || '—', tone: '' },
  ];
  const biasKey = item.bias.toLowerCase();

  const onNoteKey = (event: KeyboardEvent<HTMLTextAreaElement>) => {
    if (event.key === 'Enter' && (event.metaKey || event.ctrlKey)) {
      event.preventDefault();
      addNote();
    }
  };

  const onTriggerKey = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'Enter') {
      event.preventDefault();
      addTrigger();
    }
  };

  const onDropShots = (event: DragEvent<HTMLDivElement>) => {
    event.preventDefault();
    setDragShots(false);
    const files = [...event.dataTransfer.files];
    if (files.length) void addShots(files);
  };

  return (
    <div className="page watchlist-page wl-detail-page">
      <div className="wl-detail-top">
        <button type="button" className="btn btn-secondary" onClick={onBack}>
          <ArrowLeft size={14} />
          Watchlist
        </button>
        <div className="wl-detail-actions">
          <button
            type="button"
            className="btn btn-secondary"
            onClick={onSharePdf}
            disabled={pdfBusy}
            title={`Export ${item.symbol} as a PDF`}
          >
            <Share2 size={14} />
            {pdfBusy ? 'Building PDF…' : 'Share PDF'}
          </button>
          <button
            type="button"
            className={`btn btn-secondary wl-pin-btn${item.pinned ? ' is-pinned' : ''}`}
            onClick={() => onUpdate({ pinned: !item.pinned })}
            aria-pressed={item.pinned}
            title={item.pinned ? 'Unpin from the top' : 'Pin to the top of the watchlist'}
          >
            <Star size={14} fill={item.pinned ? 'currentColor' : 'none'} />
            {item.pinned ? 'Pinned' : 'Pin'}
          </button>
          <button type="button" className="btn btn-danger" onClick={onRemove}>
            <Trash2 size={14} />
            Remove
          </button>
        </div>
      </div>

      <section className="card wl-hero">
        <div className="wl-hero-copy">
          <span className="eyebrow">
            {item.session}
            {item.catalyst !== 'None' ? ` · ${item.catalyst}` : ''}
          </span>
          <div className="wl-hero-title">
            <h1 className="mono">{item.symbol}</h1>
            <span className={`wl-bias is-${biasKey}`}>{item.bias}</span>
            {item.reviewDate.trim() ? (
              <span className="wl-review-pill">Review {item.reviewDate.trim()}</span>
            ) : null}
          </div>
        </div>
        <div className="wl-hero-selects">
          <Select
            size="md"
            ariaLabel="Session"
            value={item.session}
            options={SESSION_OPTIONS}
            onChange={(value) => onUpdate({ session: value })}
          />
          <Select
            size="md"
            className="wl-status-select"
            ariaLabel="Status"
            value={item.status}
            options={STATUS_OPTIONS}
            onChange={(value) => onUpdate({ status: value })}
          />
        </div>
      </section>

      <section className="card wl-levels" aria-label="Price levels">
        {levels.map((level) => (
          <div className="wl-level-cell" key={level.label}>
            <span className="eyebrow">{level.label}</span>
            <strong className={`mono ${level.value === '—' ? 'is-empty' : level.tone}`}>{level.value}</strong>
          </div>
        ))}
      </section>

      <div className="wl-detail-grid">
        <div className="wl-detail-main">
          <section className="card wl-detail-card">
            <header className="wl-card-head">
              <h3>Levels to watch</h3>
              <span className="eyebrow">Stop · Entry · Take profit</span>
            </header>
            <div className="wl-card-body">
              <PriceLadder item={item} />
            </div>
          </section>

          <section className="card wl-detail-card">
            <header className="wl-card-head">
              <h3>Thesis</h3>
              <span className="eyebrow">Why it&apos;s on the list</span>
            </header>
            <div className="wl-card-body">
              <textarea
                className="wl-input wl-textarea"
                rows={3}
                value={item.thesis}
                maxLength={WATCH_LIMITS.thesis}
                placeholder="What is the story and what would make it interesting?"
                aria-label="Thesis"
                onChange={(event) => onUpdate({ thesis: event.target.value })}
              />
            </div>
          </section>

          <section className="card wl-detail-card">
            <header className="wl-card-head">
              <h3>Notes</h3>
              <span className="eyebrow">
                {item.notes.length} {item.notes.length === 1 ? 'entry' : 'entries'}
              </span>
            </header>
            <div className="wl-card-body wl-notes-body">
              <textarea
                className="wl-input wl-textarea"
                rows={3}
                value={noteDraft}
                maxLength={WATCH_LIMITS.noteText}
                placeholder="News, plan, why you are holding…"
                aria-label="New note"
                onChange={(event) => setNoteDraft(event.target.value)}
                onKeyDown={onNoteKey}
              />
              <div className="wl-note-actions">
                <button
                  type="button"
                  className="btn btn-primary btn-sm"
                  onClick={addNote}
                  disabled={!noteDraft.trim() || item.notes.length >= WATCH_LIMITS.notes}
                >
                  Add note
                </button>
                <span className="muted-xs">Ctrl + Enter adds the note</span>
              </div>
              {item.notes.length ? (
                <ul className="wl-note-list">
                  {item.notes.map((note) => (
                    <li className="wl-note" key={note.id}>
                      <div>
                        <span className="eyebrow">{timestamp(note.at)}</span>
                        <p>{note.text}</p>
                      </div>
                      <button
                        type="button"
                        className="icon-btn icon-btn-sm"
                        onClick={() => onUpdate({ notes: item.notes.filter((entry) => entry.id !== note.id) })}
                        aria-label="Delete note"
                        title="Delete note"
                      >
                        <X size={13} />
                      </button>
                    </li>
                  ))}
                </ul>
              ) : (
                <p className="wl-none">No notes yet. Log news, plan and why you are holding.</p>
              )}
            </div>
          </section>

          <section className="card wl-detail-card">
            <header className="wl-card-head">
              <h3>Screenshots</h3>
              <span className="eyebrow">Paste or upload charts</span>
            </header>
            <div className="wl-card-body">
              <input
                ref={fileRef}
                type="file"
                accept="image/png,image/jpeg,image/webp"
                multiple
                hidden
                onChange={(event) => {
                  const files = [...(event.target.files ?? [])];
                  event.target.value = '';
                  if (files.length) void addShots(files);
                }}
              />
              <div
                className={`wl-shots${dragShots ? ' is-drag' : ''}`}
                onDragOver={(event) => {
                  event.preventDefault();
                  event.dataTransfer.dropEffect = 'copy';
                  setDragShots(true);
                }}
                onDragLeave={(event) => {
                  if (event.currentTarget.contains(event.relatedTarget as Node | null)) return;
                  setDragShots(false);
                }}
                onDrop={onDropShots}
              >
                {item.screenshots.map((url, index) => (
                  <div className="wl-shot" key={`${url.slice(-24)}-${index}`}>
                    <button
                      type="button"
                      className="wl-shot-open"
                      onClick={() => setViewerIndex(index)}
                      aria-label={`Open screenshot ${index + 1}`}
                    >
                      <img src={url} alt={`${item.symbol} chart ${index + 1}`} loading="lazy" />
                    </button>
                    <button
                      type="button"
                      className="wl-shot-del"
                      onClick={() => onUpdate({ screenshots: item.screenshots.filter((_, shotIndex) => shotIndex !== index) })}
                      aria-label={`Delete screenshot ${index + 1}`}
                      title="Delete screenshot"
                    >
                      <X size={12} />
                    </button>
                  </div>
                ))}
                <button
                  type="button"
                  className="wl-shot-add"
                  onClick={() => fileRef.current?.click()}
                  disabled={shotBusy || item.screenshots.length >= WATCH_LIMITS.screenshots}
                  title={item.screenshots.length >= WATCH_LIMITS.screenshots ? 'Screenshot limit reached' : 'Add or paste image'}
                >
                  {shotBusy ? <span className="wl-spin" aria-hidden="true" /> : <ImagePlus size={18} />}
                  <span>{shotBusy ? 'Preparing…' : 'Add or paste image'}</span>
                </button>
              </div>
            </div>
          </section>
        </div>

        <aside className="wl-detail-side">
          <ReminderCard item={item} onUpdate={onUpdate} />

          <section className="card wl-detail-card">
            <header className="wl-card-head">
              <h3>Waiting for</h3>
              <span className="eyebrow">
                {triggerDone}/{item.triggers.length}
              </span>
            </header>
            <div className="wl-card-body">
              {item.triggers.length ? (
                <ul className="wl-trigger-list">
                  {item.triggers.map((trigger, index) => (
                    <li className="wl-trigger" key={`${index}-${trigger.t}`}>
                      <button
                        type="button"
                        role="checkbox"
                        aria-checked={trigger.d}
                        className={`wl-check${trigger.d ? ' is-done' : ''}`}
                        onClick={() =>
                          onUpdate({
                            triggers: item.triggers.map((entry, entryIndex) =>
                              entryIndex === index ? { ...entry, d: !entry.d } : entry,
                            ),
                          })
                        }
                      >
                        <span className="wl-box" aria-hidden="true">
                          {trigger.d ? <Check size={12} strokeWidth={3} /> : null}
                        </span>
                        <span className="wl-trigger-text">{trigger.t}</span>
                      </button>
                      <button
                        type="button"
                        className="icon-btn icon-btn-sm"
                        onClick={() => onUpdate({ triggers: item.triggers.filter((_, entryIndex) => entryIndex !== index) })}
                        aria-label={`Remove trigger ${index + 1}`}
                        title="Remove trigger"
                      >
                        <X size={13} />
                      </button>
                    </li>
                  ))}
                </ul>
              ) : (
                <p className="wl-none">Nothing yet. Add what you are waiting for before you enter.</p>
              )}
              <div className="wl-add-row">
                <input
                  className="wl-input"
                  value={triggerDraft}
                  maxLength={WATCH_LIMITS.triggerText}
                  placeholder="e.g. Break above premarket high"
                  aria-label="New trigger"
                  onChange={(event) => setTriggerDraft(event.target.value)}
                  onKeyDown={onTriggerKey}
                />
                <button
                  type="button"
                  className="btn btn-secondary btn-sm"
                  onClick={addTrigger}
                  disabled={!triggerDraft.trim() || item.triggers.length >= WATCH_LIMITS.triggers}
                >
                  Add
                </button>
              </div>
            </div>
          </section>

          <section className="card wl-detail-card">
            <header className="wl-card-head">
              <h3>Details</h3>
            </header>
            <div className="wl-card-body wl-details-grid">
              {PRICE_FIELDS.map((field) => (
                <label className="wl-field" key={field.key}>
                  <span className="eyebrow">{field.label}</span>
                  <input
                    className="wl-input mono"
                    value={item[field.key]}
                    maxLength={WATCH_LIMITS.price}
                    placeholder={field.placeholder}
                    inputMode="decimal"
                    autoComplete="off"
                    onChange={(event) => onUpdate({ [field.key]: event.target.value })}
                  />
                </label>
              ))}
              <div className="wl-field">
                <span className="eyebrow">Bias</span>
                <Select
                  size="md"
                  className="is-block"
                  ariaLabel="Bias"
                  value={item.bias}
                  options={BIAS_OPTIONS}
                  onChange={(value) => onUpdate({ bias: value })}
                />
              </div>
              <div className="wl-field">
                <span className="eyebrow">Catalyst</span>
                <Select
                  size="md"
                  className="is-block"
                  ariaLabel="Catalyst"
                  value={item.catalyst}
                  options={CATALYST_OPTIONS}
                  onChange={(value) => onUpdate({ catalyst: value })}
                />
              </div>
              <label className="wl-field">
                <span className="eyebrow">Review date</span>
                <input
                  className="wl-input"
                  value={item.reviewDate}
                  maxLength={WATCH_LIMITS.reviewDate}
                  placeholder="Optional"
                  autoComplete="off"
                  onChange={(event) => onUpdate({ reviewDate: event.target.value })}
                />
              </label>
            </div>
          </section>
        </aside>
      </div>

      {viewerIndex !== null && item.screenshots.length ? (
        <ScreenshotViewer
          urls={item.screenshots}
          startIndex={viewerIndex}
          title={`${item.symbol} screenshots`}
          subtitle={`${item.session} · ${item.status}`}
          onClose={() => setViewerIndex(null)}
        />
      ) : null}
    </div>
  );
}
