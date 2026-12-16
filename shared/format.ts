/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { currencyFor } from './currencies';

/**
 * One money formatter for every surface (console, journal, metrics, imports).
 * The display currency is the account currency the user picks in Settings; it
 * does not convert amounts, it only labels them in the chosen currency.
 */
export function formatMoney(
  value: number,
  currencyCode: string,
  signed = true,
  decimals = 2,
): string {
  const safe = Number.isFinite(value) ? value : 0;
  const symbol = currencyFor(currencyCode).symbol;
  const absolute = Math.abs(safe).toLocaleString('en-US', {
    minimumFractionDigits: decimals,
    maximumFractionDigits: decimals,
  });
  if (!signed) return `${symbol}${absolute}`;
  if (Math.abs(safe) < 0.005) return `${symbol}${absolute}`;
  return `${safe > 0 ? '+' : '-'}${symbol}${absolute}`;
}
