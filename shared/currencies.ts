/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
export interface CurrencyOption {
  code: string;
  name: string;
  symbol: string;
}

/** Display currencies, with the symbol the journal uses in front of amounts. */
export const CURRENCIES: CurrencyOption[] = [
  { code: 'USD', name: 'US Dollar', symbol: '$' },
  { code: 'EUR', name: 'Euro', symbol: '€' },
  { code: 'GBP', name: 'British Pound', symbol: '£' },
  { code: 'CHF', name: 'Swiss Franc', symbol: 'CHF ' },
  { code: 'JPY', name: 'Japanese Yen', symbol: '¥' },
  { code: 'CNY', name: 'Chinese Yuan', symbol: '¥' },
  { code: 'CAD', name: 'Canadian Dollar', symbol: 'C$' },
  { code: 'AUD', name: 'Australian Dollar', symbol: 'A$' },
  { code: 'NZD', name: 'New Zealand Dollar', symbol: 'NZ$' },
  { code: 'HKD', name: 'Hong Kong Dollar', symbol: 'HK$' },
  { code: 'SGD', name: 'Singapore Dollar', symbol: 'S$' },
  { code: 'INR', name: 'Indian Rupee', symbol: '₹' },
  { code: 'KRW', name: 'South Korean Won', symbol: '₩' },
  { code: 'TWD', name: 'New Taiwan Dollar', symbol: 'NT$' },
  { code: 'SEK', name: 'Swedish Krona', symbol: 'kr ' },
  { code: 'NOK', name: 'Norwegian Krone', symbol: 'kr ' },
  { code: 'DKK', name: 'Danish Krone', symbol: 'kr ' },
  { code: 'ISK', name: 'Icelandic Króna', symbol: 'kr ' },
  { code: 'PLN', name: 'Polish Zloty', symbol: 'zł ' },
  { code: 'CZK', name: 'Czech Koruna', symbol: 'Kč ' },
  { code: 'HUF', name: 'Hungarian Forint', symbol: 'Ft ' },
  { code: 'RON', name: 'Romanian Leu', symbol: 'lei ' },
  { code: 'BGN', name: 'Bulgarian Lev', symbol: 'лв ' },
  { code: 'TRY', name: 'Turkish Lira', symbol: '₺' },
  { code: 'ILS', name: 'Israeli New Shekel', symbol: '₪' },
  { code: 'AED', name: 'UAE Dirham', symbol: '\u062F.\u0625' },
  { code: 'SAR', name: 'Saudi Riyal', symbol: '\u0631.\u0633' },
  { code: 'QAR', name: 'Qatari Riyal', symbol: '\u0631.\u0642' },
  { code: 'KWD', name: 'Kuwaiti Dinar', symbol: '\u062F.\u0643' },
  { code: 'BHD', name: 'Bahraini Dinar', symbol: '\u062F.\u0628' },
  { code: 'OMR', name: 'Omani Rial', symbol: '\u0631.\u0639.' },
  { code: 'JOD', name: 'Jordanian Dinar', symbol: '\u062F.\u0623' },
  { code: 'EGP', name: 'Egyptian Pound', symbol: 'E£' },
  { code: 'ZAR', name: 'South African Rand', symbol: 'R ' },
  { code: 'NGN', name: 'Nigerian Naira', symbol: '₦' },
  { code: 'KES', name: 'Kenyan Shilling', symbol: 'KSh ' },
  { code: 'BRL', name: 'Brazilian Real', symbol: 'R$' },
  { code: 'MXN', name: 'Mexican Peso', symbol: 'MX$' },
  { code: 'ARS', name: 'Argentine Peso', symbol: 'AR$' },
  { code: 'CLP', name: 'Chilean Peso', symbol: 'CLP$' },
  { code: 'COP', name: 'Colombian Peso', symbol: 'COL$' },
  { code: 'PEN', name: 'Peruvian Sol', symbol: 'S/' },
  { code: 'RUB', name: 'Russian Ruble', symbol: '₽' },
  { code: 'UAH', name: 'Ukrainian Hryvnia', symbol: '₴' },
  { code: 'IDR', name: 'Indonesian Rupiah', symbol: 'Rp ' },
  { code: 'MYR', name: 'Malaysian Ringgit', symbol: 'RM ' },
  { code: 'PHP', name: 'Philippine Peso', symbol: '₱' },
  { code: 'THB', name: 'Thai Baht', symbol: '฿' },
  { code: 'VND', name: 'Vietnamese Dong', symbol: '₫' },
  { code: 'PKR', name: 'Pakistani Rupee', symbol: '₨' },
  { code: 'BDT', name: 'Bangladeshi Taka', symbol: '৳' },
];

const BY_CODE = new Map(CURRENCIES.map((currency) => [currency.code, currency]));
const CODES = new Set(CURRENCIES.map((currency) => currency.code));
export const DEFAULT_CURRENCY = 'USD';

export function isCurrencyCode(value: unknown): value is string {
  return typeof value === 'string' && CODES.has(value.toUpperCase());
}

export function currencyFor(code: string | null | undefined): CurrencyOption {
  const clean = typeof code === 'string' ? code.toUpperCase() : '';
  return BY_CODE.get(clean) ?? BY_CODE.get(DEFAULT_CURRENCY)!;
}

export function searchCurrencies(query: string): CurrencyOption[] {
  const needle = query.trim().toLowerCase();
  if (!needle) return CURRENCIES;
  return CURRENCIES.filter(
    (currency) =>
      currency.code.toLowerCase().includes(needle) ||
      currency.name.toLowerCase().includes(needle) ||
      currency.symbol.trim().toLowerCase().includes(needle),
  );
}
