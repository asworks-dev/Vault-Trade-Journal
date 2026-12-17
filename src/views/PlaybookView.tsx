/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useRef, useState, type DragEvent } from 'react';
import { BookOpen, Check, ImagePlus, Pencil, Plus, Share2, Trash2, X } from 'lucide-react';
import {
  STRATEGY_LIMITS,
  blankStrategy,
  numberedItems,
  strategyName,
  type Strategy,
  type StrategyRuleKey,
} from '../../shared/playbook';
import { Modal } from '../components/Overlay';
import { attachImageFiles } from '../services/imageAttach';
import { loadPdfImages, loadPdfLogo } from '../services/pdf/pdfImages';
import { buildStrategyPdf, strategyPdfFileName } from '../services/pdf/playbookPdf';
import { useVault } from '../store';
import { ScreenshotViewer } from './TradeDrawer';

interface RuleSection {
  key: StrategyRuleKey;
  label: string;
  /** Singular name used by the editor's input labels. */
  noun: string;
}

/** Titles match the strategy sheet, in the same order. */
const RULE_SECTIONS: RuleSection[] = [
  { key: 'entry', label: 'Entry rules', noun: 'Entry rule' },
  { key: 'exit', label: 'Exit rules', noun: 'Exit rule' },
  { key: 'risk', label: 'Risk rules', noun: 'Risk rule' },
  { key: 'manage', label: 'Trade management', noun: 'Management rule' },
  { key: 'nogo', label: 'Do not trade when', noun: 'No-trade rule' },
  { key: 'mind', label: 'Mindset rules', noun: 'Mindset rule' },
  { key: 'review', label: 'Review after every trade', noun: 'Review rule' },
];

function pad2(value: number): string {
  return String(value).padStart(2, '0');
}

