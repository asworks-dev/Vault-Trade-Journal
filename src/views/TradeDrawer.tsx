/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import {
  forwardRef,
  useCallback,
  useEffect,
  useImperativeHandle,
  useMemo,
  useRef,
  useState,
  type DragEvent,
  type FormEvent,
} from 'react';
import {
  AlertTriangle,
  Check,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  Download,
  FileText,
  ImagePlus,
  Pencil,
  Plus,
  Trash2,
  X,
} from 'lucide-react';
import type { PdfSaveResult, Trade } from '../../shared/types';
import { SAVED_SYMBOL_LIMIT, uid } from '../../shared/defaults';
import { calculateRr, formatRr } from '../../shared/rr';
import { useVault } from '../store';
import {
  currencySymbol,
  dayTitle,
  money,
  outcomeClass,
  outcomeLabel,
  percent,
  tradeMovePct,
  tradeOutcome,
  type TradeOutcome,
} from '../services/format';
import { aggregate } from '../services/metrics';
import { buildDayPdf, buildTradePdf, dayPdfFileName, tradePdfFileName } from '../services/pdf/journalPdf';
import { loadPdfImages, loadPdfLogo } from '../services/pdf/pdfImages';
import { prepareScreenshot } from '../services/screenshots';
import { Drawer, Modal } from '../components/Overlay';
import { Select } from '../components/Select';
import { TimeField } from '../components/TimeField';

interface TradeDrawerProps {
  date: string;
  startCreating?: boolean;
  onClose: () => void;
}

interface Draft {
  symbol: string;
  entryPrice: string;
  stopLoss: string;
  rrRisk: string;
  rrReward: string;
  takeProfits: string[];
  shares: string;
  entryTime: string;
  exitTime: string;
  percentage: string;
  resultAmount: string;
  outcome: TradeOutcome;
  notes: string;
  screenshots: string[];
}

const OUTCOMES: TradeOutcome[] = ['WIN', 'LOSS', 'BREAKEVEN'];

export interface TradeFormHandle {
  /** Saves the draft when it holds something usable; used when the drawer is closed. */
  autoSave: () => Promise<{ status: 'saved' | 'empty' | 'invalid'; message?: string }>;
}

function round2(value: number): number {
  return Math.round(value * 100) / 100;
}

/** Days from today: negative is past, zero is today, positive is future. */
function dayOffsetFromToday(date: string): number {
  const [year, month, day] = date.split('-').map(Number);
  const target = Date.UTC(year, month - 1, day);
  const now = new Date();
  const today = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
  return Math.round((target - today) / 86_400_000);
}

function draftFrom(trade: Trade | null): Draft {
  if (!trade) {
    return {
      symbol: '',
      entryPrice: '',
      stopLoss: '',
      // Blank means automatic: the form derives RR from the trade prices.
      rrRisk: '',
      rrReward: '',
      takeProfits: [''],
      shares: '',
      entryTime: '',
      exitTime: '',
      percentage: '',
      resultAmount: '',
      outcome: 'WIN',
      notes: '',
      screenshots: [],
    };
  }
  const outcome = tradeOutcome(trade);
  const [rrRisk = '', rrReward = ''] = (trade.rr ?? '').split(':');
  return {
    symbol: trade.symbol,
    entryPrice: String(trade.entryPrice),
    stopLoss: trade.stopLoss != null ? String(trade.stopLoss) : '',
    rrRisk,
    rrReward,
    // Older tickets only stored an exit price. Keep it as the first target so
    // editing an old trade never loses its take profit.
    takeProfits: trade.takeProfits?.length
      ? trade.takeProfits.map((value) => String(value))
      : trade.exitPrice > 0
        ? [String(trade.exitPrice)]
        : [''],
    shares: trade.shares != null ? String(trade.shares) : '',
    entryTime: trade.entryTime ?? '',
    exitTime: trade.exitTime ?? '',
    percentage: trade.percentage != null ? String(trade.percentage) : '',
    resultAmount: outcome === 'BREAKEVEN' ? '' : Math.abs(trade.result).toFixed(2),
    outcome,
    notes: trade.notes,
    screenshots: trade.screenshots ?? [],
  };
}

function parseAmountInput(value: string): { amount: string; sign: '' | '+' | '-' } {
  let raw = value.replace(/[$,\s]/g, '');
  let sign: '' | '+' | '-' = '';
  if (raw.startsWith('+')) {
    sign = '+';
    raw = raw.slice(1);
  } else if (raw.startsWith('-')) {
    sign = '-';
    raw = raw.slice(1);
  }
  let digits = raw.replace(/[^0-9.]/g, '');
  const firstDot = digits.indexOf('.');
  if (firstDot >= 0) {
    digits = `${digits.slice(0, firstDot + 1)}${digits.slice(firstDot + 1).replace(/\./g, '')}`;
  }
  return { amount: digits, sign };
}

function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

