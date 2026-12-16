/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */

/**
 * Planned risk/reward is stored as a canonical `risk:reward` string, because
 * traders think in ratios ("1:2", "1:1.5", "30:1") rather than in one number.
 * The parser is deliberately forgiving: `1:2`, `1 / 2`, `1 to 2`, `1x2` and a
 * bare `2` (meaning 1:2) all normalize to the same canonical text.
 */
export const RR_MAX_PART = 1000;

function cleanPart(value: number): string | null {
  if (!Number.isFinite(value) || value <= 0 || value > RR_MAX_PART) return null;
  const fixed = value.toFixed(2).replace(/0+$/, '').replace(/\.$/, '');
  return fixed || null;
}

export function formatRr(risk: number, reward: number): string | null {
  const left = cleanPart(risk);
  const right = cleanPart(reward);
  if (!left || !right) return null;
  return `${left}:${right}`;
}

export interface TradeRrInput {
  entry: number;
  stop: number;
  /** Scale-out targets, highest one used as the planned reward. */
  targets?: number[];
}

/**
 * The planned ratio for a long trade, normalized to `1:R`.
 *
 * Risk is entry minus stop; reward is the highest take profit above entry.
 * The exit price is deliberately not a fallback: take profits are the planned
 * exits, while the actual exit belongs to the trade result. Shares cancel out
 * of a ratio, so the result is the same for one share or a thousand. A trade
 * without a valid stop or an above-entry take profit returns null rather than
 * a guessed 1:1.
 */
export function calculateRr({ entry, stop, targets = [] }: TradeRrInput): string | null {
  if (
    !Number.isFinite(entry) ||
    !Number.isFinite(stop) ||
    entry <= 0 ||
    stop <= 0 ||
    stop >= entry
  ) {
    return null;
  }

  const risk = entry - stop;
  const target = targets
    .filter((value) => Number.isFinite(value) && value > entry)
    .reduce<number | null>((highest, value) => (highest === null || value > highest ? value : highest), null);
  if (target === null) return null;

  const reward = target - entry;
  return formatRr(1, Math.round((reward / risk) * 100) / 100);
}

export interface RrParseResult {
  /** Canonical ratio, or undefined when the field was left empty. */
  rr?: string;
  error?: string;
}

export function parseRr(input: string): RrParseResult {
  const text = input.trim();
  if (!text) return { rr: undefined };

  const cleaned = text
    .toLowerCase()
    .replace(/\s+/g, '')
    .replace(/×/g, ':')
    .replace(/x/g, ':')
    .replace(/to/g, ':')
    .replace(/\/|-/g, ':')
    .replace(/rr|r$/g, '');

  const ratio = /^(\d+(?:\.\d+)?):(\d+(?:\.\d+)?)$/.exec(cleaned);
  if (ratio) {
    const rr = formatRr(Number(ratio[1]), Number(ratio[2]));
    return rr ? { rr } : { error: 'RR must be two numbers above zero, like 1:2.' };
  }

  if (/^\d+(?:\.\d+)?$/.test(cleaned)) {
    const rr = formatRr(1, Number(cleaned));
    return rr ? { rr } : { error: 'RR must be a positive number, like 1:2.' };
  }

  return { error: 'Use a ratio like 1:1, 1:1.5, 1:2 or 30:1.' };
}

/** Re-normalizes a stored value so older or hand-edited journals stay tidy. */
export function normalizeRr(input: unknown): string | undefined {
  if (typeof input !== 'string') return undefined;
  return parseRr(input).rr;
}
