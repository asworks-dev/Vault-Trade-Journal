/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useEffect, useState } from 'react';
import {
  CalendarPlus,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Plus,
} from 'lucide-react';
import { dateKey } from '../../shared/defaults';
import { useVault } from '../store';
import {
  adaptiveMoney,
  compactMoney,
  dateFromKey,
  fitClass,
  money,
  monthTitle,
  percent,
  shortDate,
  todayKey,
} from '../services/format';
import { aggregate, byDay, tradesForMonth, type AggregateStats } from '../services/metrics';
import { TradeDrawer } from './TradeDrawer';
import { PeriodAnalysisModal, type AnalysisTarget } from './PeriodAnalysisModal';

const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

type Scope = 'all' | 'month' | 'week' | 'day';

interface CalendarCell {
  key: string;
  day: number;
  inMonth: boolean;
}

interface WeekSummary {
  index: number;
  label: string;
  range: string;
  startKey: string;
  endKey: string;
  cells: CalendarCell[];
  trades: ReturnType<typeof tradesForMonth>;
  stats: AggregateStats;
}

function toneClass(value: number): string {
  return value > 0.004 ? 'is-positive' : value < -0.004 ? 'is-negative' : 'is-neutral';
}

function Metric({
  label,
  value,
  tone,
  exact,
}: {
  label: string;
  value: string;
  tone?: string;
  exact?: string;
}) {
  return (
    <div className="metric" title={`${label}: ${exact ?? value}`}>
      <span className="metric-label">{label}</span>
      <strong className={`metric-value${tone ? ` ${tone}` : ''}`}>{value}</strong>
    </div>
  );
}

function factorLabel(stats: AggregateStats): string {
  return stats.profitFactor === null ? (stats.grossWin > 0 ? '∞' : '—') : stats.profitFactor.toFixed(2);
}