const TradeForm = forwardRef<TradeFormHandle, {
  trade: Trade | null;
  date: string;
  onCancel: () => void;
  onSave: (trade: Trade) => void;
}>(function TradeForm({ trade, date, onCancel, onSave }, ref) {
  const { actions, settings } = useVault();
  const [draft, setDraft] = useState<Draft>(() => draftFrom(trade));
  const [error, setError] = useState<string | null>(null);
  const [symbolSaving, setSymbolSaving] = useState(false);
  const [newScreenshots, setNewScreenshots] = useState<string[]>([]);
  const [viewShot, setViewShot] = useState<number | null>(null);
  const [shotPulse, setShotPulse] = useState(0);
  const [imageBusy, setImageBusy] = useState(false);
  const [saving, setSaving] = useState(false);
  const [formDrag, setFormDrag] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);
  const savedRef = useRef(false);

  const set = (patch: Partial<Draft>) => setDraft((previous) => ({ ...previous, ...patch }));
  const formShots = useMemo(
    () => [
      ...draft.screenshots.map((url) => ({ url, isNew: false })),
      ...newScreenshots.map((url) => ({ url, isNew: true })),
    ],
    [draft.screenshots, newScreenshots],
  );

  // The desktop ticket takes 1–6 letters, so it only offers saved symbols it can use.
  const pickableSymbols = useMemo(
    () => settings.savedSymbols.filter((symbol) => /^[A-Z]{1,6}$/.test(symbol)),
    [settings.savedSymbols],
  );
  const cleanSymbol = draft.symbol.trim().toUpperCase();
  const canSaveSymbol = /^[A-Z]{1,6}$/.test(cleanSymbol);
  const symbolIsSaved = canSaveSymbol && settings.savedSymbols.includes(cleanSymbol);

  const saveSymbol = async () => {
    if (!canSaveSymbol || symbolIsSaved || symbolSaving) return;
    if (settings.savedSymbols.length >= SAVED_SYMBOL_LIMIT) {
      actions.notify(`You can keep up to ${SAVED_SYMBOL_LIMIT} saved symbols.`, 'info');
      return;
    }
    setSymbolSaving(true);
    const next = [...settings.savedSymbols, cleanSymbol].sort();
    const saved = await actions.updateSettings({ savedSymbols: next });
    setSymbolSaving(false);
    if (saved) actions.notify(`${cleanSymbol} saved to your symbols.`, 'success');
  };

  const removeSymbols = async (symbols: string[]) => {
    const drop = new Set(symbols);
    const next = settings.savedSymbols.filter((symbol) => !drop.has(symbol));
    if (next.length === settings.savedSymbols.length) return;
    const saved = await actions.updateSettings({ savedSymbols: next });
    if (saved) {
      actions.notify(
        symbols.length === 1
          ? `${symbols[0]} removed from saved symbols.`
          : `${symbols.length} symbols removed from saved symbols.`,
        'success',
      );
    }
  };

  const autoRr = useMemo(
    () =>
      calculateRr({
        entry: Number(draft.entryPrice),
        stop: Number(draft.stopLoss),
        targets: draft.takeProfits.map(Number),
      }),
    [draft.entryPrice, draft.stopLoss, draft.takeProfits],
  );
  const [autoRisk = '', autoReward = ''] = autoRr?.split(':') ?? [];
  const usingAutoRr = !draft.rrRisk.trim() && !draft.rrReward.trim();

  const chooseFile = () => fileRef.current?.click();

  const handleFiles = useCallback(async (files: File[]) => {
    const images = files.filter((file) => file.type.startsWith('image/'));
    if (!images.length) return;
    setError(null);
    setImageBusy(true);
    const prepared: string[] = [];
    let failure: string | null = null;
    for (const file of images) {
      try {
        prepared.push(await prepareScreenshot(file));
      } catch (prepareError) {
        failure ??= messageOf(prepareError);
      }
    }
    if (prepared.length) {
      setNewScreenshots((previous) => [...previous, ...prepared]);
      // Remounting the drop zone restarts its glow, so every new image — not
      // just the first one — visibly lands in the gallery.
      setShotPulse((value) => value + 1);
    }
    if (failure) {
      setError(
        prepared.length
          ? `${failure} The other ${prepared.length === 1 ? 'image was' : 'images were'} added.`
          : failure,
      );
    }
    setImageBusy(false);
  }, []);

  const removeScreenshot = (index: number) => {
    const savedCount = draft.screenshots.length;
    if (index < savedCount) {
      set({ screenshots: draft.screenshots.filter((_, itemIndex) => itemIndex !== index) });
    } else {
      setNewScreenshots((current) =>
        current.filter((_, itemIndex) => itemIndex !== index - savedCount),
      );
    }
  };

  /** A screenshot copied to the clipboard pastes straight into this trade. */
  useEffect(() => {
    const onPaste = (event: ClipboardEvent) => {
      const items = Array.from(event.clipboardData?.items ?? []);
      const files = items
        .filter((item) => item.kind === 'file' && item.type.startsWith('image/'))
        .map((item) => item.getAsFile())
        .filter((file): file is File => file !== null);
      if (!files.length) return;
      event.preventDefault();
      void handleFiles(files);
    };
    document.addEventListener('paste', onPaste);
    return () => document.removeEventListener('paste', onPaste);
  }, [handleFiles]);

  const hasFiles = (event: DragEvent<HTMLFormElement>) =>
    Array.from(event.dataTransfer.types).includes('Files');

  const onDragEnter = (event: DragEvent<HTMLFormElement>) => {
    if (!hasFiles(event)) return;
    event.preventDefault();
    setFormDrag(true);
  };

  const onDragOver = (event: DragEvent<HTMLFormElement>) => {
    if (!hasFiles(event)) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = 'copy';
  };

  const onDragLeave = (event: DragEvent<HTMLFormElement>) => {
    if (event.currentTarget.contains(event.relatedTarget as Node | null)) return;
    setFormDrag(false);
  };

  const onDrop = (event: DragEvent<HTMLFormElement>) => {
    if (!event.dataTransfer.files?.length) return;
    event.preventDefault();
    setFormDrag(false);
    const files = Array.from(event.dataTransfer.files ?? []);
    if (files.length) void handleFiles(files);
  };

  const setOutcome = (outcome: TradeOutcome) => {
    set({
      outcome,
      ...(outcome === 'BREAKEVEN' ? { resultAmount: '' } : {}),
    });
  };

  const onAmountChange = (value: string) => {
    const parsed = parseAmountInput(value);
    set({
      resultAmount: parsed.amount,
      ...(parsed.sign === '+' ? { outcome: 'WIN' as TradeOutcome } : {}),
      ...(parsed.sign === '-' ? { outcome: 'LOSS' as TradeOutcome } : {}),
    });
  };

  const onAmountBlur = () => {
    if (draft.resultAmount && Number(draft.resultAmount) === 0) {
      set({ outcome: 'BREAKEVEN', resultAmount: '' });
    }
  };

  const addTarget = () => {
    if (draft.takeProfits.length >= 10) return;
    set({ takeProfits: [...draft.takeProfits, ''] });
  };

  const removeTarget = (index: number) => {
    set({ takeProfits: draft.takeProfits.filter((_, targetIndex) => targetIndex !== index) });
  };

  const submit = async (
    event?: FormEvent,
  ): Promise<{ status: 'saved' | 'empty' | 'invalid'; message?: string }> => {
    event?.preventDefault();
    if (savedRef.current) return { status: 'saved' };
    if (saving) return { status: 'invalid', message: 'The trade is still saving.' };
    setError(null);

    const fail = (message: string) => {
      setError(message);
      return { status: 'invalid' as const, message };
    };

    const symbol = draft.symbol.trim().toUpperCase();
    if (!/^[A-Z]{1,6}$/.test(symbol)) return fail('Symbol must be 1–6 letters.');

    const entryPrice = Number(draft.entryPrice);
    if (!Number.isFinite(entryPrice) || entryPrice <= 0) {
      return fail('Entry price must be greater than zero.');
    }

    const stopLoss = Number(draft.stopLoss);
    if (!Number.isFinite(stopLoss) || stopLoss <= 0) return fail('Add the stop loss for this trade.');
    if (stopLoss >= entryPrice) {
      return fail('The stop loss must be below the entry price for a long trade.');
    }

    const takeProfits = draft.takeProfits
      .map((value) => value.trim())
      .filter(Boolean)
      .map(Number);
    if (!takeProfits.length) return fail('Add at least one take profit.');
    if (takeProfits.some((target) => !Number.isFinite(target) || target <= entryPrice)) {
      return fail('Every take profit must be above the entry price.');
    }
    // There is no separate exit input: the highest take profit is the exit.
    const exitPrice = Math.max(...takeProfits);

    const sharesText = draft.shares.trim();
    const shares = sharesText ? Number(sharesText) : undefined;
    if (shares !== undefined && (!Number.isInteger(shares) || shares <= 0)) {
      return fail('Shares must be a positive whole number, or left empty.');
    }

    const percentageText = draft.percentage.trim();
    const percentage = percentageText ? Number(percentageText) : undefined;
    if (
      percentage !== undefined &&
      (!Number.isFinite(percentage) || percentage < 0 || percentage > 100)
    ) {
      return fail('Percentage must be between 0 and 100.');
    }

    const rrRisk = draft.rrRisk.trim();
    const rrReward = draft.rrReward.trim();
    let rr: string | undefined;
    if (rrRisk || rrReward) {
      if (!rrRisk || !rrReward) {
        return fail('Add both sides of the risk / reward ratio, or leave both empty.');
      }
      const parsedRr = formatRr(Number(rrRisk), Number(rrReward));
      if (!parsedRr) return fail('Risk and reward must be numbers above zero.');
      rr = parsedRr;
    } else {
      // Leaving the ratio blank is the normal path: derive it from the take
      // profits instead of quietly storing the placeholder 1:1.
      rr =
        calculateRr({
          entry: entryPrice,
          stop: stopLoss,
          targets: takeProfits,
        }) ?? undefined;
    }

    const amount = Number(draft.resultAmount);
    if (draft.outcome !== 'BREAKEVEN' && (!Number.isFinite(amount) || amount <= 0)) {
      return fail('Enter the result amount, or choose Breakeven.');
    }
    const result =
      draft.outcome === 'BREAKEVEN'
        ? 0
        : draft.outcome === 'LOSS'
          ? -round2(amount)
          : round2(amount);

    let screenshots = draft.screenshots;
    if (newScreenshots.length) {
      setSaving(true);
      const saved = await actions.attachScreenshots(newScreenshots);
      if (!saved) {
        setSaving(false);
        return fail('Could not save the screenshots. Try again.');
      }
      screenshots = [...screenshots, ...saved];
    }

    savedRef.current = true;
    onSave({
      id: trade?.id ?? uid('trade'),
      date,
      symbol,
      entryPrice: round2(entryPrice),
      exitPrice: round2(exitPrice),
      stopLoss: round2(stopLoss),
      takeProfits: takeProfits.map(round2).sort((a, b) => a - b),
      shares,
      entryTime: draft.entryTime || undefined,
      exitTime: draft.exitTime || undefined,
      result,
      percentage: percentage === undefined ? undefined : round2(percentage),
      rr,
      notes: draft.notes.slice(0, 500),
      screenshots: screenshots.length ? screenshots : undefined,
    });
    return { status: 'saved' };
  };

  const initialDraft = useMemo(() => draftFrom(trade), [trade]);
  const dirty =
    draft.symbol !== initialDraft.symbol ||
    Boolean(        draft.entryPrice.trim() ||
        draft.stopLoss.trim() ||
        draft.shares.trim() ||
        draft.percentage.trim() ||
        draft.entryTime ||
        draft.exitTime ||
        draft.rrRisk.trim() ||
        draft.rrReward.trim() ||
        draft.notes.trim() ||
        draft.resultAmount.trim() ||
        newScreenshots.length > 0,
    ) ||
    draft.takeProfits.some((value) => value.trim()) ||
    draft.outcome !== initialDraft.outcome ||
    draft.screenshots.length !== initialDraft.screenshots.length ||
    draft.screenshots.some((url, index) => url !== initialDraft.screenshots[index]);

  useImperativeHandle(
    ref,
    () => ({
      autoSave: async () => {
        if (!dirty) return { status: 'empty' as const };
        return submit();
      },
    }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [dirty, draft, newScreenshots, saving],
  );

  return (
    <form
      className="trade-form"
      onSubmit={(event) => void submit(event)}
      onDragEnter={onDragEnter}
      onDragOver={onDragOver}
      onDragLeave={onDragLeave}
      onDrop={onDrop}
    >
      <div className="form-head">
        <div className="form-head-id">
          <strong className="form-head-symbol mono">{draft.symbol || 'NEW TRADE'}</strong>
          <span className="form-long-badge">Long only</span>
        </div>
      </div>

      <section className="trade-result-panel">
        <div className="trade-result-head">
          <span className="field-label">Result</span>
          <span className="muted-xs">Sets the signed amount used by your journal P&amp;L.</span>
        </div>
        <div className="outcome-toggle" role="group" aria-label="Trade outcome">
          {OUTCOMES.map((outcome) => (
            <button
              key={outcome}
              type="button"
              className={`${draft.outcome === outcome ? 'is-active ' : ''}${outcomeClass(outcome)}`}
              onClick={() => setOutcome(outcome)}
              aria-pressed={draft.outcome === outcome}
            >
              {outcomeLabel(outcome)}
            </button>
          ))}
        </div>
        <div className={`result-amount ${outcomeClass(draft.outcome)}`}>
          <span className="result-sign">
            {draft.outcome === 'WIN' ? '+' : draft.outcome === 'LOSS' ? '−' : ''}
          </span>
          <span className="result-currency">{currencySymbol()}</span>
          <input
            className="result-amount-input"
            inputMode="decimal"
            value={draft.resultAmount}
            onChange={(event) => onAmountChange(event.target.value)}
            onBlur={onAmountBlur}
            placeholder="0.00"
            disabled={draft.outcome === 'BREAKEVEN'}
            aria-label="Trade result amount"
          />
        </div>
        <span className="field-hint">
          {draft.outcome === 'BREAKEVEN'
            ? `Breakeven trades carry a ${currencySymbol()}0 result.`
            : 'Enter the amount only. A typed + or − is removed and selects the outcome for you.'}
        </span>
      </section>

      <section className="form-section">
        <div className="form-section-head">
          <span className="form-section-title">Trade details</span>
        </div>
        <div className="form-grid">
          <div className="field symbol-field">
            <span className="field-label">Symbol</span>
            <div className="symbol-row">
              <input
                className="text-input mono"
                value={draft.symbol}
                maxLength={6}
                placeholder="e.g. AAPL"
                onChange={(event) => set({ symbol: event.target.value.toUpperCase().replace(/[^A-Z]/g, '') })}
                aria-label="Trade symbol"
              />
              <Select<string>
                className="symbol-select"
                size="md"
                iconOnly
                value={draft.symbol}
                options={pickableSymbols.map((symbol) => ({ value: symbol, label: symbol }))}
                onChange={(symbol) => set({ symbol })}
                onRemove={(symbols) => removeSymbols(symbols)}
                removeHint="Click and hold a symbol to remove it."
                ariaLabel={
                  pickableSymbols.length
                    ? `Saved symbols, ${pickableSymbols.length} saved`
                    : 'Saved symbols, none saved yet'
                }
                title={
                  pickableSymbols.length
                    ? `Pick a saved symbol (${pickableSymbols.length} saved)`
                    : 'Save a symbol first, then pick it here'
                }
                disabled={!pickableSymbols.length}
              />
            </div>
            <div className="symbol-actions">
              <button
                type="button"
                className={`symbol-save${symbolIsSaved ? ' is-saved' : ''}`}
                onClick={() => void saveSymbol()}
                disabled={!canSaveSymbol || symbolIsSaved || symbolSaving}
                title={
                  !canSaveSymbol
                    ? 'Type a symbol (1–6 letters) to save it.'
                    : symbolIsSaved
                      ? `${cleanSymbol} is already in your list.`
                      : `Save ${cleanSymbol} for quick reuse.`
                }
              >
                {symbolIsSaved ? <Check size={11} /> : <Plus size={11} />}
                {symbolSaving ? 'Saving…' : symbolIsSaved ? 'Saved' : 'Save'}
              </button>
              <span className="symbol-save-hint">
                {pickableSymbols.length
                  ? `${pickableSymbols.length} saved`
                  : 'Save a symbol to pick it from the list next time.'}
              </span>
            </div>
          </div>
          <label className="field">
            <span className="field-label">
              Percentage <em className="field-optional">optional</em>
            </span>
            <div className="input-with-suffix">
              <input
                className="text-input mono"
                type="number"
                min={0}
                max={100}
                step={0.1}
                value={draft.percentage}
                onChange={(event) => set({ percentage: event.target.value })}
                placeholder="65"
                aria-label="Percentage of the move captured"
              />
              <span>%</span>
            </div>
          </label>
          <label className="field">
            <span className="field-label">Entry price</span>
            <input
              className="text-input mono"
              type="number"
              min={0}
              step={0.01}
              value={draft.entryPrice}
              onChange={(event) => set({ entryPrice: event.target.value })}
              aria-label="Entry price"
            />
          </label>
          <label className="field">
            <span className="field-label">Stop loss</span>
            <input
              className="text-input mono"
              type="number"
              min={0}
              step={0.01}
              value={draft.stopLoss}
              onChange={(event) => set({ stopLoss: event.target.value })}
              aria-label="Stop loss"
            />
          </label>
          <label className="field">
            <span className="field-label">
              Shares <em className="field-optional">optional</em>
            </span>
            <input
              className="text-input mono"
              type="number"
              min={1}
              step={1}
              value={draft.shares}
              onChange={(event) => set({ shares: event.target.value })}
              aria-label="Shares"
            />
          </label>
        </div>
      </section>

      <section className="rr-strip">
        <div className="rr-strip-copy">
          <span className="eyebrow">{usingAutoRr && autoRr ? 'Auto' : 'Plan'}</span>
          <strong>Risk / reward</strong>
          <span className="fineprint">
            {usingAutoRr && autoRr ? `Calculated ${autoRr}` : 'The plan behind this trade.'}
          </span>
        </div>
        <div className="rr-fields">
          <label className="rr-side">
            <span>Risk</span>
            <input
              className="rr-input mono"
              inputMode="decimal"
              value={draft.rrRisk}
              onChange={(event) => set({ rrRisk: event.target.value.replace(/[^0-9.]/g, '') })}
              placeholder={autoRisk}
              aria-label="Risk side of the risk reward ratio"
            />
          </label>
          <span className="rr-separator" aria-hidden="true">:</span>
          <label className="rr-side">
            <span>Reward</span>
            <input
              className="rr-input mono"
              inputMode="decimal"
              value={draft.rrReward}
              onChange={(event) => set({ rrReward: event.target.value.replace(/[^0-9.]/g, '') })}
              placeholder={autoReward}
              aria-label="Reward side of the risk reward ratio"
            />
          </label>
          {draft.rrRisk || draft.rrReward ? (
            <button
              type="button"
              className="rr-clear"
              onClick={() => set({ rrRisk: '', rrReward: '' })}
              title={
                autoRr
                  ? `Use the calculated ${autoRr}`
                  : 'Clear the manual risk / reward'
              }
            >
              {autoRr ? 'Auto' : 'Clear'}
            </button>
          ) : null}
        </div>
        <span className="field-hint">
          {usingAutoRr && autoRr
            ? `Calculated automatically as ${autoRr} from entry, stop loss and the highest take profit. Type both sides to override.`
            : draft.rrRisk || draft.rrReward
              ? `Manual RR${autoRr ? ` overrides the calculated ${autoRr}` : ''}. Either side can be the larger number.`
              : 'Enter both sides, or fill the entry, stop loss and a target and the journal calculates the RR.'}
        </span>
      </section>

      <section className="form-section">
        <div className="form-section-head">
          <span className="form-section-title">Take profits</span>
          <button
            type="button"
            className="btn btn-ghost btn-xs"
            onClick={addTarget}
            disabled={draft.takeProfits.length >= 10}
          >
            <Plus size={12} />
            Add target
          </button>
        </div>
        <div className="take-profit-list">
          {draft.takeProfits.map((value, index) => (
            <div className="take-profit-row" key={index}>
              <span className="take-profit-index">TP{index + 1}</span>
              <input
                className="text-input mono"
                type="number"
                min={0}
                step={0.01}
                value={value}
                onChange={(event) =>
                  set({
                    takeProfits: draft.takeProfits.map((target, targetIndex) =>
                      targetIndex === index ? event.target.value : target,
                    ),
                  })
                }
                aria-label={`Take profit ${index + 1}`}
              />
              {draft.takeProfits.length > 1 ? (
                <button
                  type="button"
                  className="icon-btn icon-btn-sm"
                  onClick={() => removeTarget(index)}
                  aria-label={`Remove take profit ${index + 1}`}
                >
                  <X size={13} />
                </button>
              ) : null}
            </div>
          ))}
        </div>
        <span className="field-hint">Add every scale-out target. The highest take profit drives planned R.</span>
      </section>

      <section className="form-section">
        <div className="form-section-head">
          <span className="form-section-title">Timing</span>
          <span className="muted-xs">Optional</span>
        </div>
        <div className="form-grid">
          <TimeField
            label="Entry time"
            value={draft.entryTime}
            onChange={(value) => set({ entryTime: value })}
          />
          <TimeField
            label="Exit time"
            value={draft.exitTime}
            onChange={(value) => set({ exitTime: value })}
          />
        </div>
      </section>

      <label className="field">
        <span className="field-label">
          Notes <em className="field-optional">optional</em>
        </span>
        <textarea
          className="text-input textarea"
          rows={2}
          maxLength={500}
          value={draft.notes}
          placeholder="Setup, execution quality, mistakes…"
          onChange={(event) => set({ notes: event.target.value })}
          aria-label="Trade notes"
        />
      </label>

      <section className={`screenshot-field${formDrag ? ' is-dragging' : ''}`}>
        <div className="form-section-head">
          <span className="form-section-title">
            Screenshot{formShots.length === 1 ? '' : 's'}
          </span>
          <span className="muted-xs">
            {formShots.length
              ? `${formShots.length} attached · saved locally`
              : 'Optional · saved locally'}
          </span>
        </div>

        {formShots.length ? (
          <>
            <div className="screenshot-grid">
              {formShots.map((shot, index) => (
                <div className="screenshot-tile" key={`${shot.url.slice(-24)}-${index}`}>
                  <button
                    type="button"
                    className="screenshot-tile-open"
                    onClick={() => setViewShot(index)}
                    aria-label={`View screenshot ${index + 1} of ${formShots.length}`}
                  >
                    <img src={shot.url} alt={`Trade screenshot ${index + 1}`} />
                  </button>
                  <span className="screenshot-tile-index">{index + 1}</span>
                  {shot.isNew ? <span className="screenshot-tile-new">New</span> : null}
                  <button
                    type="button"
                    className="screenshot-tile-remove"
                    onClick={() => removeScreenshot(index)}
                    aria-label={`Remove screenshot ${index + 1}`}
                  >
                    <X size={12} />
                  </button>
                </div>
              ))}
            </div>
            <button
              key={`shot-drop-${shotPulse}`}
              type="button"
              className={`screenshot-drop is-compact${formDrag ? ' is-dragging' : ''}${shotPulse ? ' is-flashing' : ''}`}
              onClick={chooseFile}
              disabled={imageBusy}
            >
              <ImagePlus size={16} />
              <span>
                <strong>{imageBusy ? 'Processing images…' : 'Drop more screenshots here'}</strong>
                <small>PNG, JPEG or WebP · click to choose · Ctrl+V pastes</small>
              </span>
            </button>
            <div className="screenshot-note">
              <span>Every new image lands in the gallery above.</span>
              {imageBusy ? <span>Processing images…</span> : null}
            </div>
          </>
        ) : (
          <button
            key={`shot-drop-${shotPulse}`}
            type="button"
            className={`screenshot-drop${formDrag ? ' is-dragging' : ''}${shotPulse ? ' is-flashing' : ''}`}
            onClick={chooseFile}
            disabled={imageBusy}
          >
            <ImagePlus size={20} />
            <span>
              <strong>{imageBusy ? 'Processing images…' : 'Drop screenshots here'}</strong>
              <small>PNG, JPEG or WebP · add as many as you need · click or Ctrl+V</small>
            </span>
          </button>
        )}

        <input
          ref={fileRef}
          type="file"
          accept="image/png,image/jpeg,image/webp"
          multiple
          hidden
          onChange={(event) => {
            const files = Array.from(event.target.files ?? []);
            event.currentTarget.value = '';
            if (files.length) void handleFiles(files);
          }}
        />
      </section>

      {viewShot !== null && formShots[viewShot] ? (
        <ScreenshotViewer
          urls={formShots.map((shot) => shot.url)}
          startIndex={viewShot}
          title={`${draft.symbol || 'Trade'} screenshot${formShots.length === 1 ? '' : 's'}`}
          subtitle={dayTitle(date)}
          onClose={() => setViewShot(null)}
        />
      ) : null}

      {error ? <span className="form-error">{error}</span> : null}
      <div className="form-actions">
        <button type="button" className="btn btn-ghost" onClick={onCancel} disabled={saving}>
          Cancel
        </button>
        <button type="submit" className="btn btn-primary" disabled={saving || imageBusy}>
          {saving ? 'Saving…' : trade ? 'Save changes' : 'Record trade'}
        </button>
      </div>
    </form>
  );
});

