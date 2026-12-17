/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useMemo, useState } from 'react';
import { Download } from 'lucide-react';
import {
  ANALYSIS_RANGES,
  analyzeTrades,
  type AnalysisKpi,
  type AnalysisModel,
  type AnalysisRange,
  type BucketRow,
} from '../services/allTimeAnalysis';
import { compactMoney, money, percent } from '../services/format';
import { analysisPdfFileName, buildAnalysisPdf } from '../services/pdf/analysisPdf';
import { loadPdfLogo } from '../services/pdf/pdfImages';
import { useVault } from '../store';

function niceStep(raw: number): number {
  if (!Number.isFinite(raw) || raw <= 0) return 1;
  const power = Math.pow(10, Math.floor(Math.log10(raw)));
  const fraction = raw / power;
  const nice = fraction <= 1 ? 1 : fraction <= 2 ? 2 : fraction <= 2.5 ? 2.5 : fraction <= 5 ? 5 : 10;
  return nice * power;
}

function axisLabel(value: number): string {
  const abs = Math.abs(value);
  const base = abs >= 1000 ? compactMoney(abs, false) : money(abs, false, 0);
  return value < -0.004 ? `-${base}` : base;
}

function toneText(tone: number | string): string {
  return tone === 'pos' ? 'is-positive' : tone === 'neg' ? 'is-negative' : '';
}

function EdgeChip({ label }: { label: string }) {
  const tone = label.startsWith('Edge: positive') ? 'pos' : label.startsWith('Edge: negative') ? 'neg' : 'neutral';
  return <span className={`an-edge an-edge-${tone}`}>{label}</span>;
}

function KpiCell({ kpi }: { kpi: AnalysisKpi }) {
  return (
    <div className="an-kpi">
      <span className="eyebrow">{kpi.label}</span>
      <strong className={`an-kpi-value mono ${toneText(kpi.tone)}`}>{kpi.value}</strong>
      <span className="an-kpi-sub">{kpi.sub}</span>
    </div>
  );
}