function PlaybookSheet({
  strategy,
  ticks,
  onToggleTick,
  onOpenShot,
  onEditSlot,
  onAddShot,
}: {
  strategy: Strategy;
  ticks: number[];
  onToggleTick: (index: number) => void;
  onOpenShot: (index: number) => void;
  /** Opens the editor so an empty screenshot slot can receive an image. */
  onEditSlot: (index: number) => void;
  onAddShot: () => void;
}) {
  const thesis = strategy.thesis.trim();
  const profileRows = strategy.profile.filter((row) => row.k.trim() || row.v.trim());
  const checklist = strategy.checklist
    .map((text, index) => ({ text: text.trim(), index }))
    .filter((item) => Boolean(item.text));
  const doneCount = checklist.filter((item) => ticks.includes(item.index)).length;
  const sections = RULE_SECTIONS.map((section) => ({
    ...section,
    items: numberedItems(strategy[section.key]),
  }));
  const visibleSections = sections.filter((section) => section.items.length > 0);
  const shots = strategy.screenshots.map((shot, index) => ({ ...shot, index }));

  return (
    <article className="pb-sheet">
      <div className="pb-hero-row">
        <section className="card pb-thesis-card">
          <span className="eyebrow">The thesis</span>
          <h2 className="pb-title">{strategyName(strategy)}</h2>
          <p className={`pb-thesis${thesis ? '' : ' is-empty'}`}>
            {thesis || 'No thesis written yet. Use Edit to say what edge this setup has and why it should keep working.'}
          </p>
        </section>

        <section className="card pb-profile" aria-label="Strategy profile">
          <span className="eyebrow">Strategy profile</span>
          {profileRows.length ? (
            <dl className="pb-profile-list">
              {profileRows.map((row, index) => (
                <div className="pb-profile-row" key={`${index}-${row.k}`}>
                  <dt>{row.k.trim() || '—'}</dt>
                  <dd className={row.v.trim() ? '' : 'is-empty'}>{row.v.trim() || '—'}</dd>
                </div>
              ))}
            </dl>
          ) : (
            <p className="pb-none pb-profile-empty">
              No profile filled in yet. Use Edit to add markets, timeframes and risk.
            </p>
          )}
        </section>
      </div>

      <section className="card pb-checklist" aria-label="Pre-trade checklist">
        <header className="pb-card-head">
          <span className="eyebrow pb-eyebrow-teal">Pre-trade checklist</span>
          <span
            className={`pb-ready${checklist.length && doneCount === checklist.length ? ' is-complete' : ''}`}
          >
            {doneCount} of {checklist.length} ready
          </span>
        </header>
        {checklist.length ? (
          <ul className="pb-check-grid">
            {checklist.map((item) => {
              const done = ticks.includes(item.index);
              return (
                <li key={item.index}>
                  <button
                    type="button"
                    className={`pb-check${done ? ' is-done' : ''}`}
                    aria-pressed={done}
                    onClick={() => onToggleTick(item.index)}
                  >
                    <span className="pb-check-box" aria-hidden="true">
                      {done ? <Check size={12} strokeWidth={3} /> : null}
                    </span>
                    <span className="pb-check-text">{item.text}</span>
                  </button>
                </li>
              );
            })}
          </ul>
        ) : (
          <p className="pb-none pb-pad">
            No checklist items yet. Use Edit to add the checks you run before every trade.
          </p>
        )}
      </section>

      {visibleSections.length ? (
        <div className="pb-rule-grid">
          {visibleSections.map((section) => (
            <section className={`card pb-rule pb-tone-${section.key}`} key={section.key}>
              <h3 className="pb-rule-title">{section.label}</h3>
              <ol className="pb-rule-list">
                {section.items.map((item) => (
                  <li key={item.n}>
                    <span className="pb-rule-num mono">{item.n}</span>
                    <span>{item.t}</span>
                  </li>
                ))}
              </ol>
            </section>
          ))}
        </div>
      ) : (
        <section className="card pb-rules-empty">
          <p className="pb-none">
            No rules written yet. Use Edit to add entry, exit, risk and review rules so the plan is
            on paper before the next trade.
          </p>
        </section>
      )}

      <section className="card pb-refs" aria-label="Reference screenshots">
        <header className="pb-card-head pb-refs-head">
          <div>
            <span className="eyebrow">Reference screenshots</span>
            <p className="pb-refs-hint">
              Drop an image on a slot, then retype its caption. Add as many extra slots as you need.
            </p>
          </div>
          <button
            type="button"
            className="btn btn-secondary btn-sm"
            onClick={onAddShot}
            disabled={strategy.screenshots.length >= STRATEGY_LIMITS.screenshots}
            title={
              strategy.screenshots.length >= STRATEGY_LIMITS.screenshots
                ? `A strategy holds up to ${STRATEGY_LIMITS.screenshots} screenshots`
                : 'Add another reference slot'
            }
          >
            <Plus size={13} />
            Add screenshot
          </button>
        </header>
        {shots.length ? (
          <div className="pb-ref-grid">
            {shots.map((shot) => (
              <figure className="pb-ref" key={shot.index}>
                {shot.url ? (
                  <button
                    type="button"
                    className="pb-ref-img"
                    onClick={() => onOpenShot(shot.index)}
                    aria-label={`Open ${shot.caption.trim() || 'reference screenshot'}`}
                  >
                    <img src={shot.url} alt={shot.caption.trim() || 'Reference chart'} loading="lazy" />
                  </button>
                ) : (
                  <button
                    type="button"
                    className="pb-ref-drop"
                    onClick={() => onEditSlot(shot.index)}
                    aria-label={`Add an image to slot ${shot.index + 1} (opens the editor)`}
                    title="Open the editor to drop an image here"
                  >
                    <ImagePlus size={18} />
                    <span>Drop image</span>
                  </button>
                )}
                <figcaption>{shot.caption.trim() || `Reference ${shot.index + 1}`}</figcaption>
              </figure>
            ))}
          </div>
        ) : (
          <p className="pb-none pb-pad">
            No reference slots yet. Use Add screenshot to create one for your charts.
          </p>
        )}
      </section>
    </article>
  );
}