export function ScreenshotViewer({
  urls,
  startIndex,
  title,
  subtitle,
  onClose,
}: {
  urls: string[];
  startIndex: number;
  title: string;
  subtitle: string;
  onClose: () => void;
}) {
  const [index, setIndex] = useState(() =>
    Math.min(Math.max(0, startIndex), Math.max(0, urls.length - 1)),
  );
  const count = urls.length;

  const go = useCallback(
    (delta: number) => setIndex((current) => (current + delta + count) % count),
    [count],
  );

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'ArrowLeft') {
        event.preventDefault();
        go(-1);
      } else if (event.key === 'ArrowRight') {
        event.preventDefault();
        go(1);
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [go]);

  if (!count) return null;
  const active = Math.min(index, count - 1);

  return (
    <Modal
      title={title}
      subtitle={`${subtitle} · ${active + 1} of ${count}`}
      onClose={onClose}
      size="xl"
      className="shot-viewer-modal"
    >
      <div className="shot-viewer">
        <div className="shot-viewer-stage">
          <img
            className="trade-shot-full"
            src={urls[active]}
            alt={`Screenshot ${active + 1} of ${count}`}
          />
          {count > 1 ? (
            <>
              <button
                type="button"
                className="shot-viewer-arrow is-prev"
                onClick={() => go(-1)}
                aria-label="Previous screenshot"
              >
                <ChevronLeft size={22} />
              </button>
              <button
                type="button"
                className="shot-viewer-arrow is-next"
                onClick={() => go(1)}
                aria-label="Next screenshot"
              >
                <ChevronRight size={22} />
              </button>
              <span className="shot-viewer-count">
                {active + 1} / {count}
              </span>
            </>
          ) : null}
        </div>

        {count > 1 ? (
          <>
            <div className="shot-viewer-thumbs" role="tablist" aria-label="Trade screenshots">
              {urls.map((url, thumbIndex) => (
                <button
                  key={`${url.slice(-24)}-${thumbIndex}`}
                  type="button"
                  role="tab"
                  aria-selected={thumbIndex === active}
                  className={`shot-viewer-thumb${thumbIndex === active ? ' is-active' : ''}`}
                  onClick={() => setIndex(thumbIndex)}
                  aria-label={`Show screenshot ${thumbIndex + 1}`}
                >
                  <img src={url} alt="" />
                  <span>{thumbIndex + 1}</span>
                </button>
              ))}
            </div>
            <span className="shot-viewer-hint">
              Use ← → to move between screenshots · Esc to close
            </span>
          </>
        ) : null}
      </div>
    </Modal>
  );
}