function EquityChart({ model }: { model: AnalysisModel }) {
  if (!model.count) {
    return (
      <div className="an-chart-empty">
        No trades in this period yet. Record a trade in the Trading Journal to draw the curve.
      </div>
    );
  }
  const W = 760;
  const H = 268;
  const padL = 54;
  const padR = 16;
  const eqTop = 16;
  const eqBottom = 170;
  const ddTop = 212;
  const ddBottom = 252;
  const n = model.count;
  const values = model.equity.map((point) => point.value);
  const min = Math.min(0, ...values);
  const max = Math.max(0, ...values);
  const span = Math.max(max - min, 0.01);
  const xAt = (index: number) => padL + (index / n) * (W - padL - padR);
  const yAt = (value: number) => eqBottom - ((value - min) / span) * (eqBottom - eqTop);
  const zeroY = yAt(0);
  const positive = model.equityEnd >= -0.004;
  const linePath = model.equity
    .map((point, index) => `${index === 0 ? 'M' : 'L'} ${xAt(index).toFixed(2)} ${yAt(point.value).toFixed(2)}`)
    .join(' ');
  const areaPath = `M ${xAt(0).toFixed(2)} ${zeroY.toFixed(2)} ${linePath.replace(/^M/, 'L')} L ${xAt(n).toFixed(2)} ${zeroY.toFixed(2)} Z`;
  const endPoint = { x: xAt(n), y: yAt(model.equityEnd) };

  const ticks: number[] = [];
  const step = niceStep(span / 4);
  for (let k = Math.ceil(min / step); k * step <= max + step * 0.01; k += 1) ticks.push(k * step);

  const ddMin = model.maxDrawdown < -0.004 ? model.maxDrawdown : 0;
  const ddY = (value: number) => (ddMin === 0 ? ddTop : ddTop + (value / ddMin) * (ddBottom - ddTop));
  const ddPath =
    ddMin === 0
      ? `M ${xAt(0).toFixed(2)} ${ddTop} L ${xAt(n).toFixed(2)} ${ddTop}`
      : `M ${xAt(0).toFixed(2)} ${ddTop} ${model.equity
          .map((point, index) => `L ${xAt(index).toFixed(2)} ${ddY(point.drawdown).toFixed(2)}`)
          .join(' ')} L ${xAt(n).toFixed(2)} ${ddTop} Z`;

  return (
    <svg
      className={`an-svg ${positive ? 'is-pos' : 'is-neg'}`}
      viewBox={`0 0 ${W} ${H}`}
      role="img"
      aria-label={`Equity curve ending at ${money(model.equityEnd)} with maximum drawdown ${money(model.maxDrawdown)}.`}
    >
      <defs>
        <linearGradient id="an-eq-fill" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="currentColor" stopOpacity="0.24" />
          <stop offset="100%" stopColor="currentColor" stopOpacity="0.02" />
        </linearGradient>
      </defs>

      {ticks.map((tick) => {
        const tickY = yAt(tick);
        const isZero = Math.abs(tick) < step * 0.01;
        return (
          <g key={tick}>
            <line
              x1={padL}
              x2={W - padR}
              y1={tickY}
              y2={tickY}
              className={isZero ? 'an-gridzero' : 'an-gridline'}
            />
            <text x={padL - 8} y={tickY + 3.5} textAnchor="end" className="an-svg-label mono">
              {axisLabel(tick)}
            </text>
          </g>
        );
      })}

      <path d={areaPath} fill="url(#an-eq-fill)" />
      <path d={linePath} fill="none" stroke="currentColor" strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
      <circle cx={endPoint.x} cy={endPoint.y} r="4" fill="currentColor" stroke="var(--panel)" strokeWidth="2" />

      {model.monthTicks.map((tick) => (
        <text
          key={`${tick.point}-${tick.label}`}
          x={xAt(Math.min(n, tick.point))}
          y={eqBottom + 17}
          textAnchor="middle"
          className="an-svg-label"
        >
          {tick.label}
        </text>
      ))}

      <text x={padL} y={ddTop - 7} className="an-svg-eyebrow">
        DRAWDOWN
      </text>
      <text x={W - padR} y={ddTop - 7} textAnchor="end" className="an-svg-ddval mono">
        {ddMin === 0 ? 'None' : money(model.maxDrawdown)}
      </text>
      {ddMin === 0 ? (
        <line x1={padL} x2={W - padR} y1={ddTop} y2={ddTop} className="an-dd-flat" />
      ) : (
        <path d={ddPath} className="an-dd-area" />
      )}
    </svg>
  );
}

function OutcomeMix({ model }: { model: AnalysisModel }) {
  const radius = 52;
  const circumference = 2 * Math.PI * radius;
  const donut = model.donut;
  const segments = [
    { pct: donut.winPct, className: 'an-donut-win' },
    { pct: donut.lossPct, className: 'an-donut-loss' },
    { pct: donut.bePct, className: 'an-donut-be' },
  ];
  let offset = 0;
  return (
    <div className="an-mix">
      <div className="an-donut" role="img" aria-label={`Win rate ${Math.round(donut.winRate)} percent.`}>
        <svg viewBox="0 0 132 132" aria-hidden="true">
          <circle cx="66" cy="66" r={radius} className="an-donut-track" />
          {donut.total > 0
            ? segments.map((segment) => {
                if (segment.pct <= 0.01) return null;
                const length = (segment.pct / 100) * circumference;
                const dash = `${Math.max(0, length - 1.5)} ${circumference - Math.max(0, length - 1.5)}`;
                const dashOffset = -((offset / 100) * circumference);
                offset += segment.pct;
                return (
                  <circle
                    key={segment.className}
                    cx="66"
                    cy="66"
                    r={radius}
                    className={`an-donut-seg ${segment.className}`}
                    strokeDasharray={dash}
                    strokeDashoffset={dashOffset}
                  />
                );
              })
            : null}
        </svg>
        <div className="an-donut-center">
          <strong className="mono">{Math.round(donut.winRate)}%</strong>
          <span className="eyebrow">Win rate</span>
        </div>
      </div>
      <ul className="an-mix-legend">
        <li>
          <span className="an-dot an-donut-win-bg" />
          <span>Wins</span>
          <strong className="mono">{donut.wins}</strong>
        </li>
        <li>
          <span className="an-dot an-donut-loss-bg" />
          <span>Losses</span>
          <strong className="mono">{donut.losses}</strong>
        </li>
        <li>
          <span className="an-dot an-donut-be-bg" />
          <span>Breakeven</span>
          <strong className="mono">{donut.breakeven}</strong>
        </li>
      </ul>
    </div>
  );
}