export function JournalView({
  jump,
  onJumpConsumed,
}: {
  jump?: { date: string; nonce: number } | null;
  onJumpConsumed?: () => void;
}) {
  const { journal } = useVault();
  const now = new Date();
  const [cursor, setCursor] = useState(() => new Date(now.getFullYear(), now.getMonth(), 1));
  const [selected, setSelected] = useState<string | null>(null);
  const [quickCreate, setQuickCreate] = useState(false);
  const [scope, setScope] = useState<Scope>('all');
  const [focusKey, setFocusKey] = useState<string>(() => {
    const current = tradesForMonth(journal.trades, now.getFullYear(), now.getMonth());
    const latest = current.reduce((max, trade) => (trade.date > max ? trade.date : max), '');
    return latest || todayKey();
  });
  const [analysis, setAnalysis] = useState<AnalysisTarget | null>(null);
  const today = todayKey();

  // Arriving from the consistency map: show that month and open the day log.
  useEffect(() => {
    if (!jump) return;
    const target = dateFromKey(jump.date);
    setCursor(new Date(target.getFullYear(), target.getMonth(), 1));
    setFocusKey(jump.date);
    setScope('day');
    setQuickCreate(false);
    setSelected(jump.date);
    onJumpConsumed?.();
    // The nonce makes a repeat click on the same day open it again.
  }, [jump]);

  const year = cursor.getFullYear();
  const month = cursor.getMonth();
  const monthTrades = tradesForMonth(journal.trades, year, month);
  const monthStats = aggregate(monthTrades);
  const allStats = aggregate(journal.trades);
  const dayMap = byDay(monthTrades);

  const offset = new Date(year, month, 1).getDay();
  const daysInMonth = new Date(year, month + 1, 0).getDate();
  const totalCells = Math.ceil((offset + daysInMonth) / 7) * 7;
  const cells: CalendarCell[] = Array.from({ length: totalCells }, (_, index) => {
    const dayNumber = index - offset + 1;
    const date = new Date(year, month, dayNumber);
    return {
      key: dateKey(date),
      day: date.getDate(),
      inMonth: dayNumber >= 1 && dayNumber <= daysInMonth,
    };
  });

  const weeks: WeekSummary[] = [];
  for (let start = 0; start < cells.length; start += 7) {
    const row = cells.slice(start, start + 7);
    const inMonth = row.filter((cell) => cell.inMonth);
    if (inMonth.length === 0) continue;
    const keys = new Set(inMonth.map((cell) => cell.key));
    const weekTrades = monthTrades.filter((trade) => keys.has(trade.date));
    const index = weeks.length + 1;
    weeks.push({
      index,
      label: `Week ${index}`,
      range: `${shortDate(inMonth[0].key)} – ${shortDate(inMonth[inMonth.length - 1].key)}`,
      startKey: inMonth[0].key,
      endKey: inMonth[inMonth.length - 1].key,
      cells: row,
      trades: weekTrades,
      stats: aggregate(weekTrades),
    });
  }

  const focusWeek = weeks.find((week) => focusKey >= week.startKey && focusKey <= week.endKey) ?? null;
  const dayTrades = journal.trades.filter((trade) => trade.date === focusKey);
  const scopedStats =
    scope === 'all'
      ? allStats
      : scope === 'month'
        ? monthStats
        : scope === 'week'
          ? focusWeek?.stats ?? aggregate([])
          : aggregate(dayTrades);

  const focusDayLabel = dateFromKey(focusKey).toLocaleDateString('en-US', {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  });
  const scopePeriodLabel =
    scope === 'all'
      ? `All time · ${allStats.count} trade${allStats.count === 1 ? '' : 's'}`
      : scope === 'month'
        ? monthTitle(cursor)
        : scope === 'week'
          ? focusWeek
            ? `${focusWeek.label} · ${focusWeek.range}`
            : 'No week selected'
          : focusDayLabel;

  const setMonth = (next: Date) => {
    setCursor(new Date(next.getFullYear(), next.getMonth(), 1));
    const nextTrades = tradesForMonth(journal.trades, next.getFullYear(), next.getMonth());
    const latest = nextTrades.reduce((max, trade) => (trade.date > max ? trade.date : max), '');
    setFocusKey(latest || dateKey(new Date(next.getFullYear(), next.getMonth(), 1)));
  };

  const goToday = () => {
    setCursor(new Date(now.getFullYear(), now.getMonth(), 1));
    setFocusKey(today);
  };

  const addToday = () => {
    goToday();
    setQuickCreate(true);
    setSelected(today);
  };

  const changeScope = (next: Scope) => {
    if (next === 'week' && !focusWeek?.stats.count && focusKey !== today) {
      const activeWeek = weeks.find((week) => week.stats.count > 0);
      if (activeWeek) setFocusKey(activeWeek.startKey);
    }
    if (next === 'day' && focusKey !== today && !journal.trades.some((trade) => trade.date === focusKey)) {
      const candidates = focusWeek
        ? monthTrades.filter((trade) => trade.date >= focusWeek.startKey && trade.date <= focusWeek.endKey)
        : monthTrades;
      const latest = (candidates.length ? candidates : monthTrades).reduce(
        (max, trade) => (trade.date > max ? trade.date : max),
        '',
      );
      if (latest) setFocusKey(latest);
    }
    setScope(next);
  };

  const openDay = (key: string) => {
    setFocusKey(key);
    setScope('day');
    setQuickCreate(false);
    setSelected(key);
  };

  const openWeek = (week: WeekSummary) => {
    setFocusKey(week.startKey);
    setScope('week');
    setAnalysis({
      kind: 'week',
      title: week.label,
      subtitle: `${week.range} · ${monthTitle(cursor)}`,
      trades: week.trades,
    });
  };

  const openMonth = () => {
    const latest = monthTrades.reduce((max, trade) => (trade.date > max ? trade.date : max), '');
    setFocusKey(latest || dateKey(new Date(year, month, 1)));
    setScope('month');
    setAnalysis({
      kind: 'month',
      title: monthTitle(cursor),
      subtitle: `${monthStats.count} trade${monthStats.count === 1 ? '' : 's'} · ${monthStats.wins}W / ${monthStats.losses}L`,
      trades: monthTrades,
    });
  };

  return (
    <div className="page">
      <div className="page-head">
        <div>
          <span className="eyebrow">Performance</span>
          <h1>Trading Journal</h1>
          <p>Daily sessions, weekly rollups and a monthly deep-dive in one calendar.</p>
        </div>
        <div className="page-head-actions">
          <button type="button" className="btn btn-primary" onClick={addToday}>
            <Plus size={14} />
            Add trade
          </button>
        </div>
      </div>

      <section className="card metrics-card">
        <div className="metrics-head">
          <div className="metrics-head-copy">
            <span className="eyebrow">Showing</span>
            <strong className="metrics-period">{scopePeriodLabel}</strong>
          </div>
          <label className="scope-control">
            <span>Period</span>
            <span className="scope-select-wrap">
              <select
                className="scope-select"
                value={scope}
                onChange={(event) => changeScope(event.target.value as Scope)}
                aria-label="Metrics period"
              >
                <option value="month">Month</option>
                <option value="week">Week</option>
                <option value="day">Day</option>
                <option value="all">All time</option>
              </select>
              <ChevronDown size={12} />
            </span>
          </label>
        </div>
        <div className="metrics-strip">
          <Metric
            label="Net P&L"
            value={adaptiveMoney(scopedStats.net)}
            exact={money(scopedStats.net)}
            tone={toneClass(scopedStats.net)}
          />
          <Metric label="Win rate" value={percent(scopedStats.winRate, 0)} />
          <Metric label="Profit factor" value={factorLabel(scopedStats)} />
          <Metric
            label="Average win"
            value={adaptiveMoney(scopedStats.avgWin, false)}
            exact={money(scopedStats.avgWin, false)}
          />
          <Metric
            label="Average loss"
            value={adaptiveMoney(scopedStats.avgLoss, false)}
            exact={money(scopedStats.avgLoss, false)}
          />
          <Metric label="Total trades" value={String(scopedStats.count)} />
        </div>
      </section>

      <section className={`card calendar-card${journal.trades.length === 0 ? ' is-empty' : ''}`}>
        <div className="calendar-toolbar">
          <div>
            <h2>{monthTitle(cursor)}</h2>
            <span className="muted-xs">
              {monthStats.count} trade{monthStats.count === 1 ? '' : 's'} · {monthStats.wins}W /{' '}
              {monthStats.losses}L
            </span>
          </div>
          <div className="calendar-nav">
            <button
              type="button"
              className="icon-btn"
              onClick={() => setMonth(new Date(year, month - 1, 1))}
              aria-label="Previous month"
            >
              <ChevronLeft size={15} />
            </button>
            <button type="button" className="btn btn-ghost btn-sm" onClick={goToday}>
              Today
            </button>
            <button
              type="button"
              className="icon-btn"
              onClick={() => setMonth(new Date(year, month + 1, 1))}
              aria-label="Next month"
            >
              <ChevronRight size={15} />
            </button>
          </div>
        </div>

        {journal.trades.length === 0 ? (
          <div className="journal-empty">
            <span className="journal-empty-icon" aria-hidden="true">
              <CalendarPlus size={23} />
            </span>
            <span className="eyebrow">A clean slate</span>
            <h2>Your first trade starts here.</h2>
            <p>
              Log the entry, stop and targets. Weekly rollups, performance metrics and the
              consistency map fill themselves in as you go.
            </p>
            <button type="button" className="btn btn-primary journal-empty-action" onClick={addToday}>
              <Plus size={14} />
              Record your first trade
            </button>
            <span className="journal-empty-note">Saved only in journal.json on this computer.</span>
          </div>
        ) : null}

        <div className="calendar-weekdays">
          {WEEKDAYS.map((weekday) => (
            <span key={weekday}>{weekday}</span>
          ))}
          <span className="week-column-head">Week</span>
        </div>

        <div className="calendar-grid">
          {weeks.map((week) => {
            const weekFocused = scope === 'week' && focusKey >= week.startKey && focusKey <= week.endKey;
            return (
              <div className="calendar-row" key={week.label}>
                {week.cells.map((cell) => {
                  const day = dayMap.get(cell.key);
                  const classes = [
                    'calendar-cell',
                    cell.inMonth ? '' : 'is-outside',
                    cell.key === today ? 'is-today' : '',
                    cell.key === selected ? 'is-selected' : '',
                    cell.key === focusKey && scope === 'day' ? 'is-focus' : '',
                    day ? 'has-trades' : '',
                  ]
                    .filter(Boolean)
                    .join(' ');
                  return (
                    <button
                      key={cell.key}
                      type="button"
                      className={classes}
                      disabled={!cell.inMonth}
                      onClick={() => openDay(cell.key)}
                      aria-label={`Open trades for ${cell.key}`}
                      title={
                        day
                          ? `${cell.key} · ${money(day.net)} · ${day.count} trade${day.count === 1 ? '' : 's'}`
                          : `${cell.key} · no trades`
                      }
                    >
                      <span className="cell-top">
                        <span className="cell-date">{cell.day}</span>
                        {day && (day.wins > 0 || day.losses > 0) ? (
                          <span className="wl-badge">
                            {day.wins > 0 ? <em className="win">{day.wins}W</em> : null}
                            {day.wins > 0 && day.losses > 0 ? <span className="wl-sep">/</span> : null}
                            {day.losses > 0 ? <em className="loss">{day.losses}L</em> : null}
                          </span>
                        ) : null}
                      </span>
                      <span className={`cell-pnl ${day ? toneClass(day.net) : 'is-empty'}${day ? fitClass(compactMoney(day.net)) : ''}`}>
                        {day ? compactMoney(day.net) : ''}
                      </span>
                      <span className="cell-count">
                        {day ? `${day.count} trade${day.count === 1 ? '' : 's'}` : ''}
                      </span>
                    </button>
                  );
                })}
                <button
                  type="button"
                  className={`week-summary${weekFocused ? ' is-focus' : ''}`}
                  onClick={() => openWeek(week)}
                  aria-label={`Open ${week.label} analysis, ${week.range}`}
                  title={`${week.label} · ${week.range} · ${money(week.stats.net)} · ${week.stats.count} trade${
                    week.stats.count === 1 ? '' : 's'
                  }`}
                >
                  <span className="week-summary-label">
                    <span>W{week.index}</span>
                    <ChevronRight size={11} />
                  </span>
                  <strong
                    className={`${week.stats.count ? toneClass(week.stats.net) : 'is-neutral'}${
                      week.stats.count ? fitClass(compactMoney(week.stats.net)) : ''
                    }`}
                  >
                    {week.stats.count ? compactMoney(week.stats.net) : '—'}
                  </strong>
                  <span className="week-summary-meta">
                    {week.stats.count
                      ? `${week.stats.count} tr · ${percent(week.stats.winRate, 0)}`
                      : 'No trades'}
                  </span>
                </button>
              </div>
            );
          })}
        </div>

        <button
          type="button"
          className={`month-summary${scope === 'month' ? ' is-focus' : ''}`}
          onClick={openMonth}
          aria-label={`Open ${monthTitle(cursor)} deep analysis`}
        >
          <span className="month-summary-badge">Month</span>
          <span className="month-summary-copy">
            <strong>{monthTitle(cursor)}</strong>
            <span>
              {monthStats.count} trade{monthStats.count === 1 ? '' : 's'} · {monthStats.wins}W /{' '}
              {monthStats.losses}L
            </span>
          </span>
          <span className="month-summary-metrics">
            <span title={money(monthStats.net)}>
              <em>Net</em>
              <strong className={toneClass(monthStats.net)}>{compactMoney(monthStats.net)}</strong>
            </span>
            <span>
              <em>Win</em>
              <strong>{percent(monthStats.winRate, 0)}</strong>
            </span>
            <span>
              <em>PF</em>
              <strong>{factorLabel(monthStats)}</strong>
            </span>
          </span>
          <ChevronRight size={14} className="month-summary-arrow" />
        </button>

        <div className="calendar-foot">
          <span className="legend">
            <span className="legend-dot is-positive" /> Signed trade result
          </span>
          <span className="muted-xs">Click a week or the month row for deep analysis; dates open the trade log</span>
        </div>
      </section>

      {selected ? (
        <TradeDrawer
          key={`${selected}:${quickCreate ? 'new' : 'day'}`}
          date={selected}
          startCreating={quickCreate}
          onClose={() => {
            setSelected(null);
            setQuickCreate(false);
          }}
        />
      ) : null}
      {analysis ? <PeriodAnalysisModal target={analysis} onClose={() => setAnalysis(null)} /> : null}
    </div>
  );
}
