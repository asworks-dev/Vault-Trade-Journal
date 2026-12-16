/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useState, type MouseEvent } from 'react';
import type { Trade } from '../../shared/types';
import { Modal } from '../components/Overlay';
import {
  money,
  outcomeClass,
  outcomeLabel,
  percent,
  shortDate,
  tradeMovePct,
  tradeOutcome,
  tradePnl,
} from '../services/format';
import { aggregate, byDay, type AggregateStats } from '../services/metrics';

export interface AnalysisTarget {
  kind: 'week' | 'month';
  title: string;
  subtitle: string;
  trades: Trade[];
}

interface RiskRow {
  trade: Trade;
  targetR: number;
  plannedR: number | null;
  capture: number | null;
}

function toneClass(value: number): string {
  return value > 0.004 ? 'is-positive' : value < -0.004 ? 'is-negative' : 'is-neutral';
}

function factorLabel(stats: AggregateStats): string {
  return stats.profitFactor === null ? (stats.grossWin > 0 ? '∞' : '—') : stats.profitFactor.toFixed(2);
}

function average(values: number[]): number | null {
  return values.length ? values.reduce((sum, value) => sum + value, 0) / values.length : null;
}

function rLabel(value: number | null): string {
  return value === null ? '—' : `${value.toFixed(2)}R`;
}

function rrMultiple(rr?: string): number | null {
  const match = /^(\d+(?:\.\d+)?):(\d+(?:\.\d+)?)$/.exec(rr ?? '');
  if (!match) return null;
  const risk = Number(match[1]);
  const reward = Number(match[2]);
  return risk > 0 ? reward / risk : null;
}

function Kpi({ label, value, tone }: { label: string; value: string; tone?: string }) {
  return (
    <div className="analysis-kpi">
      <span className="metric-label">{label}</span>
      <strong className={`metric-value${tone ? ` ${tone}` : ''}`}>{value}</strong>
    </div>
  );
}

function EquityCurve({
  values,
  final,
  selectedIndex,
  onSelect,
}: {
  values: number[];
  final: number;
  selectedIndex: number | null;
  onSelect: (index: number) => void;
}) {
  const chartWidth = 680;
  const chartHeight = 170;
  const padX = 8;
  const padY = 14;
  const min = Math.min(0, ...values);
  const max = Math.max(0, ...values);
  const span = Math.max(max - min, 0.01);
  const points = values.map((value, index) => ({
    x: padX + (index / Math.max(values.length - 1, 1)) * (chartWidth - padX * 2),
    y: padY + ((max - value) / span) * (chartHeight - padY * 2),
  }));
  const first = points[0];
  const last = points[points.length - 1];
  const zeroY = padY + ((max - 0) / span) * (chartHeight - padY * 2);
  const line = points.map((point) => `${point.x},${point.y}`).join(' ');
  const area = `M ${first.x},${chartHeight - padY} L ${points
    .map((point) => `${point.x},${point.y}`)
    .join(' L ')} L ${last.x},${chartHeight - padY} Z`;
  const finalTone = toneClass(final);
  const selectedPoint = selectedIndex !== null ? points[selectedIndex + 1] : undefined;

  const selectNearest = (event: MouseEvent<SVGSVGElement>) => {
    const rect = event.currentTarget.getBoundingClientRect();
    const clickX = ((event.clientX - rect.left) / Math.max(rect.width, 1)) * chartWidth;
    let nearest = 1;
    for (let index = 1; index < points.length; index += 1) {
      if (Math.abs(points[index].x - clickX) < Math.abs(points[nearest].x - clickX)) nearest = index;
    }
    onSelect(nearest - 1);
  };

  return (
    <svg
      className={`equity-chart ${finalTone} is-interactive`}
      viewBox={`0 0 ${chartWidth} ${chartHeight}`}
      preserveAspectRatio="none"
      role="img"
      aria-label="Cumulative profit and loss by closed trade. Click a point or the line to inspect the nearest trade."
      onClick={selectNearest}
    >
      <line
        x1={padX}
        x2={chartWidth - padX}
        y1={zeroY}
        y2={zeroY}
        className="equity-zero"
        vectorEffect="non-scaling-stroke"
      />
      <path d={area} className="equity-area" />
      <polyline points={line} fill="none" className="equity-line" vectorEffect="non-scaling-stroke" />
      {points.slice(1).map((point, index) => (
        <circle key={`equity-point-${index}`} cx={point.x} cy={point.y} r={2.2} className="equity-point" />
      ))}
      {selectedPoint ? (
        <>
          <g className="equity-guide" style={{ transform: `translateX(${selectedPoint.x}px)` }}>
            <line
              x1={0}
              x2={0}
              y1={padY}
              y2={chartHeight - padY}
              className="equity-selected-line"
              vectorEffect="non-scaling-stroke"
            />
          </g>
          <g
            className="equity-marker"
            style={{ transform: `translate(${selectedPoint.x}px, ${selectedPoint.y}px)` }}
          >
            <circle cx={0} cy={0} r={10} className="equity-selected-halo" />
            <circle cx={0} cy={0} r={4.4} className="equity-selected-dot" />
          </g>
        </>
      ) : (
        <circle cx={last.x} cy={last.y} r={3.2} className="equity-dot" />
      )}
      {points.slice(1).map((point, index) => (
        <circle
          key={index}
          cx={point.x}
          cy={point.y}
          r={9}
          className="equity-hit"
          onClick={(event) => {
            event.stopPropagation();
            onSelect(index);
          }}
        />
      ))}
    </svg>
  );
}