function MonthBars({ model }: { model: AnalysisModel }) {
  if (!model.monthly.months.length) {
    return <div className="an-chart-empty">No monthly data in this period yet.</div>;
  }
  return (
    <div className="an-months" role="list" aria-label="Net P&amp;L per month">
      {model.monthly.months.map((month) => {
        const valueTone = month.net < -0.004 ? 'is-neg' : month.best ? 'is-best' : 'is-pos';
        const barClass = month.net < -0.004 ? 'is-neg' : month.best ? 'is-best' : 'is-pos';
        return (
          <div
            className="an-month"
            key={month.key}
            role="listitem"
            title={`${month.label}: ${money(month.net)} · ${month.count} trade${month.count === 1 ? '' : 's'}`}
          >
            <div className="an-month-plot">
              {month.net !== 0 ? (
                <span className={`an-month-val mono ${valueTone}`}>{money(month.net, true, 0)}</span>
              ) : null}
              <span
                className={`an-month-bar ${barClass}`}
                style={{ height: month.net !== 0 ? `${Math.max(3, month.heightPct * 0.8)}%` : '0%' }}
              />
            </div>
            <span className="an-month-label">{month.label}</span>
          </div>
        );
      })}
    </div>
  );
}

function BucketPanel({
  title,
  subtitle,
  rows,
  note,
}: {
  title: string;
  subtitle: string;
  rows: BucketRow[];
  note: string;
}) {
  return (
    <>
      <div className="an-chart-head">
        <div>
          <h3>{title}</h3>
          <p>{subtitle}</p>
        </div>
      </div>
      <div className="an-buckets">
        {rows.map((row) => (
          <div className="an-bucket-row" key={row.label} title={`${row.label}: ${money(row.net)} · ${row.count} trade${row.count === 1 ? '' : 's'}`}>
            <span className="an-bucket-label">{row.label}</span>
            <span className="an-track">
              <span
                className={`an-fill an-fill-${row.tone}`}
                style={{ width: `${row.count ? Math.max(3, row.barPct) : 0}%` }}
              />
            </span>
            <span className={`an-bucket-val mono an-text-${row.tone}`}>
              {row.count ? money(row.net, true, 0) : '—'}
            </span>
          </div>
        ))}
      </div>
      <p className="an-note">{note}</p>
    </>
  );
}

function StreakPanel({ model }: { model: AnalysisModel }) {
  const outcomes = model.streaks.outcomes;
  const tiles: Array<{ label: string; value: string; tone: string }> = [
    { label: 'Best win streak', value: String(model.streaks.bestWin), tone: 'is-pos' },
    { label: 'Worst loss streak', value: String(model.streaks.worstLoss), tone: 'is-neg' },
    { label: 'Current streak', value: model.streaks.currentLabel, tone: toneText(model.streaks.currentTone) },
    { label: 'Avg win streak', value: model.streaks.avgWin, tone: '' },
  ];
  return (
    <>
      <div className="an-chart-head">
        <div>
          <h3>Streaks &amp; rhythm</h3>
          <p>Last 20 trades, oldest to newest</p>
        </div>
      </div>
      <div className="an-dots" aria-label={`Last ${outcomes.length} trade results`}>
        {outcomes.map((outcome, index) => (
          <span
            key={index}
            className={`an-dot-sq is-${outcome}${index === outcomes.length - 1 ? ' is-last' : ''}`}
            title={`Trade ${index + 1}: ${outcome === 'win' ? 'Win' : outcome === 'loss' ? 'Loss' : 'Breakeven'}`}
          />
        ))}
      </div>
      <div className="an-stat-grid">
        {tiles.map((tile) => (
          <div className="an-stat" key={tile.label}>
            <span className="eyebrow">{tile.label}</span>
            <strong className={`mono ${tile.tone}`}>{tile.value}</strong>
          </div>
        ))}
      </div>
    </>
  );
}