function TradeDetail({
  trade,
  onClose,
  onEdit,
  onScreenshot,
  onExportPdf,
  pdfBusy,
}: {
  trade: Trade;
  onClose: () => void;
  onEdit: () => void;
  onScreenshot: (index: number) => void;
  onExportPdf: () => void;
  pdfBusy: boolean;
}) {
  const outcome = tradeOutcome(trade);
  const movePct = tradeMovePct(trade);
  const risk =
    trade.stopLoss != null && trade.stopLoss > 0 && trade.stopLoss < trade.entryPrice
      ? trade.entryPrice - trade.stopLoss
      : null;
  const targets = trade.takeProfits ?? [];
  const highestTarget = targets.length ? Math.max(...targets) : null;
  const targetR =
    risk && highestTarget !== null ? (highestTarget - trade.entryPrice) / risk : null;
  const screenshots = trade.screenshots ?? [];
  const timeRange = trade.entryTime || trade.exitTime
    ? `${trade.entryTime ?? '—'} → ${trade.exitTime ?? '—'}`
    : 'Times not recorded';

  return (
    <Modal
      title={`${trade.symbol} trade`}
      subtitle={dayTitle(trade.date)}
      onClose={onClose}
      size="lg"
      className="trade-detail-modal"
    >
      <div className={`trade-detail-hero ${outcomeClass(outcome)}`}>
        <div className="trade-detail-id">
          <strong className="trade-detail-symbol mono">{trade.symbol}</strong>
          <span className={`outcome-tag ${outcomeClass(outcome)}`}>{outcomeLabel(outcome)}</span>
          {trade.id.startsWith('sample_') ? <span className="sample-tag">Sample</span> : null}
          {trade.rr ? <span className="rr-tag">RR {trade.rr}</span> : null}
          <button type="button" className="trade-detail-edit" onClick={onEdit}>
            <Pencil size={12} /> Edit
          </button>
          <span className="trade-detail-time">{timeRange}</span>
        </div>
        <strong className={`trade-detail-result ${outcomeClass(outcome)}`}>{money(trade.result)}</strong>
      </div>

      <div className="trade-detail-prices">
        <div>
          <span>Entry</span>
          <strong className="mono">{money(trade.entryPrice, false)}</strong>
          {trade.entryTime ? <small>{trade.entryTime}</small> : null}
        </div>
        <div>
          <span>Stop loss</span>
          <strong className="mono">
            {trade.stopLoss != null ? money(trade.stopLoss, false) : '—'}
          </strong>
          <small>{risk != null ? `${money(risk, false)} risk` : 'No stop'}</small>
        </div>
        <div>
          <span>Take profit{targets.length > 1 ? 's' : ''}</span>
          <div className="trade-detail-targets">
            {targets.length
              ? targets.map((target, index) => (
                  <strong key={`${target}-${index}`} className="mono">
                    {money(target, false)}
                    {trade.filledTargets?.[index]
                      ? ` · ${trade.filledTargets[index]} sh`
                      : ''}
                  </strong>
                ))
              : <strong className="mono">—</strong>}
          </div>
        </div>
      </div>

      <div className="trade-detail-stats">
        <div>
          <span>Move</span>
          <strong className={movePct >= 0 ? 'is-positive' : 'is-negative'}>{percent(movePct, 2)}</strong>
        </div>
        <div>
          <span>Captured</span>
          <strong>{trade.percentage != null ? percent(trade.percentage, 0) : '—'}</strong>
        </div>
        <div>
          <span>Planned RR</span>
          <strong>{trade.rr ?? '—'}</strong>
        </div>
        <div>
          <span>Target R</span>
          <strong className={targetR != null && targetR >= 1 ? 'is-positive' : ''}>
            {targetR != null ? `${targetR.toFixed(2)}R` : '—'}
          </strong>
        </div>
        <div>
          <span>Shares</span>
          <strong>{trade.shares ?? '—'}</strong>
        </div>
      </div>

      <div className="trade-detail-section">
        <span className="trade-price-label">Notes</span>
        <p className={trade.notes ? 'trade-detail-notes' : 'trade-detail-notes is-empty'}>
          {trade.notes || 'No notes recorded for this trade.'}
        </p>
      </div>

      {screenshots.length ? (
        <div className="trade-detail-section">
          <div className="trade-detail-shots-head">
            <span className="trade-price-label">
              Screenshot{screenshots.length === 1 ? '' : 's'}
            </span>
            <span className="muted-xs">
              {screenshots.length} image{screenshots.length === 1 ? '' : 's'} · click to enlarge
            </span>
          </div>
          <div className={`trade-detail-shots${screenshots.length === 1 ? ' is-single' : ''}`}>
            {screenshots.map((url, index) => (
              <button
                type="button"
                className="trade-detail-shot"
                key={`${url.slice(-24)}-${index}`}
                onClick={() => onScreenshot(index)}
                aria-label={`View screenshot ${index + 1} of ${screenshots.length}`}
              >
                <img src={url} alt={`${trade.symbol} trade screenshot ${index + 1}`} />
                <span className="trade-detail-shot-index">{index + 1}</span>
              </button>
            ))}
          </div>
        </div>
      ) : (
        <div className="trade-detail-section">
          <span className="trade-price-label">Screenshots</span>
          <span className="muted-xs">No screenshots attached to this trade.</span>
        </div>
      )}

      <div className="form-actions">
        <button type="button" className="btn btn-ghost" onClick={onClose}>
          Close
        </button>
        <button type="button" className="btn btn-secondary" onClick={onExportPdf} disabled={pdfBusy}>
          <Download size={13} />
          {pdfBusy ? 'Building PDF…' : 'Export PDF'}
        </button>
        <button type="button" className="btn btn-primary" onClick={onEdit}>
          <Pencil size={13} /> Edit trade
        </button>
      </div>
    </Modal>
  );
}