export function PeriodAnalysisModal({ target, onClose }: { target: AnalysisTarget; onClose: () => void }) {
  const [selectedTradeIndex, setSelectedTradeIndex] = useState<number | null>(null);
  const stats = aggregate(target.trades);
  const ordered = [...target.trades].sort((a, b) =>
    `${a.date} ${a.entryTime ?? ''}`.localeCompare(`${b.date} ${b.entryTime ?? ''}`),
  );
  const priced = ordered.map((trade) => ({ trade, pnl: tradePnl(trade) }));
  const cumulative: number[] = [0];
  for (const item of priced) {
    cumulative.push(cumulative[cumulative.length - 1] + item.pnl);
  }
  const final = cumulative[cumulative.length - 1] ?? 0;

  let peak = 0;
  let maxDrawdown = 0;
  for (const value of cumulative) {
    peak = Math.max(peak, value);
    maxDrawdown = Math.min(maxDrawdown, value - peak);
  }

  const daily = [...byDay(target.trades).values()].sort((a, b) => a.date.localeCompare(b.date));
  const bestDay = daily.reduce<(typeof daily)[number] | null>(
    (best, day) => (!best || day.net > best.net ? day : best),
    null,
  );
  const worstDay = daily.reduce<(typeof daily)[number] | null>(
    (worst, day) => (!worst || day.net < worst.net ? day : worst),
    null,
  );
  const bestTrade = priced.reduce<(typeof priced)[number] | null>(
    (best, item) => (!best || item.pnl > best.pnl ? item : best),
    null,
  );
  const worstTrade = priced.reduce<(typeof priced)[number] | null>(
    (worst, item) => (!worst || item.pnl < worst.pnl ? item : worst),
    null,
  );
  const greenDays = daily.filter((day) => day.net > 0.004).length;
  const redDays = daily.filter((day) => day.net < -0.004).length;
  const expectancy = stats.count ? stats.net / stats.count : 0;

  const symbolMap = new Map<
    string,
    { symbol: string; count: number; net: number; wins: number; losses: number; dates: Set<string> }
  >();
  for (const { trade, pnl } of priced) {
    const entry =
      symbolMap.get(trade.symbol) ??
      { symbol: trade.symbol, count: 0, net: 0, wins: 0, losses: 0, dates: new Set<string>() };
    entry.count += 1;
    entry.net += pnl;
    entry.dates.add(trade.date);
    if (pnl > 0.004) entry.wins += 1;
    else if (pnl < -0.004) entry.losses += 1;
    symbolMap.set(trade.symbol, entry);
  }
  const symbolRows = [...symbolMap.values()]
    .map((entry) => {
      const decided = entry.wins + entry.losses;
      return {
        ...entry,
        dates: [...entry.dates].sort(),
        winRate: decided ? (entry.wins / decided) * 100 : 0,
      };
    })
    .sort((a, b) => b.count - a.count || b.net - a.net);
  const maxSymbolCount = Math.max(1, ...symbolRows.map((row) => row.count));

  const maxDayAbs = Math.max(1, ...daily.map((day) => Math.abs(day.net)));
  const winRate = stats.winRate;
  const totalForDonut = Math.max(stats.count, 1);
  const winShare = (stats.wins / totalForDonut) * 100;
  const lossShare = (stats.losses / totalForDonut) * 100;
  const breakevenShare = (stats.breakeven / totalForDonut) * 100;

  const riskRows: RiskRow[] = [];
  for (const { trade } of priced) {
    const entry = trade.entryPrice;
    const stop = trade.stopLoss;
    if (typeof stop !== 'number' || !Number.isFinite(stop) || stop <= 0 || stop >= entry) continue;
    const risk = entry - stop;
    const targets = (trade.takeProfits ?? []).filter((value) => Number.isFinite(value) && value > entry);
    if (!targets.length) continue;
    const target = Math.max(...targets);
    const targetR = (target - entry) / risk;
    riskRows.push({
      trade,
      targetR,
      plannedR: rrMultiple(trade.rr) ?? targetR,
      capture: typeof trade.percentage === 'number' ? trade.percentage : null,
    });
  }
  const avgTargetR = average(riskRows.map((row) => row.targetR));
  const avgPlannedR = average(
    riskRows.filter((row) => row.plannedR !== null).map((row) => row.plannedR!),
  );
  const avgCapture = average(
    riskRows.filter((row) => row.capture !== null).map((row) => row.capture!),
  );
  const oneRRate = riskRows.length
    ? (riskRows.filter((row) => row.targetR >= 1).length / riskRows.length) * 100
    : 0;
  const riskBuckets = [
    { label: '< -1R', tone: 'is-negative', count: riskRows.filter((row) => row.targetR < -1).length },
    {
      label: '-1R – 0',
      tone: 'is-negative',
      count: riskRows.filter((row) => row.targetR >= -1 && row.targetR < 0).length,
    },
    {
      label: '0 – 1R',
      tone: 'is-positive',
      count: riskRows.filter((row) => row.targetR >= 0 && row.targetR < 1).length,
    },
    {
      label: '1R – 2R',
      tone: 'is-positive',
      count: riskRows.filter((row) => row.targetR >= 1 && row.targetR < 2).length,
    },
    { label: '2R+', tone: 'is-positive', count: riskRows.filter((row) => row.targetR >= 2).length },
  ];

  const selected = selectedTradeIndex !== null ? priced[selectedTradeIndex] ?? null : null;
  const selectedOutcome = selected ? tradeOutcome(selected.trade) : null;
  const selectedTargetValues = selected?.trade.takeProfits ?? [];
  const selectedTargets = selectedTargetValues.length
    ? selectedTargetValues.map((value) => money(value, false)).join(' · ')
    : '—';
  const selectedTarget = selectedTargetValues.length ? Math.max(...selectedTargetValues) : null;
  const selectedRisk =
    selected &&
    selected.trade.stopLoss != null &&
    selected.trade.stopLoss > 0 &&
    selected.trade.stopLoss < selected.trade.entryPrice
      ? selected.trade.entryPrice - selected.trade.stopLoss
      : null;
  const selectedR =
    selected && selectedRisk && selectedTarget !== null
      ? (selectedTarget - selected.trade.entryPrice) / selectedRisk
      : null;
  const selectedMove = selected ? tradeMovePct(selected.trade) : 0;
  const selectedWhen = selected
    ? [shortDate(selected.trade.date), selected.trade.entryTime, selected.trade.exitTime]
        .filter(Boolean)
        .join(' · ')
    : '';

  return (
    <Modal
      title={target.title}
      subtitle={`${target.kind === 'week' ? 'Week analysis' : 'Month analysis'} · ${target.subtitle}`}
      onClose={onClose}
      size="xl"
      className="analysis-modal"
    >
      <div className="analysis-kpis">
        <Kpi label="Net P&L" value={money(stats.net)} tone={toneClass(stats.net)} />
        <Kpi label="Win rate" value={percent(stats.winRate, 0)} />
        <Kpi label="Profit factor" value={factorLabel(stats)} />
        <Kpi label="Average win" value={money(stats.avgWin, false)} />
        <Kpi label="Average loss" value={money(stats.avgLoss, false)} />
        <Kpi label="Total trades" value={String(stats.count)} />
      </div>

      <div className="analysis-grid">
        <section className="analysis-panel analysis-span-2">
          <header className="analysis-panel-head">
            <h3>Cumulative P&amp;L</h3>
            <span>Click a point or the line to inspect a trade</span>
          </header>
          {priced.length ? (
            <>
              <EquityCurve
                values={cumulative}
                final={final}
                selectedIndex={selectedTradeIndex}
                onSelect={setSelectedTradeIndex}
              />
              {selected && selectedOutcome ? (
                <div
                  key={selected.trade.id}
                  className={`equity-selection ${toneClass(selected.pnl)}`}
                >
                  <div className="equity-selection-head">
                    <span className="eyebrow">
                      Trade {selectedTradeIndex! + 1} of {priced.length}
                    </span>
                    <span className={`outcome-tag ${outcomeClass(selectedOutcome)}`}>
                      {outcomeLabel(selectedOutcome)}
                    </span>
                  </div>
                  <div className="equity-selection-main">
                    <div className="equity-selection-id">
                      <strong className="mono">{selected.trade.symbol}</strong>
                      <span className="equity-selection-when mono">{selectedWhen}</span>
                    </div>
                    <div className="equity-selection-result">
                      <strong className={toneClass(selected.pnl)}>{money(selected.pnl)}</strong>
                      <small className="mono">{selectedR !== null ? `${selectedR.toFixed(2)}R` : '—'}</small>
                    </div>
                  </div>
                  <div className="equity-selection-grid">
                    <div>
                      <span>Entry</span>
                      <strong className="mono">{money(selected.trade.entryPrice, false)}</strong>
                    </div>
                    <div>
                      <span>Stop loss</span>
                      <strong className="mono">
                        {selected.trade.stopLoss != null
                          ? money(selected.trade.stopLoss, false)
                          : '—'}
                      </strong>
                    </div>
                    <div>
                      <span>Take profits</span>
                      <strong className="mono">{selectedTargets}</strong>
                    </div>
                    <div>
                      <span>Move · captured</span>
                      <strong className="mono">
                        {percent(selectedMove, 2)}
                        <em>·</em>
                        {selected.trade.percentage != null
                          ? percent(selected.trade.percentage, 0)
                          : '—'}
                      </strong>
                    </div>
                  </div>
                </div>
              ) : (
                <div className="equity-hint">
                  Click any point or the line to inspect the nearest trade.
                </div>
              )}
              <div className="analysis-chart-foot">
                <span>{priced.length} closed trades</span>
                <span className={toneClass(final)}>Ends at {money(final)}</span>
              </div>
            </>
          ) : (
            <div className="analysis-empty">No trades in this period.</div>
          )}
        </section>

        <section className="analysis-panel">
          <header className="analysis-panel-head">
            <h3>Win / loss</h3>
            <span>Excludes breakeven</span>
          </header>
          <div className="winrate-body">
            <div className="winrate-donut">
              <svg viewBox="0 0 42 42" role="img" aria-label={`${percent(winRate, 0)} win rate`}>
                <circle className="donut-track" cx="21" cy="21" r="15.9155" pathLength={100} />
                <circle
                  className="donut-seg is-win"
                  cx="21"
                  cy="21"
                  r="15.9155"
                  pathLength={100}
                  strokeDasharray={`${winShare} ${100 - winShare}`}
                  transform="rotate(-90 21 21)"
                />
                <circle
                  className="donut-seg is-loss"
                  cx="21"
                  cy="21"
                  r="15.9155"
                  pathLength={100}
                  strokeDasharray={`${lossShare} ${100 - lossShare}`}
                  strokeDashoffset={-winShare}
                  transform="rotate(-90 21 21)"
                />
                <circle
                  className="donut-seg is-neutral"
                  cx="21"
                  cy="21"
                  r="15.9155"
                  pathLength={100}
                  strokeDasharray={`${breakevenShare} ${100 - breakevenShare}`}
                  strokeDashoffset={-(winShare + lossShare)}
                  transform="rotate(-90 21 21)"
                />
              </svg>
              <div className="winrate-center">
                <strong>{percent(winRate, 0)}</strong>
                <span>win rate</span>
              </div>
            </div>
            <ul className="winrate-legend">
              <li>
                <span className="legend-dot is-positive" />
                Wins
                <strong>{stats.wins}</strong>
              </li>
              <li>
                <span className="legend-dot is-negative" />
                Losses
                <strong>{stats.losses}</strong>
              </li>
              <li>
                <span className="legend-dot is-neutral" />
                Breakeven
                <strong>{stats.breakeven}</strong>
              </li>
            </ul>
          </div>
        </section>

        <section className="analysis-panel">
          <header className="analysis-panel-head">
            <h3>Day by day</h3>
            <span>Net P&amp;L per session</span>
          </header>
          {daily.length ? (
            <div className="daily-bars" role="img" aria-label="Daily net profit and loss">
              {daily.map((day, index) => {
                const height = Math.max(2, (Math.abs(day.net) / maxDayAbs) * 50);
                const showLabel = daily.length <= 12 || index % 2 === 0;
                return (
                  <div
                    key={day.date}
                    className="daily-bar-col"
                    title={`${shortDate(day.date)} · ${money(day.net)} · ${day.count} trade${
                      day.count === 1 ? '' : 's'
                    }`}
                  >
                    <div className="daily-bar-plot">
                      <span
                        className={`daily-bar ${toneClass(day.net)}`}
                        style={{
                          height: `${height}%`,
                          ...(day.net >= 0 ? { bottom: '50%' } : { top: '50%' }),
                        }}
                      />
                    </div>
                    <span className="daily-bar-date">{showLabel ? shortDate(day.date) : ''}</span>
                  </div>
                );
              })}
            </div>
          ) : (
            <div className="analysis-empty">No sessions to chart.</div>
          )}
          <div className="analysis-chart-foot">
            <span>{greenDays} green days</span>
            <span>{redDays} red days</span>
          </div>
        </section>

        <section className="analysis-panel analysis-span-2">
          <header className="analysis-panel-head">
            <h3>Risk / reward</h3>
            <span>
              {riskRows.length
                ? `${riskRows.length} trade${riskRows.length === 1 ? '' : 's'} with stops and targets`
                : 'Needs stops and targets'}
            </span>
          </header>
          {riskRows.length ? (
            <>
              <div className="risk-stats">
                <div className="risk-stat">
                  <span>Avg planned R</span>
                  <strong>{rLabel(avgPlannedR)}</strong>
                </div>
                <div className="risk-stat">
                  <span>Avg target R</span>
                  <strong className={avgTargetR !== null ? toneClass(avgTargetR) : ''}>
                    {rLabel(avgTargetR)}
                  </strong>
                </div>
                <div className="risk-stat">
                  <span>1R+ rate</span>
                  <strong>{percent(oneRRate, 0)}</strong>
                </div>
                <div className="risk-stat">
                  <span>Avg captured</span>
                  <strong>{avgCapture !== null ? percent(avgCapture, 0) : '—'}</strong>
                </div>
              </div>
              <div className="risk-buckets">
                <span className="risk-buckets-title">Target R distribution</span>
                {riskBuckets.map((bucket) => (
                  <div key={bucket.label} className="risk-bucket">
                    <span className="risk-bucket-label">{bucket.label}</span>
                    <div className="risk-bucket-track">
                      <span
                        className={bucket.tone}
                        style={{ width: `${(bucket.count / Math.max(riskRows.length, 1)) * 100}%` }}
                      />
                    </div>
                    <span className="risk-bucket-count">{bucket.count}</span>
                  </div>
                ))}
              </div>
            </>
          ) : (
            <div className="analysis-empty">Add a stop loss and take profit to unlock R-multiple analysis.</div>
          )}
        </section>

        <section className="analysis-panel analysis-span-2">
          <header className="analysis-panel-head">
            <h3>Symbol breakdown</h3>
            <span>Trade count, win rate and net by ticker</span>
          </header>
          {symbolRows.length ? (
            <div className="symbol-list">
              {symbolRows.map((row) => (
                <div key={row.symbol} className="symbol-row">
                  <div className="symbol-main">
                    <strong className="symbol-ticker mono">{row.symbol}</strong>
                    <span className="symbol-dates" title={row.dates.map(shortDate).join(', ')}>
                      {row.dates.map(shortDate).join(' · ')}
                    </span>
                  </div>
                  <span className="symbol-count" title={`${row.count} trade${row.count === 1 ? '' : 's'}`}>
                    {row.count}×
                  </span>
                  <div className="symbol-track" title={`${row.count} of ${stats.count} trade${stats.count === 1 ? '' : 's'}`}>
                    <span
                      className={toneClass(row.net)}
                      style={{ width: `${(row.count / maxSymbolCount) * 100}%` }}
                    />
                  </div>
                  <span className="symbol-win">{percent(row.winRate, 0)}</span>
                  <strong className={`symbol-net ${toneClass(row.net)}`}>{money(row.net)}</strong>
                </div>
              ))}
            </div>
          ) : (
            <div className="analysis-empty">No symbols traded.</div>
          )}
        </section>
      </div>

      <div className="stat-grid stat-grid-four analysis-facts">
        <div className="stat">
          <span className="stat-label">Best day</span>
          <strong className={bestDay ? toneClass(bestDay.net) : ''}>
            {bestDay ? `${money(bestDay.net)} · ${shortDate(bestDay.date)}` : '—'}
          </strong>
        </div>
        <div className="stat">
          <span className="stat-label">Worst day</span>
          <strong className={worstDay ? toneClass(worstDay.net) : ''}>
            {worstDay ? `${money(worstDay.net)} · ${shortDate(worstDay.date)}` : '—'}
          </strong>
        </div>
        <div className="stat">
          <span className="stat-label">Best trade</span>
          <strong className={bestTrade ? toneClass(bestTrade.pnl) : ''}>
            {bestTrade ? `${bestTrade.trade.symbol} · ${money(bestTrade.pnl)}` : '—'}
          </strong>
        </div>
        <div className="stat">
          <span className="stat-label">Worst trade</span>
          <strong className={worstTrade ? toneClass(worstTrade.pnl) : ''}>
            {worstTrade ? `${worstTrade.trade.symbol} · ${money(worstTrade.pnl)}` : '—'}
          </strong>
        </div>
        <div className="stat">
          <span className="stat-label">Green days</span>
          <strong>{greenDays}</strong>
        </div>
        <div className="stat">
          <span className="stat-label">Red days</span>
          <strong>{redDays}</strong>
        </div>
        <div className="stat">
          <span className="stat-label">Expectancy</span>
          <strong className={toneClass(expectancy)}>{money(expectancy)}</strong>
        </div>
        <div className="stat">
          <span className="stat-label">Max drawdown</span>
          <strong className={maxDrawdown < -0.004 ? 'is-negative' : 'is-neutral'}>{money(maxDrawdown)}</strong>
        </div>
      </div>
    </Modal>
  );
}
