/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useMemo, useState } from 'react';
import { ChevronLeft, ChevronRight } from 'lucide-react';
import { dateKey } from '../../shared/defaults';
import { useVault } from '../store';
import { money, monthTitle, shortDate } from '../services/format';

const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const MONTH_LABELS = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

type Mode = 'year' | 'month';
type Tone = 'win' | 'loss' | 'even';

interface DayStat {
  net: number;
  count: number;
  wins: number;
  losses: number;
  breakeven: number;
}

interface DayCell {
  key: string;
  date: Date;
  day: number;
  inView: boolean;
  stat?: DayStat;
  tone?: Tone;
  level: number;
}

interface ConsistencyViewProps {
  onOpenDay: (date: string) => void;
}

function toneOf(net: number): Tone {
  return net > 0.004 ? 'win' : net < -0.004 ? 'loss' : 'even';
}

function levelOf(net: number, maxAbs: number): number {
  if (maxAbs <= 0) return 1;
  const ratio = Math.min(1, Math.abs(net) / maxAbs);
  if (ratio > 0.72) return 4;
  if (ratio > 0.42) return 3;
  if (ratio > 0.16) return 2;
  return 1;
}

function daysInYear(year: number): number {
  return new Date(year, 1, 29).getMonth() === 1 ? 366 : 365;
}

function makeCell(
  date: Date,
  inView: boolean,
  stats: Map<string, DayStat>,
  maxAbs: number,
): DayCell {
  const key = dateKey(date);
  const stat = stats.get(key);
  return {
    key,
    date,
    day: date.getDate(),
    inView,
    stat,
    tone: stat ? toneOf(stat.net) : undefined,
    level: stat ? levelOf(stat.net, maxAbs) : 0,
  };
}

/** Sunday-first GitHub columns covering the whole calendar year. */
function buildYearWeeks(year: number): Date[][] {
  const first = new Date(year, 0, 1);
  const start = new Date(year, 0, 1 - first.getDay());
  const last = new Date(year, 11, 31);
  const finish = new Date(year, 11, 31 + (6 - last.getDay()));
  const weeks: Date[][] = [];

  for (let offset = 0; ; offset += 7) {
    const weekStart = new Date(start.getFullYear(), start.getMonth(), start.getDate() + offset);
    if (weekStart > finish) break;
    weeks.push(
      Array.from(
        { length: 7 },
        (_, index) =>
          new Date(weekStart.getFullYear(), weekStart.getMonth(), weekStart.getDate() + index),
      ),
    );
  }
  return weeks;
}

function YearCell({
  cell,
  onHover,
  onOpen,
}: {
  cell: DayCell;
  onHover: (cell: DayCell) => void;
  onOpen: (date: string) => void;
}) {
  if (!cell.inView) return <span className="heat-cell is-outside" aria-hidden="true" />;

  const label = `${cell.key} · ${cell.stat ? `${money(cell.stat.net)} · ${cell.stat.count} trade${cell.stat.count === 1 ? '' : 's'}` : 'No trades'}`;

  if (!cell.stat) {
    return (
      <span className="heat-cell is-empty" title={label} onMouseEnter={() => onHover(cell)} />
    );
  }

  return (
    <button
      type="button"
      className={`heat-cell is-${cell.tone} l${cell.level}`}
      title={label}
      aria-label={`${label}. Open this day in the trading journal.`}
      onMouseEnter={() => onHover(cell)}
      onFocus={() => onHover(cell)}
      onClick={() => onOpen(cell.key)}
    />
  );
}

function MonthCell({
  cell,
  onHover,
  onOpen,
}: {
  cell: DayCell;
  onHover: (cell: DayCell) => void;
  onOpen: (date: string) => void;
}) {
  if (!cell.inView) return <span className="month-cell is-outside" aria-hidden="true" />;

  const classes = ['month-cell', cell.stat ? `is-${cell.tone} l${cell.level}` : 'is-empty']
    .filter(Boolean)
    .join(' ');

  if (!cell.stat) {
    return (
      <div
        className={classes}
        title={`${cell.key} · No trades`}
        onMouseEnter={() => onHover(cell)}
      />
    );
  }

  return (
    <button
      type="button"
      className={classes}
      title={`${cell.key} · ${money(cell.stat.net)} · ${cell.stat.count} trade${cell.stat.count === 1 ? '' : 's'}`}
      aria-label={`${shortDate(cell.key)} · ${money(cell.stat.net)} across ${cell.stat.count} trade${cell.stat.count === 1 ? '' : 's'}. Open in the trading journal.`}
      onMouseEnter={() => onHover(cell)}
      onFocus={() => onHover(cell)}
      onClick={() => onOpen(cell.key)}
    />
  );
}