function ListEditor({
  items,
  onChange,
  placeholder,
  addLabel,
  noun,
  max,
  numbered,
}: {
  items: string[];
  onChange: (next: string[]) => void;
  placeholder: string;
  addLabel: string;
  noun: string;
  max: number;
  numbered?: boolean;
}) {
  return (
    <div className="pb-list-editor">
      {items.map((text, index) => (
        <div className="pb-edit-row" key={index}>
          {numbered ? (
            <span className="pb-rule-num mono">{pad2(index + 1)}</span>
          ) : (
            <span className="pb-edit-dot" aria-hidden="true" />
          )}
          <input
            className="pb-input"
            value={text}
            maxLength={STRATEGY_LIMITS.listItem}
            placeholder={placeholder}
            onChange={(event) =>
              onChange(items.map((entry, entryIndex) => (entryIndex === index ? event.target.value : entry)))
            }
            aria-label={`${noun} ${index + 1}`}
          />
          <button
            type="button"
            className="icon-btn icon-btn-sm"
            onClick={() => onChange(items.filter((_, entryIndex) => entryIndex !== index))}
            aria-label={`Remove ${noun.toLowerCase()} ${index + 1}`}
            title="Remove"
          >
            <X size={13} />
          </button>
        </div>
      ))}
      <button
        type="button"
        className="btn btn-ghost btn-sm pb-add-row"
        onClick={() => onChange([...items, ''])}
        disabled={items.length >= max}
        title={items.length >= max ? `A list holds up to ${max} entries` : addLabel}
      >
        <Plus size={13} />
        {addLabel}
      </button>
    </div>
  );
}

