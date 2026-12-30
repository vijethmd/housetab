import 'package:intl/intl.dart';

/// Currencies offered in the app, with their names for the picker.
const currencies = {
  'INR': 'Indian rupee',
  'USD': 'US dollar',
  'EUR': 'Euro',
  'GBP': 'British pound',
  'AED': 'UAE dirham',
  'AUD': 'Australian dollar',
  'CAD': 'Canadian dollar',
  'SGD': 'Singapore dollar',
  'JPY': 'Japanese yen',
  'BRL': 'Brazilian real',
  'ZAR': 'South African rand',
};

/// The currency for a phone's region, for example "en_IN" gives INR.
String currencyForLocale(String locale) {
  final region = locale.split(RegExp('[-_.]')).skip(1).firstWhere((p) => p.length == 2, orElse: () => '');
  const byRegion = {
    'IN': 'INR', 'US': 'USD', 'GB': 'GBP', 'AE': 'AED', 'AU': 'AUD', 'CA': 'CAD', //
    'SG': 'SGD', 'JP': 'JPY', 'BR': 'BRL', 'ZA': 'ZAR', 'DE': 'EUR', 'FR': 'EUR',
    'ES': 'EUR', 'IT': 'EUR', 'NL': 'EUR', 'IE': 'EUR', 'PT': 'EUR', 'AT': 'EUR',
    'BE': 'EUR', 'FI': 'EUR', 'GR': 'EUR',
  };
  return byRegion[region.toUpperCase()] ?? 'USD';
}

// Rupees are grouped the Indian way (1,00,000) whatever the phone's language.
String _localeFor(String currency) => currency == 'INR' ? 'en_IN' : 'en_US';

String currencySymbol(String currency) =>
    NumberFormat.simpleCurrency(locale: _localeFor(currency), name: currency).currencySymbol;

/// Formats hundredths as money. Whole amounts drop the decimals: ₹1,250.
String formatMoney(int hundredths, String currency) {
  final whole = hundredths % 100 == 0 || currency == 'JPY';
  return NumberFormat.currency(
    locale: _localeFor(currency),
    name: currency,
    symbol: currencySymbol(currency),
    decimalDigits: whole ? 0 : 2,
  ).format(hundredths / 100);
}

/// Like [formatMoney] without paise or cents, for figures that are estimates.
String formatRounded(int hundredths, String currency) =>
    formatMoney((hundredths / 100).round() * 100, currency);

/// Short form for chart axes: ₹950, ₹12K, ₹1.5L, $3M.
String formatCompact(int hundredths, String currency) {
  final value = hundredths / 100;
  final steps = currency == 'INR'
      ? const [(1e7, 'Cr'), (1e5, 'L'), (1e3, 'K')]
      : const [(1e9, 'B'), (1e6, 'M'), (1e3, 'K')];
  for (final (size, suffix) in steps) {
    if (value >= size) {
      final short = (value / size).toStringAsFixed(1).replaceAll('.0', '');
      return '${currencySymbol(currency)}$short$suffix';
    }
  }
  return formatMoney(value.round() * 100, currency);
}

/// Reads a typed amount ("250" or "99.5") as hundredths, or null if it isn't one.
int? parseMoney(String input) {
  if (!RegExp(r'^\d{0,9}(\.\d{0,2})?$').hasMatch(input)) return null;
  final parts = input.split('.');
  final whole = int.tryParse(parts[0]) ?? 0;
  final cents = parts.length > 1 ? int.parse(parts[1].padRight(2, '0')) : 0;
  final total = whole * 100 + cents;
  return total > 0 ? total : null;
}

/// The reverse of [parseMoney], for editing: 9950 gives "99.5".
String moneyToInput(int hundredths) {
  if (hundredths % 100 == 0) return '${hundredths ~/ 100}';
  return (hundredths / 100).toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
}