export function ConsistencyView({ onOpenDay }: ConsistencyViewProps) {
  const { journal } = useVault();
  const now = new Date();
  const currentYear = now.getFullYear();
  const [mode, setMode] = useState<Mode>('year');
  const [yearCursor, setYearCursor] = useState(currentYear);
  const [monthCursor, setMonthCursor] = useState(() => new Date(now.getFullYear(), now.getMonth(), 1));
  const [hovered, setHovered] = useState<DayCell | null>(null);

  const stats = useMemo(() => {
    const map = new Map<string, DayStat>();
    for (const trade of journal.trades) {
      if (!Number.isFinite(trade.result)) continue;
      const current = map.get(trade.date) ?? {
        net: 0,
        count: 0,
        wins: 0,
        losses: 0,
        breakeven: 0,
      };
      current.net += trade.result;
      current.count += 1;
      if (trade.result > 0.004) current.wins += 1;
      else if (trade.result < -0.004) current.losses += 1;
      else current.breakeven += 1;
      map.set(trade.date, current);
    }
    for (const [key, value] of map) map.set(key, { ...value, net: Math.round(value.net * 100) / 100 });
    return map;
  }, [journal.trades]);

  const maxAbs = useMemo(() => {
    let max = 0;
    for (const stat of stats.values()) max = Math.max(max, Math.abs(stat.net));
    return Math.max(max, 1);
  }, [stats]);

  const yearWeeks = useMemo(() => buildYearWeeks(yearCursor), [yearCursor]);
  const yearCells = useMemo(
    () =>
      yearWeeks.map((week) =>
        week.map((date) => makeCell(date, date.getFullYear() === yearCursor, stats, maxAbs)),
      ),
    [yearWeeks, yearCursor, stats, maxAbs],
  );

  const monthCells = useMemo(() => {
    const y = monthCursor.getFullYear();
    const m = monthCursor.getMonth();
    const offset = new Date(y, m, 1).getDay();
    const totalDays = new Date(y, m + 1, 0).getDate();
    const total = Math.ceil((offset + totalDays) / 7) * 7;
    return Array.from({ length: total }, (_, index) => {
      const dayNumber = index - offset + 1;
      const date = new Date(y, m, dayNumber);
      const inView = dayNumber >= 1 && dayNumber <= totalDays;
      return inView
        ? makeCell(date, true, stats, maxAbs)
        : ({ key: dateKey(date), date, day: date.getDate(), inView: false, level: 0 } as DayCell);
    });
  }, [monthCursor, stats, maxAbs]);

  const monthLabels = useMemo(() => {
    let lastMonth = -1;
    return yearWeeks.map((week) => {
      const firstInYear = week.find((date) => date.getFullYear() === yearCursor);
      if (!firstInYear) return '';
      if (firstInYear.getMonth() === lastMonth) return '';
      lastMonth = firstInYear.getMonth();
      return MONTH_LABELS[firstInYear.getMonth()];
    });
  }, [yearWeeks, yearCursor]);

  const activeDays = useMemo(
    () =>
      (mode === 'year' ? yearCells.flat() : monthCells).filter(
        (cell) => cell.inView && cell.stat,
      ),
    [mode, yearCells, monthCells],
  );

  const counts = useMemo(
    () =>
      activeDays.reduce(
        (acc, cell) => {
          const stat = cell.stat!;
          acc.net += stat.net;
          acc.trades += stat.count;
          if (cell.tone === 'win') acc.wins += 1;
          else if (cell.tone === 'loss') acc.losses += 1;
          else acc.even += 1;
          return acc;
        },
        { net: 0, trades: 0, wins: 0, losses: 0, even: 0 },
      ),
    [activeDays],
  );

  const readout = hovered?.inView ? hovered : null;
  const monthDayCount = new Date(monthCursor.getFullYear(), monthCursor.getMonth() + 1, 0).getDate();
  const isCurrentMonth =
    monthCursor.getFullYear() === now.getFullYear() && monthCursor.getMonth() === now.getMonth();
  const isCurrentYear = yearCursor === currentYear;

  const shiftMonth = (delta: number) => {
    setMonthCursor(
      new Date(monthCursor.getFullYear(), monthCursor.getMonth() + delta, 1),
    );
    setHovered(null);
  };

  /** The year and month cursors stay together when either one crosses a year. */
  const shiftYear = (delta: number) => {
    const nextYear = yearCursor + delta;
    setYearCursor(nextYear);
    setMonthCursor(new Date(nextYear, monthCursor.getMonth(), 1));
    setHovered(null);
  };

  const returnToCurrentYear = () => {
    setYearCursor(currentYear);
    setMonthCursor(new Date(currentYear, now.getMonth(), 1));
    setHovered(null);
  };

  return (
    <div className="page consistency-page">
      <div className="page-head">
        <div>
          <span className="eyebrow">Performance map</span>
          <h1>Consistency</h1>
          <p>
            Every trading day of the year, coloured by its result. Open any trading day straight in
            the journal.
          </p>
        </div>
        <div className="page-head-actions">
          <div className="heat-mode" role="group" aria-label="Heat map range">
            <button
              type="button"
              className={mode === 'year' ? 'is-active' : ''}
              aria-pressed={mode === 'year'}
              onClick={() => {
                setYearCursor(monthCursor.getFullYear());
                setMode('year');
                setHovered(null);
              }}
            >
              Year
            </button>
            <button
              type="button"
              className={mode === 'month' ? 'is-active' : ''}
              aria-pressed={mode === 'month'}
              onClick={() => {
                setMode('month');
                setHovered(null);
              }}
            >
              Month
            </button>
          </div>
        </div>
      </div>

      <section className="card heatmap-card">
        <header className="heatmap-head">
          <div className="heatmap-title">
            <h2>
              {mode === 'year'
                ? `${yearCursor} · ${daysInYear(yearCursor)} days`
                : monthTitle(monthCursor)}
            </h2>
            <span className="muted-xs">
              {mode === 'year' ? daysInYear(yearCursor) : monthDayCount} days · {counts.trades} trade
              {counts.trades === 1 ? '' : 's'} · {activeDays.length} trading day
              {activeDays.length === 1 ? '' : 's'}
            </span>
          </div>

          <div className="heatmap-head-right">
            <div className={`heat-readout${readout ? ' has-day' : ''}`}>
              {readout ? (
                <>
                  <span className="heat-readout-date">{shortDate(readout.key)}</span>
                  {readout.stat ? (
                    <>
                      <strong
                        className={`heat-readout-net ${
                          readout.tone === 'win'
                            ? 'is-positive'
                            : readout.tone === 'loss'
                              ? 'is-negative'
                              : 'heat-even-text'
                        }`}
                      >
                        {money(readout.stat.net)}
                      </strong>
                      <span className="heat-readout-meta">
                        {readout.stat.count} trade{readout.stat.count === 1 ? '' : 's'} · click to
                        open
                      </span>
                    </>
                  ) : (
                    <span className="heat-readout-meta">No trades</span>
                  )}
                </>
              ) : (
                <span className="heat-readout-meta">Hover a day for its result</span>
              )}
            </div>

            {mode === 'month' ? (
              <div className="heat-month-nav">
                <button
                  type="button"
                  className="icon-btn"
                  onClick={() => shiftMonth(-1)}
                  aria-label="Previous month"
                >
                  <ChevronLeft size={15} />
                </button>
                {isCurrentMonth ? (
                  <span className="heat-month-chip is-current">This month</span>
                ) : (
                  <button
                    type="button"
                    className="btn btn-ghost btn-sm"
                    title={`Back to ${monthTitle(new Date(now.getFullYear(), now.getMonth(), 1))}`}
                    onClick={() => setMonthCursor(new Date(now.getFullYear(), now.getMonth(), 1))}
                  >
                    {monthCursor.toLocaleDateString('en-US', { month: 'long' })}
                  </button>
                )}
                <button
                  type="button"
                  className="icon-btn"
                  onClick={() => shiftMonth(1)}
                  aria-label="Next month"
                >
                  <ChevronRight size={15} />
                </button>
              </div>
            ) : (
              <div className="heat-month-nav heat-year-nav">
                <button
                  type="button"
                  className="icon-btn"
                  onClick={() => shiftYear(-1)}
                  aria-label="Previous year"
                >
                  <ChevronLeft size={15} />
                </button>
                {isCurrentYear ? (
                  <span className="heat-month-chip is-current">This year</span>
                ) : (
                  <button
                    type="button"
                    className="btn btn-ghost btn-sm"
                    title={`Back to ${currentYear}`}
                    onClick={returnToCurrentYear}
                  >
                    {yearCursor}
                  </button>
                )}
                <button
                  type="button"
                  className="icon-btn"
                  onClick={() => shiftYear(1)}
                  aria-label="Next year"
                >
                  <ChevronRight size={15} />
                </button>
              </div>
            )}
          </div>
        </header>

        <div className="heat-stats">
          <div className="heat-stat">
            <span>Net P&amp;L</span>
            <strong
              className={
                counts.net > 0.004 ? 'is-positive' : counts.net < -0.004 ? 'is-negative' : ''
              }
            >
              {money(counts.net)}
            </strong>
          </div>
          <div className="heat-stat">
            <span>Trading days</span>
            <strong>{activeDays.length}</strong>
          </div>
          <div className="heat-stat">
            <span>Green days</span>
            <strong className="is-positive">{counts.wins}</strong>
          </div>
          <div className="heat-stat">
            <span>Red days</span>
            <strong className="is-negative">{counts.losses}</strong>
          </div>
          <div className="heat-stat">
            <span>Breakeven</span>
            <strong className="heat-even-text">{counts.even}</strong>
          </div>
        </div>

        <div className="heatmap-scroll">
          {mode === 'year' ? (
            <div className="year-heatmap">
              <div
                className="year-months"
                style={{ gridTemplateColumns: `repeat(${yearWeeks.length}, var(--heat-cell))` }}
              >
                {monthLabels.map((label, index) => (
                  <span key={`${label}-${index}`}>{label}</span>
                ))}
              </div>
              <div className="year-body">
                <div className="year-weekdays" aria-hidden="true">
                  {WEEKDAYS.map((label, index) => (
                    <span key={label}>{index === 1 || index === 3 || index === 5 ? label : ''}</span>
                  ))}
                </div>
                <div
                  className="year-grid"
                  style={{ gridTemplateColumns: `repeat(${yearWeeks.length}, var(--heat-cell))` }}
                >
                  {yearCells.map((week) =>
                    week.map((cell) => (
                      <YearCell
                        key={cell.key}
                        cell={cell}
                        onHover={setHovered}
                        onOpen={onOpenDay}
                      />
                    )),
                  )}
                </div>
              </div>
            </div>
          ) : (
            <div className="month-heatmap">
              <div className="month-weekdays" aria-hidden="true">
                {WEEKDAYS.map((label) => (
                  <span key={label}>{label}</span>
                ))}
              </div>
              <div className="month-grid">
                {monthCells.map((cell) => (
                  <MonthCell
                    key={cell.key}
                    cell={cell}
                    onHover={setHovered}
                    onOpen={onOpenDay}
                  />
                ))}
              </div>
            </div>
          )}
        </div>

        <footer className="heatmap-foot">
          <div className="heat-legend" aria-label="No trades, breakeven, loss and win">
            <span>Less</span>
            <i className="heat-swatch is-empty" title="No trades" />
            <i className="heat-swatch is-even" title="Breakeven" />
            <i className="heat-swatch is-loss" title="Loss" />
            <i className="heat-swatch is-win" title="Win" />
            <span>More</span>
          </div>
          <span className="heat-foot-hint">Click a trading day to open it in the journal</span>
        </footer>
      </section>
    </div>
  );
}
