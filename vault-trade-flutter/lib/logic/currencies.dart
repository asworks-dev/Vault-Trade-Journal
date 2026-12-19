// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.

class CurrencyOption {
  const CurrencyOption(this.code, this.name, this.symbol);

  final String code;
  final String name;
  final String symbol;
}

/// Display currencies, with the symbol the journal uses in front of amounts.
/// Kept in the same order as the desktop app's shared/currencies.ts.
const List<CurrencyOption> kCurrencies = [
  CurrencyOption('USD', 'US Dollar', r'$'),
  CurrencyOption('EUR', 'Euro', '€'),
  CurrencyOption('GBP', 'British Pound', '£'),
  CurrencyOption('CHF', 'Swiss Franc', 'CHF '),
  CurrencyOption('JPY', 'Japanese Yen', '¥'),
  CurrencyOption('CNY', 'Chinese Yuan', '¥'),
  CurrencyOption('CAD', 'Canadian Dollar', r'C$'),
  CurrencyOption('AUD', 'Australian Dollar', r'A$'),
  CurrencyOption('NZD', 'New Zealand Dollar', r'NZ$'),
  CurrencyOption('HKD', 'Hong Kong Dollar', r'HK$'),
  CurrencyOption('SGD', 'Singapore Dollar', r'S$'),
  CurrencyOption('INR', 'Indian Rupee', '₹'),
  CurrencyOption('KRW', 'South Korean Won', '₩'),
  CurrencyOption('TWD', 'New Taiwan Dollar', r'NT$'),
  CurrencyOption('SEK', 'Swedish Krona', 'kr '),
  CurrencyOption('NOK', 'Norwegian Krone', 'kr '),
  CurrencyOption('DKK', 'Danish Krone', 'kr '),
  CurrencyOption('ISK', 'Icelandic Króna', 'kr '),
  CurrencyOption('PLN', 'Polish Zloty', 'zł '),
  CurrencyOption('CZK', 'Czech Koruna', 'Kč '),
  CurrencyOption('HUF', 'Hungarian Forint', 'Ft '),
  CurrencyOption('RON', 'Romanian Leu', 'lei '),
  CurrencyOption('BGN', 'Bulgarian Lev', 'лв '),
  CurrencyOption('TRY', 'Turkish Lira', '₺'),
  CurrencyOption('ILS', 'Israeli New Shekel', '₪'),
  CurrencyOption('AED', 'UAE Dirham', '\u062F.\u0625'),
  CurrencyOption('SAR', 'Saudi Riyal', '\u0631.\u0633'),
  CurrencyOption('QAR', 'Qatari Riyal', '\u0631.\u0642'),
  CurrencyOption('KWD', 'Kuwaiti Dinar', '\u062F.\u0643'),
  CurrencyOption('BHD', 'Bahraini Dinar', '\u062F.\u0628'),
  CurrencyOption('OMR', 'Omani Rial', '\u0631.\u0639.'),
  CurrencyOption('JOD', 'Jordanian Dinar', '\u062F.\u0623'),
  CurrencyOption('EGP', 'Egyptian Pound', 'E£'),
  CurrencyOption('ZAR', 'South African Rand', 'R '),
  CurrencyOption('NGN', 'Nigerian Naira', '₦'),
  CurrencyOption('KES', 'Kenyan Shilling', 'KSh '),
  CurrencyOption('BRL', 'Brazilian Real', r'R$'),
  CurrencyOption('MXN', 'Mexican Peso', r'MX$'),
  CurrencyOption('ARS', 'Argentine Peso', r'AR$'),
  CurrencyOption('CLP', 'Chilean Peso', r'CLP$'),
  CurrencyOption('COP', 'Colombian Peso', r'COL$'),
  CurrencyOption('PEN', 'Peruvian Sol', 'S/'),
  CurrencyOption('RUB', 'Russian Ruble', '₽'),
  CurrencyOption('UAH', 'Ukrainian Hryvnia', '₴'),
  CurrencyOption('IDR', 'Indonesian Rupiah', 'Rp '),
  CurrencyOption('MYR', 'Malaysian Ringgit', 'RM '),
  CurrencyOption('PHP', 'Philippine Peso', '₱'),
  CurrencyOption('THB', 'Thai Baht', '฿'),
  CurrencyOption('VND', 'Vietnamese Dong', '₫'),
  CurrencyOption('PKR', 'Pakistani Rupee', '₨'),
  CurrencyOption('BDT', 'Bangladeshi Taka', '৳'),
];

const String kDefaultCurrency = 'USD';

final Map<String, CurrencyOption> _byCode = {
  for (final currency in kCurrencies) currency.code: currency,
};

bool isCurrencyCode(Object? value) =>
    value is String && _byCode.containsKey(value.toUpperCase());

CurrencyOption currencyFor(String? code) {
  final clean = (code ?? '').toUpperCase();
  return _byCode[clean] ?? _byCode[kDefaultCurrency]!;
}

List<CurrencyOption> searchCurrencies(String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return kCurrencies;
  return kCurrencies
      .where((currency) =>
          currency.code.toLowerCase().contains(needle) ||
          currency.name.toLowerCase().contains(needle) ||
          currency.symbol.trim().toLowerCase().contains(needle))
      .toList();
}