function RMultiplePanel({ model }: { model: AnalysisModel }) {
  return (
    <>
      <div className="an-chart-head">
        <div>
          <h3>R-multiple distribution</h3>
          <p>Result measured in units of risk</p>
        </div>
      </div>
      <div className="an-r-bars">
        {model.rMultiple.buckets.map((bucket) => (
          <div className="an-r-col" key={bucket.label}>
            <span className="an-r-count mono">{bucket.count > 0 ? bucket.count : ''}</span>
            <span className="an-r-track">
              <span
                className={`an-r-bar an-fill-${bucket.tone}`}
                style={{ height: bucket.count > 0 ? `${Math.max(4, bucket.barPct * 0.9)}%` : '0%' }}
              />
            </span>
            <span className="an-r-label mono">{bucket.label}</span>
          </div>
        ))}
      </div>
      <p className="an-note">{model.rMultiple.note}</p>
    </>
  );
}

function Leaderboard({ model }: { model: AnalysisModel }) {
  if (!model.leaders.length) {
    return <div className="an-chart-empty">No symbols traded in this period.</div>;
  }
  return (
    <div className="an-leaders">
      <div className="an-leader-head">
        <span className="eyebrow">Symbol</span>
        <span className="eyebrow">Share of trades</span>
        <span className="eyebrow">Trades</span>
        <span className="eyebrow">Win</span>
        <span className="eyebrow an-right">Net</span>
      </div>
      {model.leaders.map((leader) => (
        <div className="an-leader-row" key={leader.symbol}>
          <strong className="mono">{leader.symbol}</strong>
          <span className="an-track">
            <span
              className={`an-fill ${leader.positive ? 'an-fill-green' : 'an-fill-red'}`}
              style={{ width: `${Math.max(4, leader.barPct)}%` }}
            />
          </span>
          <span className="mono">{leader.count}</span>
          <span className="mono">{Math.round(leader.winRate)}%</span>
          <strong className={`mono an-right ${leader.positive ? 'is-positive' : 'is-negative'}`}>
            {money(leader.net, true, 0)}
          </strong>
        </div>
      ))}
      {model.totalSymbols > model.leaders.length ? (
        <p className="an-note">
          Top {model.leaders.length} of {model.totalSymbols} symbols traded in this period.
        </p>
      ) : null}
    </div>
  );
}