function StrategyEditor({
  strategy,
  onChange,
  onChangeChecklist,
}: {
  strategy: Strategy;
  onChange: (patch: Partial<Strategy>) => void;
  onChangeChecklist: (next: string[]) => void;
}) {
  const { actions } = useVault();
  const fileRef = useRef<HTMLInputElement>(null);
  const [pendingSlot, setPendingSlot] = useState<number | null>(null);
  const [busySlot, setBusySlot] = useState<number | null>(null);
  const [dragSlot, setDragSlot] = useState<number | null>(null);

  const updateShot = (index: number, patch: Partial<{ url: string; caption: string }>) => {
    onChange({
      screenshots: strategy.screenshots.map((shot, shotIndex) =>
        shotIndex === index ? { ...shot, ...patch } : shot,
      ),
    });
  };

  const removeShot = (index: number) => {
    onChange({ screenshots: strategy.screenshots.filter((_, shotIndex) => shotIndex !== index) });
  };

  const addCustomShot = () => {
    if (strategy.screenshots.length >= STRATEGY_LIMITS.screenshots) {
      actions.notify(`A strategy holds up to ${STRATEGY_LIMITS.screenshots} reference screenshots.`, 'error');
      return;
    }
    onChange({ screenshots: [...strategy.screenshots, { url: '', caption: 'Custom screenshot' }] });
  };

  const pickForSlot = (index: number) => {
    if (busySlot !== null) return;
    setPendingSlot(index);
    fileRef.current?.click();
  };

  const attachToSlot = async (index: number, files: File[]) => {
    if (!strategy.screenshots[index] || busySlot !== null) return;
    setBusySlot(index);
    try {
      const result = await attachImageFiles(files, actions.attachScreenshots);
      if (result.error) actions.notify(result.error, 'error');
      if (!result.urls.length) return;
      const next = strategy.screenshots.map((shot, shotIndex) =>
        shotIndex === index ? { ...shot, url: result.urls[0] } : shot,
      );
      // Extra images dropped together become their own custom slots.
      const room = Math.max(0, STRATEGY_LIMITS.screenshots - next.length);
      result.urls.slice(1, 1 + room).forEach((url) => next.push({ url, caption: 'Custom screenshot' }));
      if (result.urls.length - 1 > room) {
        actions.notify(`Kept the first ${STRATEGY_LIMITS.screenshots} screenshots; the rest did not fit.`, 'info');
      }
      onChange({ screenshots: next });
    } finally {
      setBusySlot(null);
    }
  };

  const onSlotDrop = (index: number, event: DragEvent<HTMLDivElement>) => {
    event.preventDefault();
    setDragSlot(null);
    const files = [...event.dataTransfer.files];
    if (files.length) void attachToSlot(index, files);
  };

  const updateProfileRow = (index: number, patch: Partial<{ k: string; v: string }>) => {
    onChange({
      profile: strategy.profile.map((row, rowIndex) => (rowIndex === index ? { ...row, ...patch } : row)),
    });
  };

  const removeProfileRow = (index: number) => {
    onChange({ profile: strategy.profile.filter((_, rowIndex) => rowIndex !== index) });
  };

  const addProfileRow = () => {
    if (strategy.profile.length >= STRATEGY_LIMITS.profileRows) return;
    onChange({ profile: [...strategy.profile, { k: '', v: '' }] });
  };

  return (
    <div className="pb-editor">
      <input
        ref={fileRef}
        type="file"
        accept="image/png,image/jpeg,image/webp"
        multiple
        hidden
        onChange={(event) => {
          const files = [...(event.target.files ?? [])];
          event.target.value = '';
          if (files.length && pendingSlot !== null) void attachToSlot(pendingSlot, files);
        }}
      />

      <div className="pb-edit-top">
        <section className="card pb-edit-card pb-edit-sheet">
          <header className="pb-edit-head">
            <h3>Strategy sheet</h3>
            <span className="pb-edit-meta">Changes save as you type</span>
          </header>
        <div className="pb-edit-body">
          <label className="pb-field">
            <span className="eyebrow">Strategy name</span>
            <input
              className="pb-input pb-input-lg"
              value={strategy.name}
              maxLength={STRATEGY_LIMITS.name}
              placeholder="Untitled strategy"
              onChange={(event) => onChange({ name: event.target.value })}
            />
          </label>
          <label className="pb-field">
            <span className="eyebrow">The thesis</span>
            <textarea
              className="pb-input pb-textarea"
              rows={3}
              value={strategy.thesis}
              maxLength={STRATEGY_LIMITS.thesis}
              placeholder="What edge does this setup have, and why should it keep working?"
              onChange={(event) => onChange({ thesis: event.target.value })}
            />
          </label>
        </div>
        </section>

        <section className="card pb-edit-card">
          <header className="pb-edit-head">
            <h3>Strategy profile</h3>
            <span className="pb-edit-meta">
              {strategy.profile.length} of {STRATEGY_LIMITS.profileRows} rows
            </span>
          </header>
        <div className="pb-profile-edit">
          {strategy.profile.map((row, index) => (
            <div className="pb-profile-edit-row" key={index}>
              <input
                className="pb-input pb-input-key"
                value={row.k}
                maxLength={STRATEGY_LIMITS.profileKey}
                placeholder="Label"
                aria-label={`Profile label ${index + 1}`}
                onChange={(event) => updateProfileRow(index, { k: event.target.value })}
              />
              <input
                className="pb-input"
                value={row.v}
                maxLength={STRATEGY_LIMITS.profileValue}
                placeholder="Value"
                aria-label={`Profile value ${index + 1}`}
                onChange={(event) => updateProfileRow(index, { v: event.target.value })}
              />
              <button
                type="button"
                className="icon-btn icon-btn-sm"
                onClick={() => removeProfileRow(index)}
                aria-label={`Remove profile row ${index + 1}`}
                title="Remove row"
              >
                <X size={13} />
              </button>
            </div>
          ))}
          <button
            type="button"
            className="btn btn-ghost btn-sm pb-add-row"
            onClick={addProfileRow}
            disabled={strategy.profile.length >= STRATEGY_LIMITS.profileRows}
          >
            <Plus size={13} />
            Add profile row
          </button>
          </div>
        </section>
      </div>

      <div className="pb-rule-grid">
        {RULE_SECTIONS.map((section) => (
          <section className={`pb-rule card pb-tone-${section.key}`} key={section.key}>
            <header className="pb-rule-head">
              <h3 className="pb-rule-title">{section.label}</h3>
              <span className="pb-rule-count">
                {strategy[section.key].length} of {STRATEGY_LIMITS.listItems}
              </span>
            </header>
            <ListEditor
              items={strategy[section.key]}
              onChange={(next) => onChange({ [section.key]: next })}
              placeholder={`Write a ${section.label.toLowerCase()} rule…`}
              addLabel="Add rule"
              noun={section.noun}
              max={STRATEGY_LIMITS.listItems}
              numbered
            />
          </section>
        ))}
      </div>

      <section className="card pb-edit-card">
        <header className="pb-edit-head">
          <h3>Pre-trade checklist</h3>
          <span className="pb-edit-meta">
            {strategy.checklist.length} of {STRATEGY_LIMITS.listItems}
          </span>
        </header>
          <ListEditor
            items={strategy.checklist}
            onChange={onChangeChecklist}
            placeholder="e.g. Higher-timeframe trend is clear"
            addLabel="Add check"
            noun="Checklist item"
            max={STRATEGY_LIMITS.listItems}
          />
      </section>

      <section className="card pb-edit-card">
        <header className="pb-edit-head">
          <div>
            <h3>Reference screenshots</h3>
            <p className="pb-edit-note">Drop an image on a slot, then retype its caption. Add as many extra slots as you need.</p>
          </div>
          <span className="pb-edit-meta">
            {strategy.screenshots.length} of {STRATEGY_LIMITS.screenshots}
          </span>
        </header>
            <div className="pb-ref-edit-grid">
              {strategy.screenshots.map((shot, index) => (
                <div className="pb-shot-edit" key={index}>
                  <div
                    className={`pb-shot-slot${shot.url ? ' has-image' : ''}${dragSlot === index ? ' is-drag' : ''}`}
                    onDragOver={(event) => {
                      event.preventDefault();
                      event.dataTransfer.dropEffect = 'copy';
                      setDragSlot(index);
                    }}
                    onDragLeave={(event) => {
                      if (event.currentTarget.contains(event.relatedTarget as Node | null)) return;
                      setDragSlot((current) => (current === index ? null : current));
                    }}
                    onDrop={(event) => onSlotDrop(index, event)}
                  >
                    {shot.url ? (
                      <button
                        type="button"
                        className="pb-shot-preview"
                        onClick={() => pickForSlot(index)}
                        disabled={busySlot !== null}
                        title="Click to replace the image"
                      >
                        <img src={shot.url} alt={shot.caption.trim() || `Reference ${index + 1}`} />
                        <span className="pb-shot-replace">
                          <ImagePlus size={13} />
                          {busySlot === index ? 'Preparing…' : 'Replace'}
                        </span>
                      </button>
                    ) : (
                      <button
                        type="button"
                        className="pb-shot-drop"
                        onClick={() => pickForSlot(index)}
                        disabled={busySlot !== null}
                      >
                        {busySlot === index ? (
                          <span className="pb-shot-spin" aria-hidden="true" />
                        ) : (
                          <ImagePlus size={18} />
                        )}
                        <span>{busySlot === index ? 'Preparing…' : 'Drop image'}</span>
                        <small>or click to choose</small>
                      </button>
                    )}
                    <button
                      type="button"
                      className="pb-shot-remove"
                      onClick={() => removeShot(index)}
                      aria-label={`Remove screenshot slot ${index + 1}`}
                      title="Remove slot"
                    >
                      <X size={12} />
                    </button>
                  </div>
                  <input
                    className="pb-input pb-shot-caption"
                    value={shot.caption}
                    maxLength={STRATEGY_LIMITS.screenshotCaption}
                    placeholder="Caption"
                    aria-label={`Caption for screenshot ${index + 1}`}
                    onChange={(event) => updateShot(index, { caption: event.target.value })}
                  />
                </div>
              ))}
            </div>
        <button
          type="button"
          className="btn btn-secondary btn-sm pb-add-shot"
          onClick={addCustomShot}
          disabled={strategy.screenshots.length >= STRATEGY_LIMITS.screenshots}
        >
          <Plus size={13} />
          Add screenshot
        </button>
      </section>
    </div>
  );
}