export function TradeDrawer({ date, startCreating = false, onClose }: TradeDrawerProps) {
  const { journal, actions, mode } = useVault();
  const [editingId, setEditingId] = useState<string | null>(null);
  const [exportOpen, setExportOpen] = useState(false);
  const [exportPick, setExportPick] = useState(false);
  const [pdfBusy, setPdfBusy] = useState<string | null>(null);
  const [creating, setCreating] = useState(startCreating);
  const [confirmId, setConfirmId] = useState<string | null>(null);
  const [viewId, setViewId] = useState<string | null>(null);
  const [expandedId, setExpandedId] = useState<string | null>(null);
  const [shot, setShot] = useState<{
    urls: string[];
    index: number;
    symbol: string;
    date: string;
  } | null>(null);
  const [dateWarning, setDateWarning] = useState<'past' | 'future' | null>(null);
  const formRef = useRef<TradeFormHandle | null>(null);
  const exportRef = useRef<HTMLDivElement | null>(null);

  const trades = useMemo(
    () =>
      journal.trades
        .filter((trade) => trade.date === date)
        .slice()
        .sort((a, b) => (a.entryTime ?? '99:99').localeCompare(b.entryTime ?? '99:99')),
    [journal.trades, date],
  );
  const stats = aggregate(trades);
  const editingTrade = editingId ? trades.find((trade) => trade.id === editingId) ?? null : null;
  const viewingTrade = viewId ? trades.find((trade) => trade.id === viewId) ?? null : null;

  const save = (trade: Trade) => {
    const exists = journal.trades.some((item) => item.id === trade.id);
    const next = exists
      ? journal.trades.map((item) => (item.id === trade.id ? trade : item))
      : [...journal.trades, trade];
    void actions.saveTrades(next);
    setCreating(false);
    setEditingId(null);
  };

  const remove = (tradeId: string) => {
    void actions.saveTrades(journal.trades.filter((trade) => trade.id !== tradeId));
    setConfirmId(null);
    if (editingId === tradeId) setEditingId(null);
    if (viewId === tradeId) setViewId(null);
    if (expandedId === tradeId) setExpandedId(null);
  };

  // Close the export menu on an outside click or Escape (the drawer stays open).
  useEffect(() => {
    if (!exportOpen) return;
    const onDown = (event: MouseEvent) => {
      if (exportRef.current?.contains(event.target as Node)) return;
      setExportOpen(false);
      setExportPick(false);
    };
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== 'Escape') return;
      event.stopPropagation();
      setExportOpen(false);
      setExportPick(false);
    };
    document.addEventListener('mousedown', onDown);
    document.addEventListener('keydown', onKey, true);
    return () => {
      document.removeEventListener('mousedown', onDown);
      document.removeEventListener('keydown', onKey, true);
    };
  }, [exportOpen]);

  const closeExportMenu = () => {
    setExportOpen(false);
    setExportPick(false);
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

  /** One PDF with the session summary and every trade of this day. */
  const exportDayPdf = async () => {
    if (pdfBusy || !trades.length) return;
    closeExportMenu();
    setPdfBusy('day');
    try {
      const [images, logo] = await Promise.all([
        loadPdfImages(trades.flatMap((trade) => trade.screenshots ?? []), actions.readImage),
        loadPdfLogo(),
      ]);
      const bytes = buildDayPdf(trades, date, images, logo);
      const result = await actions.savePdf(dayPdfFileName(date), bytes);
      reportPdf(result, 'Trading day PDF');
    } finally {
      setPdfBusy(null);
    }
  };

  /** One PDF for a single trade. */
  const exportTradePdf = async (trade: Trade) => {
    if (pdfBusy) return;
    closeExportMenu();
    setPdfBusy(trade.id);
    try {
      const [images, logo] = await Promise.all([
        loadPdfImages(trade.screenshots ?? [], actions.readImage),
        loadPdfLogo(),
      ]);
      const bytes = buildTradePdf(trade, images, logo);
      const result = await actions.savePdf(tradePdfFileName(trade), bytes);
      reportPdf(result, `${trade.symbol} trade PDF`);
    } finally {
      setPdfBusy(null);
    }
  };

  const pnlClass = stats.net > 0.004 ? 'is-positive' : stats.net < -0.004 ? 'is-negative' : 'is-neutral';
  const entryMode = creating || editingTrade !== null;

  /** X, Escape and the backdrop keep the draft; only Cancel throws it away. */
  const handleClose = () => {
    if (entryMode && formRef.current) {
      void formRef.current.autoSave().then((result) => {
        if (result.status === 'saved') {
          actions.notify('Trade saved automatically — no need to press Record.', 'success');
        } else if (result.status === 'invalid') {
          actions.notify(
            `Draft not saved: ${result.message ?? 'the entry is incomplete.'}`,
            'info',
          );
        }
      });
    }
    onClose();
  };

  const startCreate = () => {
    setCreating(true);
    setEditingId(null);
  };

  /** Today and yesterday are normal. Anything else needs a confirmation. */
  const requestCreate = () => {
    const offset = dayOffsetFromToday(date);
    if (offset > 0) {
      setDateWarning('future');
      return;
    }
    if (offset < -1) {
      setDateWarning('past');
      return;
    }
    startCreate();
  };

  return (
    <Drawer
      title={entryMode ? (editingTrade ? 'Edit trade' : 'New trade') : 'Trading day'}
      subtitle={dayTitle(date)}
      onClose={handleClose}
      className={entryMode ? 'drawer-form' : undefined}
    >
      <div className="day-summary">
        <div>
          <span className="eyebrow">Session result</span>
          <div className="day-tally">
            <strong className={pnlClass}>{money(stats.net)}</strong>
            <span>
              {stats.count} trade{stats.count === 1 ? '' : 's'} · {stats.wins}W / {stats.losses}L
              {stats.breakeven ? ` / ${stats.breakeven}BE` : ''}
            </span>
          </div>
        </div>
        <div className="day-actions">
          <div className="day-export" ref={exportRef}>
            <button
              type="button"
              className="btn btn-secondary btn-sm"
              onClick={() => {
                setExportOpen((open) => !open);
                setExportPick(false);
              }}
              disabled={trades.length === 0 || pdfBusy !== null}
              aria-haspopup="menu"
              aria-expanded={exportOpen}
              title={
                trades.length === 0
                  ? 'No trades to export on this day'
                  : 'Export this day or one trade as a PDF'
              }
            >
              <Download size={13} />
              {pdfBusy === 'day' ? 'Building PDF…' : 'Export'}
            </button>
            {exportOpen ? (
              <div className="day-export-menu" role="menu" aria-label="Export PDF">
                {!exportPick ? (
                  <>
                    <button
                      type="button"
                      role="menuitem"
                      className="day-export-option"
                      onClick={() => void exportDayPdf()}
                    >
                      <span className="day-export-icon" aria-hidden="true">
                        <FileText size={15} />
                      </span>
                      <span className="day-export-copy">
                        <strong>Export full day of trades</strong>
                        <small>
                          {trades.length} trade{trades.length === 1 ? '' : 's'} · {money(stats.net)}
                        </small>
                      </span>
                    </button>
                    <button
                      type="button"
                      role="menuitem"
                      className="day-export-option"
                      onClick={() => setExportPick(true)}
                    >
                      <span className="day-export-icon" aria-hidden="true">
                        <Download size={15} />
                      </span>
                      <span className="day-export-copy">
                        <strong>Export specific trade</strong>
                        <small>Choose one trade from this day</small>
                      </span>
                      <ChevronRight size={14} className="day-export-arrow" aria-hidden="true" />
                    </button>
                  </>
                ) : (
                  <>
                    <div className="day-export-top">
                      <button
                        type="button"
                        className="day-export-back"
                        onClick={() => setExportPick(false)}
                        aria-label="Back to export options"
                        title="Back"
                      >
                        <ChevronLeft size={14} />
                      </button>
                      <span>Choose a trade</span>
                    </div>
                    <div className="day-export-list">
                      {trades.map((trade) => {
                        const outcome = tradeOutcome(trade);
                        const shotCount = trade.screenshots?.length ?? 0;
                        return (
                          <button
                            key={trade.id}
                            type="button"
                            role="menuitem"
                            className="day-export-option"
                            onClick={() => void exportTradePdf(trade)}
                            disabled={pdfBusy !== null}
                          >
                            <span className="day-export-copy">
                              <strong>
                                {trade.symbol}
                                {trade.entryTime ? <em>{trade.entryTime}</em> : null}
                                <span className={`outcome-tag ${outcomeClass(outcome)}`}>
                                  {outcomeLabel(outcome)}
                                </span>
                              </strong>
                              <small>
                                {trade.rr ? `RR ${trade.rr} · ` : ''}
                                {shotCount ? `${shotCount} screenshot${shotCount === 1 ? '' : 's'}` : 'No screenshots'}
                              </small>
                            </span>
                            <strong className={`day-export-pnl ${outcomeClass(outcome)}`}>
                              {money(trade.result)}
                            </strong>
                          </button>
                        );
                      })}
                    </div>
                  </>
                )}
              </div>
            ) : null}
          </div>
          <button
            type="button"
            className="btn btn-primary btn-sm"
            onClick={requestCreate}
            disabled={creating}
          >
            <Plus size={14} />
            Add trade
          </button>
        </div>
      </div>

      {creating || editingTrade ? (
        <TradeForm
          key={editingTrade?.id ?? 'new'}
          ref={formRef}
          trade={editingTrade}
          date={date}
          onCancel={() => {
            setCreating(false);
            setEditingId(null);
          }}
          onSave={save}
        />
      ) : null}

      {trades.length === 0 ? (
        <div className="empty-block">
          <Plus size={20} />
          <strong>No trades on this date</strong>
          <span>Record a manual fill here, or restore a whole journal folder in Settings.</span>
        </div>
      ) : (
        <div className="trade-list">
          {trades.map((trade) => {
            const outcome = tradeOutcome(trade);
            const pnl = trade.result;
            const movePct = tradeMovePct(trade);
            const targets = trade.takeProfits ?? [];
            const screenshots = trade.screenshots ?? [];
            return (
              <article
                key={trade.id}
                className={`trade-card is-clickable${editingId === trade.id ? ' is-editing' : ''}`}
                role="button"
                tabIndex={0}
                aria-label={`View ${trade.symbol} trade details`}
                onClick={() => {
                  if (editingId !== trade.id) setViewId(trade.id);
                }}
                onKeyDown={(event) => {
                  if ((event.key === 'Enter' || event.key === ' ') && editingId !== trade.id) {
                    event.preventDefault();
                    setViewId(trade.id);
                  }
                }}
              >
                <header className="trade-card-head">
                  <div className="trade-id">
                    <span className="trade-symbol mono">{trade.symbol}</span>
                    <span className={`outcome-tag ${outcomeClass(outcome)}`}>{outcomeLabel(outcome)}</span>
                    {trade.id.startsWith('sample_') ? <span className="sample-tag">Sample</span> : null}
                    {trade.rr ? <span className="rr-tag">RR {trade.rr}</span> : null}
                  </div>
                  <strong className={`trade-pnl ${outcomeClass(outcome)}`}>{money(pnl)}</strong>
                </header>

                <div className="trade-price-grid">
                  <div>
                    <span className="trade-price-label">Entry</span>
                    <span className="mono">{money(trade.entryPrice, false)}</span>
                    {trade.entryTime ? <small>{trade.entryTime}</small> : null}
                  </div>
                  <div>
                    <span className="trade-price-label">Stop</span>
                    <span className="mono">
                      {trade.stopLoss != null ? money(trade.stopLoss, false) : '—'}
                    </span>
                  </div>
                  <div className="trade-targets-cell">
                    <span className="trade-price-label">Targets</span>
                    <span className="trade-targets">
                      {targets.length
                        ? targets.map((target, targetIndex) => (
                            <span key={`${target}-${targetIndex}`} className="trade-target mono">
                              {money(target, false)}
                              {trade.filledTargets?.[targetIndex]
                                ? ` · ${trade.filledTargets[targetIndex]}`
                                : ''}
                            </span>
                          ))
                        : '—'}
                    </span>
                  </div>
                </div>

                {expandedId === trade.id ? (
                  <>
                    <div className="trade-meta-row">
                      <span>
                        Move <strong className={movePct >= 0 ? 'is-positive' : 'is-negative'}>{percent(movePct, 2)}</strong>
                      </span>
                      {trade.percentage != null ? (
                        <span>
                          Captured <strong>{percent(trade.percentage, 0)}</strong>
                        </span>
                      ) : null}
                      {trade.rr ? (
                        <span>
                          RR <strong>{trade.rr}</strong>
                        </span>
                      ) : null}
                      {trade.shares != null ? (
                        <span>
                          Shares <strong>{trade.shares}</strong>
                        </span>
                      ) : null}
                    </div>

                    {trade.notes ? <p className="trade-notes">{trade.notes}</p> : null}

                    {screenshots.length ? (
                      <div className="trade-shot-block">
                        <div className="trade-shot-head">
                          <span>
                            {screenshots.length} screenshot{screenshots.length === 1 ? '' : 's'}
                          </span>
                          <span>Click to view</span>
                        </div>
                        <div className="trade-shot-strip">
                          {screenshots.map((url, index) => (
                            <button
                              type="button"
                              className="trade-shot"
                              key={`${url.slice(-24)}-${index}`}
                              onClick={(event) => {
                                event.stopPropagation();
                                setShot({
                                  urls: screenshots,
                                  index,
                                  symbol: trade.symbol,
                                  date: trade.date,
                                });
                              }}
                              aria-label={`View ${trade.symbol} screenshot ${index + 1} of ${screenshots.length}`}
                            >
                              <img
                                src={url}
                                alt={`${trade.symbol} trade screenshot ${index + 1}`}
                                loading="lazy"
                              />
                              <span>
                                {screenshots.length > 1
                                  ? `${index + 1} / ${screenshots.length}`
                                  : 'View screenshot'}
                              </span>
                            </button>
                          ))}
                        </div>
                      </div>
                    ) : null}
                  </>
                ) : null}

                <footer className="trade-card-foot">
                  <button
                    type="button"
                    className="trade-expand"
                    aria-expanded={expandedId === trade.id}
                    onClick={(event) => {
                      event.stopPropagation();
                      setExpandedId(expandedId === trade.id ? null : trade.id);
                    }}
                  >
                    {expandedId === trade.id ? <ChevronUp size={12} /> : <ChevronDown size={12} />}
                    {expandedId === trade.id ? 'Hide details' : 'Details'}
                  </button>
                  <div className="trade-actions" onClick={(event) => event.stopPropagation()}>
                    {confirmId === trade.id ? (
                      <>
                        <button type="button" className="btn btn-danger btn-xs" onClick={() => remove(trade.id)}>
                          Confirm delete
                        </button>
                        <button type="button" className="btn btn-ghost btn-xs" onClick={() => setConfirmId(null)}>
                          Cancel
                        </button>
                      </>
                    ) : (
                      <>
                        <button
                          type="button"
                          className="icon-btn icon-btn-sm"
                          title="Export trade as PDF"
                          aria-label={`Export ${trade.symbol} trade as PDF`}
                          disabled={pdfBusy !== null}
                          onClick={() => void exportTradePdf(trade)}
                        >
                          <Download size={13} />
                        </button>
                        <button
                          type="button"
                          className="icon-btn icon-btn-sm"
                          title="Edit trade"
                          aria-label={`Edit ${trade.symbol} trade`}
                          onClick={() => {
                            setEditingId(trade.id);
                            setCreating(false);
                          }}
                        >
                          <Pencil size={13} />
                        </button>
                        <button
                          type="button"
                          className="icon-btn icon-btn-sm icon-btn-danger"
                          title="Delete trade"
                          aria-label={`Delete ${trade.symbol} trade`}
                          onClick={() => setConfirmId(trade.id)}
                        >
                          <Trash2 size={13} />
                        </button>
                      </>
                    )}
                  </div>
                </footer>
              </article>
            );
          })}
        </div>
      )}

      <p className="fineprint drawer-footnote">journal.json + local screenshots · no cloud sync</p>

      {viewingTrade ? (
        <TradeDetail
          trade={viewingTrade}
          onClose={() => setViewId(null)}
          onEdit={() => {
            setViewId(null);
            setEditingId(viewingTrade.id);
            setCreating(false);
          }}
          onScreenshot={(index) => {
            const urls = viewingTrade.screenshots ?? [];
            if (urls.length) {
              setShot({
                urls,
                index,
                symbol: viewingTrade.symbol,
                date: viewingTrade.date,
              });
            }
          }}
          onExportPdf={() => void exportTradePdf(viewingTrade)}
          pdfBusy={pdfBusy === viewingTrade.id}
        />
      ) : null}

      {shot ? (
        <ScreenshotViewer
          urls={shot.urls}
          startIndex={shot.index}
          title={`${shot.symbol} screenshot${shot.urls.length === 1 ? '' : 's'}`}
          subtitle={dayTitle(shot.date)}
          onClose={() => setShot(null)}
        />
      ) : null}

      {dateWarning ? (
        <Modal
          title={
            dateWarning === 'future'
              ? 'Add a trade for a future day?'
              : 'Add a trade for a past day?'
          }
          subtitle={dayTitle(date)}
          onClose={() => setDateWarning(null)}
          className="date-warning-modal"
        >
          <div className="date-warning-body">
            <span className="date-warning-icon">
              <AlertTriangle size={18} />
            </span>
            <div>
              <p>
                {dateWarning === 'future'
                  ? "This day hasn't happened yet. Add this trade anyway?"
                  : 'This day has already passed. Add this trade for the record anyway?'}
              </p>
              <span className="muted-xs">
                {dateWarning === 'future'
                  ? 'It will be filed on this future date.'
                  : 'It will be filed on this past date.'}
              </span>
            </div>
          </div>
          <div className="form-actions">
            <button type="button" className="btn btn-ghost" onClick={() => setDateWarning(null)}>
              Cancel
            </button>
            <button
              type="button"
              className="btn btn-primary"
              onClick={() => {
                setDateWarning(null);
                startCreate();
              }}
            >
              <Plus size={13} />
              Add trade
            </button>
          </div>
        </Modal>
      ) : null}
    </Drawer>
  );
}