export function AllTimeAnalysisView() {
  const { journal, actions, mode } = useVault();
  const [range, setRange] = useState<AnalysisRange>('all');
  const [pdfBusy, setPdfBusy] = useState(false);

  const model = useMemo(
    () => analyzeTrades(journal.trades, range, new Date()),
    [journal.trades, range],
  );

  const exportPdf = async () => {
    if (pdfBusy) return;
    setPdfBusy(true);
    try {
      const logo = await loadPdfLogo();
      const bytes = buildAnalysisPdf(model, logo);
      const result = await actions.savePdf(analysisPdfFileName(model), bytes);
      if (!result) return;
      if (result.saved) {
        actions.notify(
          mode === 'preview'
            ? `Analysis PDF downloaded (${model.rangeTitle}).`
            : `Saved to ${result.path ?? 'the selected folder'}.`,
          'success',
        );
      } else if (!result.canceled) {
        actions.notify('The PDF was not saved.', 'error');
      }
    } finally {
      setPdfBusy(false);
    }
  };

  const endTone = model.equityEnd >= -0.004 ? 'is-positive' : 'is-negative';

  return (
    <div className="page analysis-page">
      <div className="page-head">
        <div>
          <span className="eyebrow">Lifetime performance</span>
          <h1>All-Time Analysis</h1>
          <p>
            Every trade you have ever recorded, distilled into edge, risk, rhythm and where your
            money is made.
          </p>
        </div>
        <div className="page-head-actions">
          <button
            type="button"
            className="btn btn-secondary"
            onClick={() => void exportPdf()}
            disabled={pdfBusy}
            title={`Export the ${model.rangeTitle} analysis as a PDF`}
          >
            <Download size={14} />
            {pdfBusy ? 'Building PDF…' : 'Export PDF'}
          </button>
        </div>
      </div>

      <div className="an-toolbar">
        <div className="an-ranges" role="tablist" aria-label="Analysis range">
          {ANALYSIS_RANGES.map((entry) => (
            <button
              key={entry.id}
              type="button"
              role="tab"
              aria-selected={range === entry.id}
              className={`an-range${range === entry.id ? ' is-active' : ''}`}
              onClick={() => setRange(entry.id)}
            >
              {entry.label}
            </button>
          ))}
        </div>
      </div>

      <section className="card an-showing">
        <div className="an-showing-copy">
          <span className="eyebrow">Showing</span>
          <strong>{model.showing}</strong>
        </div>
        <EdgeChip label={model.edgeLabel} />
      </section>

      <section className="card an-kpis" aria-label="Key numbers">
        {model.kpis.map((kpi) => (
          <KpiCell kpi={kpi} key={kpi.label} />
        ))}
      </section>

      <div className="an-grid an-grid-equity">
        <section className="card an-card">
          <div className="an-chart-head">
            <div>
              <h3>Equity curve</h3>
              <p>Cumulative net P&amp;L with drawdown beneath</p>
            </div>
            <strong className={`an-head-value mono ${endTone}`}>Ends at {money(model.equityEnd)}</strong>
          </div>
          <EquityChart model={model} />
        </section>
        <section className="card an-card">
          <div className="an-chart-head">
            <div>
              <h3>Outcome mix</h3>
              <p>{range === 'all' ? 'Every trade, all time' : `Every trade · ${model.rangeTitle}`}</p>
            </div>
          </div>
          <OutcomeMix model={model} />
        </section>
      </div>

      <section className="card an-card">
        <div className="an-chart-head">
          <div>
            <h3>Month by month</h3>
            <p>{model.monthly.subtitle}</p>
          </div>
          <span className="an-best-chip">{model.monthly.bestLabel}</span>
        </div>
        <MonthBars model={model} />
      </section>

      <div className="an-grid an-grid-even">
        <section className="card an-card">
          <BucketPanel
            title="Day of week"
            subtitle="Net P&L and win rate"
            rows={model.weekdays.rows}
            note={model.weekdays.note}
          />
        </section>
        <section className="card an-card">
          <BucketPanel
            title="Time of day"
            subtitle="When your edge shows up"
            rows={model.timeOfDay.rows}
            note={model.timeOfDay.note}
          />
        </section>
      </div>

      <div className="an-grid an-grid-ratio">
        <section className="card an-card">
          <StreakPanel model={model} />
        </section>
        <section className="card an-card">
          <RMultiplePanel model={model} />
        </section>
      </div>

      <section className="card an-card">
        <div className="an-chart-head">
          <div>
            <h3>Symbol leaderboard</h3>
            <p>Where the profit comes from</p>
          </div>
        </div>
        <Leaderboard model={model} />
      </section>

      <div className="an-insights">
        {model.insights.map((insight) => (
          <article className={`card an-insight an-insight-${insight.tone}`} key={insight.tag}>
            <span className="eyebrow">{insight.tag}</span>
            <h3>{insight.title}</h3>
            <p>{insight.body}</p>
          </article>
        ))}
      </div>

      <footer className="an-foot">
        <span>From your journal · All-Time Analysis · {percent(model.donut.winRate, 0)} win rate</span>
        <span>Made by AS Works</span>
      </footer>
    </div>
  );
}
