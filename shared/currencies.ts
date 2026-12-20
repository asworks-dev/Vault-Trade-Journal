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

/**
 * Display currencies (ISO 4217, sorted by code), with the symbol the journal
 * puts in front of amounts. Alphabetic symbols carry a trailing space.
 */
export const CURRENCIES: CurrencyOption[] = [
  { code: 'AED', name: 'UAE Dirham', symbol: 'د.إ ' },
  { code: 'AFN', name: 'Afghan Afghani', symbol: '؋ ' },
  { code: 'ALL', name: 'Albanian Lek', symbol: 'L ' },
  { code: 'AMD', name: 'Armenian Dram', symbol: '֏ ' },
  { code: 'ANG', name: 'Netherlands Antillean Guilder', symbol: 'ƒ ' },
  { code: 'AOA', name: 'Angolan Kwanza', symbol: 'Kz ' },
  { code: 'ARS', name: 'Argentine Peso', symbol: 'AR$' },
  { code: 'AUD', name: 'Australian Dollar', symbol: 'A$' },
  { code: 'AWG', name: 'Aruban Florin', symbol: 'Afl. ' },
  { code: 'AZN', name: 'Azerbaijani Manat', symbol: '₼ ' },
  { code: 'BAM', name: 'Bosnia-Herzegovina Convertible Mark', symbol: 'KM ' },
  { code: 'BBD', name: 'Barbadian Dollar', symbol: 'Bds$' },
  { code: 'BDT', name: 'Bangladeshi Taka', symbol: '৳' },
  { code: 'BGN', name: 'Bulgarian Lev', symbol: 'лв ' },
  { code: 'BHD', name: 'Bahraini Dinar', symbol: 'د.ب ' },
  { code: 'BIF', name: 'Burundian Franc', symbol: 'FBu ' },
  { code: 'BMD', name: 'Bermudian Dollar', symbol: 'BD$' },
  { code: 'BND', name: 'Brunei Dollar', symbol: 'B$' },
  { code: 'BOB', name: 'Bolivian Boliviano', symbol: 'Bs ' },
  { code: 'BRL', name: 'Brazilian Real', symbol: 'R$' },
  { code: 'BSD', name: 'Bahamian Dollar', symbol: 'B$' },
  { code: 'BTN', name: 'Bhutanese Ngultrum', symbol: 'Nu. ' },
  { code: 'BWP', name: 'Botswana Pula', symbol: 'P ' },
  { code: 'BYN', name: 'Belarusian Ruble', symbol: 'Br ' },
  { code: 'BZD', name: 'Belize Dollar', symbol: 'BZ$' },
  { code: 'CAD', name: 'Canadian Dollar', symbol: 'C$' },
  { code: 'CDF', name: 'Congolese Franc', symbol: 'FC ' },
  { code: 'CHF', name: 'Swiss Franc', symbol: 'CHF ' },
  { code: 'CLP', name: 'Chilean Peso', symbol: 'CLP$' },
  { code: 'CNY', name: 'Chinese Yuan', symbol: 'CN¥' },
  { code: 'COP', name: 'Colombian Peso', symbol: 'COL$' },
  { code: 'CRC', name: 'Costa Rican Colón', symbol: '₡ ' },
  { code: 'CUP', name: 'Cuban Peso', symbol: 'CUP$' },
  { code: 'CVE', name: 'Cape Verdean Escudo', symbol: 'Esc ' },
  { code: 'CZK', name: 'Czech Koruna', symbol: 'Kč ' },
  { code: 'DJF', name: 'Djiboutian Franc', symbol: 'Fdj ' },
  { code: 'DKK', name: 'Danish Krone', symbol: 'kr ' },
  { code: 'DOP', name: 'Dominican Peso', symbol: 'RD$' },
  { code: 'DZD', name: 'Algerian Dinar', symbol: 'دج ' },
  { code: 'EGP', name: 'Egyptian Pound', symbol: 'E£' },
  { code: 'ERN', name: 'Eritrean Nakfa', symbol: 'Nfk ' },
  { code: 'ETB', name: 'Ethiopian Birr', symbol: 'Br ' },
  { code: 'EUR', name: 'Euro', symbol: '€' },
  { code: 'FJD', name: 'Fijian Dollar', symbol: 'FJ$' },
  { code: 'FKP', name: 'Falkland Islands Pound', symbol: 'FK£' },
  { code: 'GBP', name: 'British Pound', symbol: '£' },
  { code: 'GEL', name: 'Georgian Lari', symbol: '₾ ' },
  { code: 'GHS', name: 'Ghanaian Cedi', symbol: 'GH₵ ' },
  { code: 'GIP', name: 'Gibraltar Pound', symbol: '£' },
  { code: 'GMD', name: 'Gambian Dalasi', symbol: 'D ' },
  { code: 'GNF', name: 'Guinean Franc', symbol: 'FG ' },
  { code: 'GTQ', name: 'Guatemalan Quetzal', symbol: 'Q ' },
  { code: 'GYD', name: 'Guyanese Dollar', symbol: 'G$' },
  { code: 'HKD', name: 'Hong Kong Dollar', symbol: 'HK$' },
  { code: 'HNL', name: 'Honduran Lempira', symbol: 'L ' },
  { code: 'HTG', name: 'Haitian Gourde', symbol: 'G ' },
  { code: 'HUF', name: 'Hungarian Forint', symbol: 'Ft ' },
  { code: 'IDR', name: 'Indonesian Rupiah', symbol: 'Rp ' },
  { code: 'ILS', name: 'Israeli New Shekel', symbol: '₪' },
  { code: 'INR', name: 'Indian Rupee', symbol: '₹' },
  { code: 'IQD', name: 'Iraqi Dinar', symbol: 'ع.د ' },
  { code: 'IRR', name: 'Iranian Rial', symbol: '﷼ ' },
  { code: 'ISK', name: 'Icelandic Króna', symbol: 'kr ' },
  { code: 'JMD', name: 'Jamaican Dollar', symbol: 'J$' },
  { code: 'JOD', name: 'Jordanian Dinar', symbol: 'د.أ ' },
  { code: 'JPY', name: 'Japanese Yen', symbol: '¥' },
  { code: 'KES', name: 'Kenyan Shilling', symbol: 'KSh ' },
  { code: 'KGS', name: 'Kyrgyzstani Som', symbol: 'сом ' },
  { code: 'KHR', name: 'Cambodian Riel', symbol: '៛ ' },
  { code: 'KMF', name: 'Comorian Franc', symbol: 'CF ' },
  { code: 'KPW', name: 'North Korean Won', symbol: '₩' },
  { code: 'KRW', name: 'South Korean Won', symbol: '₩' },
  { code: 'KWD', name: 'Kuwaiti Dinar', symbol: 'د.ك ' },
  { code: 'KYD', name: 'Cayman Islands Dollar', symbol: 'CI$' },
  { code: 'KZT', name: 'Kazakhstani Tenge', symbol: '₸ ' },
  { code: 'LAK', name: 'Lao Kip', symbol: '₭ ' },
  { code: 'LBP', name: 'Lebanese Pound', symbol: 'ل.ل ' },
  { code: 'LKR', name: 'Sri Lankan Rupee', symbol: 'Rs ' },
  { code: 'LRD', name: 'Liberian Dollar', symbol: 'L$' },
  { code: 'LSL', name: 'Lesotho Loti', symbol: 'L ' },
  { code: 'LYD', name: 'Libyan Dinar', symbol: 'ل.د ' },
  { code: 'MAD', name: 'Moroccan Dirham', symbol: 'DH ' },
  { code: 'MDL', name: 'Moldovan Leu', symbol: 'L ' },
  { code: 'MGA', name: 'Malagasy Ariary', symbol: 'Ar ' },
  { code: 'MKD', name: 'Macedonian Denar', symbol: 'ден ' },
  { code: 'MMK', name: 'Myanmar Kyat', symbol: 'K ' },
  { code: 'MNT', name: 'Mongolian Tugrik', symbol: '₮ ' },
  { code: 'MOP', name: 'Macanese Pataca', symbol: 'MOP$' },
  { code: 'MRU', name: 'Mauritanian Ouguiya', symbol: 'UM ' },
  { code: 'MUR', name: 'Mauritian Rupee', symbol: 'Rs ' },
  { code: 'MVR', name: 'Maldivian Rufiyaa', symbol: 'Rf ' },
  { code: 'MWK', name: 'Malawian Kwacha', symbol: 'MK ' },
  { code: 'MXN', name: 'Mexican Peso', symbol: 'MX$' },
  { code: 'MYR', name: 'Malaysian Ringgit', symbol: 'RM ' },
  { code: 'MZN', name: 'Mozambican Metical', symbol: 'MT ' },
  { code: 'NAD', name: 'Namibian Dollar', symbol: 'N$' },
  { code: 'NGN', name: 'Nigerian Naira', symbol: '₦' },
  { code: 'NIO', name: 'Nicaraguan Córdoba', symbol: 'C$' },
  { code: 'NOK', name: 'Norwegian Krone', symbol: 'kr ' },
  { code: 'NPR', name: 'Nepalese Rupee', symbol: 'रू ' },
  { code: 'NZD', name: 'New Zealand Dollar', symbol: 'NZ$' },
  { code: 'OMR', name: 'Omani Rial', symbol: 'ر.ع. ' },
  { code: 'PAB', name: 'Panamanian Balboa', symbol: 'B/. ' },
  { code: 'PEN', name: 'Peruvian Sol', symbol: 'S/' },
  { code: 'PGK', name: 'Papua New Guinean Kina', symbol: 'K ' },
  { code: 'PHP', name: 'Philippine Peso', symbol: '₱' },
  { code: 'PKR', name: 'Pakistani Rupee', symbol: '₨' },
  { code: 'PLN', name: 'Polish Zloty', symbol: 'zł ' },
  { code: 'PYG', name: 'Paraguayan Guaraní', symbol: '₲ ' },
  { code: 'QAR', name: 'Qatari Riyal', symbol: 'ر.ق ' },
  { code: 'RON', name: 'Romanian Leu', symbol: 'lei ' },
  { code: 'RSD', name: 'Serbian Dinar', symbol: 'RSD ' },
  { code: 'RUB', name: 'Russian Ruble', symbol: '₽' },
  { code: 'RWF', name: 'Rwandan Franc', symbol: 'FRw ' },
  { code: 'SAR', name: 'Saudi Riyal', symbol: 'ر.س ' },
  { code: 'SBD', name: 'Solomon Islands Dollar', symbol: 'SI$' },
  { code: 'SCR', name: 'Seychellois Rupee', symbol: 'SR ' },
  { code: 'SDG', name: 'Sudanese Pound', symbol: 'ج.س. ' },
  { code: 'SEK', name: 'Swedish Krona', symbol: 'kr ' },
  { code: 'SGD', name: 'Singapore Dollar', symbol: 'S$' },
  { code: 'SHP', name: 'Saint Helena Pound', symbol: '£' },
  { code: 'SLE', name: 'Sierra Leonean Leone', symbol: 'Le ' },
  { code: 'SOS', name: 'Somali Shilling', symbol: 'SOS ' },
  { code: 'SRD', name: 'Surinamese Dollar', symbol: 'Sr$' },
  { code: 'SSP', name: 'South Sudanese Pound', symbol: 'SS£ ' },
  { code: 'STN', name: 'São Tomé and Príncipe Dobra', symbol: 'Db ' },
  { code: 'SYP', name: 'Syrian Pound', symbol: 'ل.س ' },
  { code: 'SZL', name: 'Swazi Lilangeni', symbol: 'E ' },
  { code: 'THB', name: 'Thai Baht', symbol: '฿' },
  { code: 'TJS', name: 'Tajikistani Somoni', symbol: 'SM ' },
  { code: 'TMT', name: 'Turkmenistani Manat', symbol: 'TMT ' },
  { code: 'TND', name: 'Tunisian Dinar', symbol: 'د.ت ' },
  { code: 'TOP', name: 'Tongan Paʻanga', symbol: 'T$' },
  { code: 'TRY', name: 'Turkish Lira', symbol: '₺' },
  { code: 'TTD', name: 'Trinidad and Tobago Dollar', symbol: 'TT$' },
  { code: 'TWD', name: 'New Taiwan Dollar', symbol: 'NT$' },
  { code: 'TZS', name: 'Tanzanian Shilling', symbol: 'TSh ' },
  { code: 'UAH', name: 'Ukrainian Hryvnia', symbol: '₴' },
  { code: 'UGX', name: 'Ugandan Shilling', symbol: 'USh ' },
  { code: 'USD', name: 'US Dollar', symbol: '$' },
  { code: 'UYU', name: 'Uruguayan Peso', symbol: '$U ' },
  { code: 'UZS', name: 'Uzbekistani Sum', symbol: 'so\'m ' },
  { code: 'VES', name: 'Venezuelan Bolívar', symbol: 'Bs. ' },
  { code: 'VND', name: 'Vietnamese Dong', symbol: '₫' },
  { code: 'VUV', name: 'Vanuatu Vatu', symbol: 'VT ' },
  { code: 'WST', name: 'Samoan Tala', symbol: 'WS$ ' },
  { code: 'XAF', name: 'Central African CFA Franc', symbol: 'FCFA ' },
  { code: 'XCD', name: 'East Caribbean Dollar', symbol: 'EC$' },
  { code: 'XCG', name: 'Caribbean Guilder', symbol: 'Cg ' },
  { code: 'XOF', name: 'West African CFA Franc', symbol: 'CFA ' },
  { code: 'XPF', name: 'CFP Franc', symbol: 'CFP ' },
  { code: 'YER', name: 'Yemeni Rial', symbol: '﷼ ' },
  { code: 'ZAR', name: 'South African Rand', symbol: 'R ' },
  { code: 'ZMW', name: 'Zambian Kwacha', symbol: 'ZK ' },
  { code: 'ZWG', name: 'Zimbabwe Gold', symbol: 'ZiG ' },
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