export function PlaybookView() {
  const { strategies, actions, mode } = useVault();
  const [activeId, setActiveId] = useState<string | null>(strategies[0]?.id ?? null);
  const [editing, setEditing] = useState(false);
  const [ticks, setTicks] = useState<Record<string, number[]>>({});
  const [viewShot, setViewShot] = useState<number | null>(null);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [shareBusy, setShareBusy] = useState(false);

  const foundIndex = strategies.findIndex((strategy) => strategy.id === activeId);
  const activeIndex = foundIndex >= 0 ? foundIndex : 0;
  const active = strategies[activeIndex] ?? null;

  const selectStrategy = (id: string) => {
    setActiveId(id);
    setViewShot(null);
    setConfirmDelete(false);
  };

  const addStrategy = () => {
    if (strategies.length >= STRATEGY_LIMITS.strategies) {
      actions.notify(`The playbook holds up to ${STRATEGY_LIMITS.strategies} strategies.`, 'error');
      return;
    }
    const next = blankStrategy(`Strategy ${strategies.length + 1}`);
    void actions.saveStrategies([...strategies, next]);
    setActiveId(next.id);
    setEditing(true);
    setViewShot(null);
    setConfirmDelete(false);
  };

  const updateActive = (patch: Partial<Strategy>) => {
    if (!active) return;
    const next = strategies.map((strategy) =>
      strategy.id === active.id ? { ...strategy, ...patch } : strategy,
    );
    void actions.saveStrategies(next);
  };

  const toggleTick = (strategyId: string, index: number) => {
    setTicks((previous) => {
      const list = previous[strategyId] ?? [];
      return {
        ...previous,
        [strategyId]: list.includes(index) ? list.filter((entry) => entry !== index) : [...list, index],
      };
    });
  };

  /** From the sheet: add a blank slot and open the editor so it can be filled. */
  const addShotFromView = () => {
    if (!active) return;
    if (active.screenshots.length >= STRATEGY_LIMITS.screenshots) {
      actions.notify(`A strategy holds up to ${STRATEGY_LIMITS.screenshots} reference screenshots.`, 'error');
      return;
    }
    updateActive({
      screenshots: [...active.screenshots, { url: '', caption: 'Custom screenshot' }],
    });
    setEditing(true);
    setConfirmDelete(false);
  };

  const deleteActive = () => {
    if (!active) return;
    const remaining = strategies.filter((strategy) => strategy.id !== active.id);
    const nextActive = remaining[Math.min(activeIndex, remaining.length - 1)] ?? null;
    void actions.saveStrategies(remaining);
    actions.notify(`Deleted “${strategyName(active)}”.`, 'info');
    setActiveId(nextActive?.id ?? null);
    setEditing(false);
    setConfirmDelete(false);
    setViewShot(null);
  };

  const sharePdf = async () => {
    if (!active || shareBusy) return;
    setShareBusy(true);
    try {
      const [images, logo] = await Promise.all([
        loadPdfImages(active.screenshots.map((shot) => shot.url), actions.readImage),
        loadPdfLogo(),
      ]);
      const bytes = buildStrategyPdf(active, images, logo);
      const result = await actions.savePdf(strategyPdfFileName(active), bytes);
      if (!result) return;
      if (result.saved) {
        actions.notify(
          mode === 'preview' ? 'Strategy PDF downloaded.' : `Saved to ${result.path ?? 'the selected folder'}.`,
          'success',
        );
      } else if (!result.canceled) {
        actions.notify('The PDF was not saved.', 'error');
      }
    } finally {
      setShareBusy(false);
    }
  };

  const activeTicks = active ? ticks[active.id] ?? [] : [];
  const shotList =
    active && viewShot !== null
      ? active.screenshots
          .map((shot, index) => ({ ...shot, index }))
          .filter((shot) => Boolean(shot.url))
      : [];

  return (
    <div className="page playbook-page">
      <div className="page-head">
        <div>
          <span className="eyebrow">Strategy &amp; discipline</span>
          <h1>Playbook &amp; Rules</h1>
          <p>Every strategy, its rules and its proof, in one place. Share any of them as a PDF.</p>
        </div>
        <div className="page-head-actions">
          {active && !editing ? (
            <button
              type="button"
              className="btn btn-secondary"
              onClick={() => void sharePdf()}
              disabled={shareBusy}
            >
              <Share2 size={14} />
              {shareBusy ? 'Building PDF…' : 'Share as PDF'}
            </button>
          ) : null}
          {active ? (
            <button
              type="button"
              className={`btn ${editing ? 'btn-secondary' : 'btn-primary'}`}
              onClick={addStrategy}
              title="Add another strategy sheet"
            >
              <Plus size={14} />
              New strategy
            </button>
          ) : null}
        </div>
      </div>

      {strategies.length > 0 ? (
        <div className="pb-tabs-row">
          <div className="pb-tabs" role="tablist" aria-label="Strategies">
            {strategies.map((strategy) => (
              <button
                key={strategy.id}
                type="button"
                role="tab"
                aria-selected={active?.id === strategy.id}
                className={`pb-tab${active?.id === strategy.id ? ' is-active' : ''}`}
                onClick={() => selectStrategy(strategy.id)}
                title={strategyName(strategy)}
              >
                <span>{strategyName(strategy)}</span>
              </button>
            ))}
          </div>
          {active ? (
            <button
              type="button"
              className={`btn btn-sm pb-edit-toggle${editing ? ' btn-primary' : ' btn-ghost'}`}
              onClick={() => {
                setEditing((value) => !value);
                setConfirmDelete(false);
              }}
              aria-pressed={editing}
            >
              {editing ? <Check size={14} /> : <Pencil size={13} />}
              {editing ? 'Done' : 'Edit'}
            </button>
          ) : null}
        </div>
      ) : null}

      {!active ? (
        <section className="card pb-empty">
          <span className="pb-empty-icon" aria-hidden="true">
            <BookOpen size={22} />
          </span>
          <span className="eyebrow">A clean playbook</span>
          <h2>Write your first strategy.</h2>
          <p>
            A strategy sheet holds the thesis, the profile, the pre-trade checklist and the rules —
            entry, exit, risk, management and review. Tick checks before a trade, attach reference
            charts, and share the sheet as a PDF.
          </p>
          <button type="button" className="btn btn-primary" onClick={addStrategy}>
            <Plus size={14} />
            New strategy
          </button>
        </section>
      ) : editing ? (
        <StrategyEditor
          strategy={active}
          onChange={updateActive}
          onChangeChecklist={(next) => {
            setTicks((previous) => ({ ...previous, [active.id]: [] }));
            updateActive({ checklist: next });
          }}
        />
      ) : (
        <PlaybookSheet
          strategy={active}
          ticks={activeTicks}
          onToggleTick={(index) => toggleTick(active.id, index)}
          onOpenShot={(index) => setViewShot(index)}
          onEditSlot={(index) => {
            // Enter the editor; the slot is ready for a new image there.
            setViewShot(null);
            setEditing(true);
            setConfirmDelete(false);
            actions.notify(`Slot ${index + 1} is ready — drop or choose an image in the editor.`, 'info');
          }}
          onAddShot={addShotFromView}
        />
      )}

      {active && editing ? (
        <section className="pb-danger">
          <div>
            <strong>Delete this strategy</strong>
            <span>Removes the sheet, its rules and its reference screenshots from the playbook.</span>
          </div>
          <button type="button" className="btn btn-danger" onClick={() => setConfirmDelete(true)}>
            <Trash2 size={14} />
            Delete strategy
          </button>
        </section>
      ) : null}

      {active && viewShot !== null ? (
        <ScreenshotViewer
          urls={shotList.map((shot) => shot.url)}
          startIndex={Math.max(
            0,
            shotList.findIndex((shot) => shot.index === viewShot),
          )}
          title={`${strategyName(active)} references`}
          subtitle="Reference screenshots"
          onClose={() => setViewShot(null)}
        />
      ) : null}

      {active && confirmDelete ? (
        <Modal
          title="Delete this strategy?"
          subtitle="The sheet, rules and reference screenshots will be removed from the playbook."
          onClose={() => setConfirmDelete(false)}
          footer={
            <>
              <button type="button" className="btn btn-ghost" onClick={() => setConfirmDelete(false)}>
                Cancel
              </button>
              <button type="button" className="btn btn-danger" onClick={deleteActive}>
                <Trash2 size={14} />
                Delete strategy
              </button>
            </>
          }
        >
          <p className="pb-confirm-text">
            “{strategyName(active)}” will be deleted. This cannot be undone.
          </p>
        </Modal>
      ) : null}
    </div>
  );
}
