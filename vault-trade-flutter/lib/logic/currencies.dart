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

/// Display currencies (ISO 4217, sorted by code), with the symbol the journal
/// puts in front of amounts. Alphabetic symbols carry a trailing space.
/// Kept in the same order as the desktop app's shared/currencies.ts.
const List<CurrencyOption> kCurrencies = [
  CurrencyOption('AED', 'UAE Dirham', 'د.إ '),
  CurrencyOption('AFN', 'Afghan Afghani', '؋ '),
  CurrencyOption('ALL', 'Albanian Lek', 'L '),
  CurrencyOption('AMD', 'Armenian Dram', '֏ '),
  CurrencyOption('ANG', 'Netherlands Antillean Guilder', 'ƒ '),
  CurrencyOption('AOA', 'Angolan Kwanza', 'Kz '),
  CurrencyOption('ARS', 'Argentine Peso', r'AR$'),
  CurrencyOption('AUD', 'Australian Dollar', r'A$'),
  CurrencyOption('AWG', 'Aruban Florin', 'Afl. '),
  CurrencyOption('AZN', 'Azerbaijani Manat', '₼ '),
  CurrencyOption('BAM', 'Bosnia-Herzegovina Convertible Mark', 'KM '),
  CurrencyOption('BBD', 'Barbadian Dollar', r'Bds$'),
  CurrencyOption('BDT', 'Bangladeshi Taka', '৳'),
  CurrencyOption('BGN', 'Bulgarian Lev', 'лв '),
  CurrencyOption('BHD', 'Bahraini Dinar', 'د.ب '),
  CurrencyOption('BIF', 'Burundian Franc', 'FBu '),
  CurrencyOption('BMD', 'Bermudian Dollar', r'BD$'),
  CurrencyOption('BND', 'Brunei Dollar', r'B$'),
  CurrencyOption('BOB', 'Bolivian Boliviano', 'Bs '),
  CurrencyOption('BRL', 'Brazilian Real', r'R$'),
  CurrencyOption('BSD', 'Bahamian Dollar', r'B$'),
  CurrencyOption('BTN', 'Bhutanese Ngultrum', 'Nu. '),
  CurrencyOption('BWP', 'Botswana Pula', 'P '),
  CurrencyOption('BYN', 'Belarusian Ruble', 'Br '),
  CurrencyOption('BZD', 'Belize Dollar', r'BZ$'),
  CurrencyOption('CAD', 'Canadian Dollar', r'C$'),
  CurrencyOption('CDF', 'Congolese Franc', 'FC '),
  CurrencyOption('CHF', 'Swiss Franc', 'CHF '),
  CurrencyOption('CLP', 'Chilean Peso', r'CLP$'),
  CurrencyOption('CNY', 'Chinese Yuan', 'CN¥'),
  CurrencyOption('COP', 'Colombian Peso', r'COL$'),
  CurrencyOption('CRC', 'Costa Rican Colón', '₡ '),
  CurrencyOption('CUP', 'Cuban Peso', r'CUP$'),
  CurrencyOption('CVE', 'Cape Verdean Escudo', 'Esc '),
  CurrencyOption('CZK', 'Czech Koruna', 'Kč '),
  CurrencyOption('DJF', 'Djiboutian Franc', 'Fdj '),
  CurrencyOption('DKK', 'Danish Krone', 'kr '),
  CurrencyOption('DOP', 'Dominican Peso', r'RD$'),
  CurrencyOption('DZD', 'Algerian Dinar', 'دج '),
  CurrencyOption('EGP', 'Egyptian Pound', 'E£'),
  CurrencyOption('ERN', 'Eritrean Nakfa', 'Nfk '),
  CurrencyOption('ETB', 'Ethiopian Birr', 'Br '),
  CurrencyOption('EUR', 'Euro', '€'),
  CurrencyOption('FJD', 'Fijian Dollar', r'FJ$'),
  CurrencyOption('FKP', 'Falkland Islands Pound', 'FK£'),
  CurrencyOption('GBP', 'British Pound', '£'),
  CurrencyOption('GEL', 'Georgian Lari', '₾ '),
  CurrencyOption('GHS', 'Ghanaian Cedi', 'GH₵ '),
  CurrencyOption('GIP', 'Gibraltar Pound', '£'),
  CurrencyOption('GMD', 'Gambian Dalasi', 'D '),
  CurrencyOption('GNF', 'Guinean Franc', 'FG '),
  CurrencyOption('GTQ', 'Guatemalan Quetzal', 'Q '),
  CurrencyOption('GYD', 'Guyanese Dollar', r'G$'),
  CurrencyOption('HKD', 'Hong Kong Dollar', r'HK$'),
  CurrencyOption('HNL', 'Honduran Lempira', 'L '),
  CurrencyOption('HTG', 'Haitian Gourde', 'G '),
  CurrencyOption('HUF', 'Hungarian Forint', 'Ft '),
  CurrencyOption('IDR', 'Indonesian Rupiah', 'Rp '),
  CurrencyOption('ILS', 'Israeli New Shekel', '₪'),
  CurrencyOption('INR', 'Indian Rupee', '₹'),
  CurrencyOption('IQD', 'Iraqi Dinar', 'ع.د '),
  CurrencyOption('IRR', 'Iranian Rial', '﷼ '),
  CurrencyOption('ISK', 'Icelandic Króna', 'kr '),
  CurrencyOption('JMD', 'Jamaican Dollar', r'J$'),
  CurrencyOption('JOD', 'Jordanian Dinar', 'د.أ '),
  CurrencyOption('JPY', 'Japanese Yen', '¥'),
  CurrencyOption('KES', 'Kenyan Shilling', 'KSh '),
  CurrencyOption('KGS', 'Kyrgyzstani Som', 'сом '),
  CurrencyOption('KHR', 'Cambodian Riel', '៛ '),
  CurrencyOption('KMF', 'Comorian Franc', 'CF '),
  CurrencyOption('KPW', 'North Korean Won', '₩'),
  CurrencyOption('KRW', 'South Korean Won', '₩'),
  CurrencyOption('KWD', 'Kuwaiti Dinar', 'د.ك '),
  CurrencyOption('KYD', 'Cayman Islands Dollar', r'CI$'),
  CurrencyOption('KZT', 'Kazakhstani Tenge', '₸ '),
  CurrencyOption('LAK', 'Lao Kip', '₭ '),
  CurrencyOption('LBP', 'Lebanese Pound', 'ل.ل '),
  CurrencyOption('LKR', 'Sri Lankan Rupee', 'Rs '),
  CurrencyOption('LRD', 'Liberian Dollar', r'L$'),
  CurrencyOption('LSL', 'Lesotho Loti', 'L '),
  CurrencyOption('LYD', 'Libyan Dinar', 'ل.د '),
  CurrencyOption('MAD', 'Moroccan Dirham', 'DH '),
  CurrencyOption('MDL', 'Moldovan Leu', 'L '),
  CurrencyOption('MGA', 'Malagasy Ariary', 'Ar '),
  CurrencyOption('MKD', 'Macedonian Denar', 'ден '),
  CurrencyOption('MMK', 'Myanmar Kyat', 'K '),
  CurrencyOption('MNT', 'Mongolian Tugrik', '₮ '),
  CurrencyOption('MOP', 'Macanese Pataca', r'MOP$'),
  CurrencyOption('MRU', 'Mauritanian Ouguiya', 'UM '),
  CurrencyOption('MUR', 'Mauritian Rupee', 'Rs '),
  CurrencyOption('MVR', 'Maldivian Rufiyaa', 'Rf '),
  CurrencyOption('MWK', 'Malawian Kwacha', 'MK '),
  CurrencyOption('MXN', 'Mexican Peso', r'MX$'),
  CurrencyOption('MYR', 'Malaysian Ringgit', 'RM '),
  CurrencyOption('MZN', 'Mozambican Metical', 'MT '),
  CurrencyOption('NAD', 'Namibian Dollar', r'N$'),
  CurrencyOption('NGN', 'Nigerian Naira', '₦'),
  CurrencyOption('NIO', 'Nicaraguan Córdoba', r'C$'),
  CurrencyOption('NOK', 'Norwegian Krone', 'kr '),
  CurrencyOption('NPR', 'Nepalese Rupee', 'रू '),
  CurrencyOption('NZD', 'New Zealand Dollar', r'NZ$'),
  CurrencyOption('OMR', 'Omani Rial', 'ر.ع. '),
  CurrencyOption('PAB', 'Panamanian Balboa', 'B/. '),
  CurrencyOption('PEN', 'Peruvian Sol', 'S/'),
  CurrencyOption('PGK', 'Papua New Guinean Kina', 'K '),
  CurrencyOption('PHP', 'Philippine Peso', '₱'),
  CurrencyOption('PKR', 'Pakistani Rupee', '₨'),
  CurrencyOption('PLN', 'Polish Zloty', 'zł '),
  CurrencyOption('PYG', 'Paraguayan Guaraní', '₲ '),
  CurrencyOption('QAR', 'Qatari Riyal', 'ر.ق '),
  CurrencyOption('RON', 'Romanian Leu', 'lei '),
  CurrencyOption('RSD', 'Serbian Dinar', 'RSD '),
  CurrencyOption('RUB', 'Russian Ruble', '₽'),
  CurrencyOption('RWF', 'Rwandan Franc', 'FRw '),
  CurrencyOption('SAR', 'Saudi Riyal', 'ر.س '),
  CurrencyOption('SBD', 'Solomon Islands Dollar', r'SI$'),
  CurrencyOption('SCR', 'Seychellois Rupee', 'SR '),
  CurrencyOption('SDG', 'Sudanese Pound', 'ج.س. '),
  CurrencyOption('SEK', 'Swedish Krona', 'kr '),
  CurrencyOption('SGD', 'Singapore Dollar', r'S$'),
  CurrencyOption('SHP', 'Saint Helena Pound', '£'),
  CurrencyOption('SLE', 'Sierra Leonean Leone', 'Le '),
  CurrencyOption('SOS', 'Somali Shilling', 'SOS '),
  CurrencyOption('SRD', 'Surinamese Dollar', r'Sr$'),
  CurrencyOption('SSP', 'South Sudanese Pound', 'SS£ '),
  CurrencyOption('STN', 'São Tomé and Príncipe Dobra', 'Db '),
  CurrencyOption('SYP', 'Syrian Pound', 'ل.س '),
  CurrencyOption('SZL', 'Swazi Lilangeni', 'E '),
  CurrencyOption('THB', 'Thai Baht', '฿'),
  CurrencyOption('TJS', 'Tajikistani Somoni', 'SM '),
  CurrencyOption('TMT', 'Turkmenistani Manat', 'TMT '),
  CurrencyOption('TND', 'Tunisian Dinar', 'د.ت '),
  CurrencyOption('TOP', 'Tongan Paʻanga', r'T$'),
  CurrencyOption('TRY', 'Turkish Lira', '₺'),
  CurrencyOption('TTD', 'Trinidad and Tobago Dollar', r'TT$'),
  CurrencyOption('TWD', 'New Taiwan Dollar', r'NT$'),
  CurrencyOption('TZS', 'Tanzanian Shilling', 'TSh '),
  CurrencyOption('UAH', 'Ukrainian Hryvnia', '₴'),
  CurrencyOption('UGX', 'Ugandan Shilling', 'USh '),
  CurrencyOption('USD', 'US Dollar', r'$'),
  CurrencyOption('UYU', 'Uruguayan Peso', r'$U '),
  CurrencyOption('UZS', 'Uzbekistani Sum', "so'm "),
  CurrencyOption('VES', 'Venezuelan Bolívar', 'Bs. '),
  CurrencyOption('VND', 'Vietnamese Dong', '₫'),
  CurrencyOption('VUV', 'Vanuatu Vatu', 'VT '),
  CurrencyOption('WST', 'Samoan Tala', r'WS$ '),
  CurrencyOption('XAF', 'Central African CFA Franc', 'FCFA '),
  CurrencyOption('XCD', 'East Caribbean Dollar', r'EC$'),
  CurrencyOption('XCG', 'Caribbean Guilder', 'Cg '),
  CurrencyOption('XOF', 'West African CFA Franc', 'CFA '),
  CurrencyOption('XPF', 'CFP Franc', 'CFP '),
  CurrencyOption('YER', 'Yemeni Rial', '﷼ '),
  CurrencyOption('ZAR', 'South African Rand', 'R '),
  CurrencyOption('ZMW', 'Zambian Kwacha', 'ZK '),
  CurrencyOption('ZWG', 'Zimbabwe Gold', 'ZiG '),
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
