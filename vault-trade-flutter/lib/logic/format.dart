// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import '../models/models.dart';
import 'currencies.dart';

const List<String> kMonthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const List<String> kMonthShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const List<String> kWeekdayFull = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
];
const List<String> kWeekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
/// Sunday-first labels for calendars.
const List<String> kWeekdaysSunFirst = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

String _group(String digits) {
  final parts = digits.split('.');
  final intPart = parts[0];
  final buffer = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buffer.write(',');
    buffer.write(intPart[i]);
  }
  return parts.length > 1 ? '${buffer.toString()}.${parts[1]}' : buffer.toString();
}

/// One money formatter for every surface. The display currency labels
/// amounts; it does not convert them.
class Fmt {
  const Fmt(this.currency);

  final String currency;

  String get symbol => currencyFor(currency).symbol;

  String money(num value, {bool signed = true, int decimals = 2}) {
    final safe = value.isFinite ? value.toDouble() : 0.0;
    final absolute = _group(safe.abs().toStringAsFixed(decimals));
    if (!signed) return '$symbol$absolute';
    if (safe.abs() < 0.005) return '$symbol$absolute';
    return '${safe > 0 ? '+' : '-'}$symbol$absolute';
  }

  /// Compact amount for tight surfaces (calendar days, weeks, month rollup).
  /// 950 → +$950, 1,250 → +$1.25k, 12,500 → +$12.5k, 1.25m → +$1.25m.
  String compactMoney(num value, {bool signed = true}) {
    final safe = value.isFinite ? value.toDouble() : 0.0;
    final absolute = safe.abs();
    if (absolute < 1000) return money(safe, signed: signed, decimals: absolute < 100 ? 2 : 0);

    const units = [(1000000000, 'b'), (1000000, 'm'), (1000, 'k')];
    var size = 1000;
    var suffix = 'k';
    for (final unit in units) {
      if (absolute >= unit.$1) {
        size = unit.$1;
        suffix = unit.$2;
        break;
      }
    }
    final scaled = absolute / size;
    final decimals = scaled >= 100 ? 0 : (scaled >= 10 ? 1 : 2);
    var digits = scaled.toStringAsFixed(decimals);
    if (digits.contains('.')) digits = digits.replaceFirst(RegExp(r'\.?0+$'), '');
    final sign = !signed || absolute < 0.005 ? '' : (safe < 0 ? '-' : '+');
    return '$sign$symbol$digits$suffix';
  }

  /// Exact money until it gets too wide for a fixed cell, then compact.
  String adaptiveMoney(num value, {bool signed = true}) {
    final safe = value.isFinite ? value.toDouble() : 0.0;
    return safe.abs() >= 1000000 ? compactMoney(safe, signed: signed) : money(safe, signed: signed);
  }
}

String percent(num value, [int decimals = 0]) {
  if (!value.isFinite) return '—';
  return '${value.toStringAsFixed(decimals)}%';
}

enum TradeOutcome { win, loss, breakeven }

double tradePnl(Trade trade) => trade.result.isFinite ? trade.result : 0;

TradeOutcome tradeOutcome(Trade trade) {
  final pnl = tradePnl(trade);
  return pnl > 0.004 ? TradeOutcome.win : (pnl < -0.004 ? TradeOutcome.loss : TradeOutcome.breakeven);
}

String outcomeLabel(TradeOutcome outcome) => switch (outcome) {
      TradeOutcome.win => 'Win',
      TradeOutcome.loss => 'Loss',
      TradeOutcome.breakeven => 'Breakeven',
    };

/// Signed label used by the desktop app's tone classes.
String outcomeTone(TradeOutcome outcome) => switch (outcome) {
      TradeOutcome.win => 'is-positive',
      TradeOutcome.loss => 'is-negative',
      TradeOutcome.breakeven => 'is-neutral',
    };

double tradeMovePct(Trade trade) {
  if (!trade.entryPrice.isFinite || trade.entryPrice <= 0) return 0;
  final exit = (trade.takeProfits != null && trade.takeProfits!.isNotEmpty)
      ? trade.takeProfits!.reduce((a, b) => a > b ? a : b)
      : trade.exitPrice;
  return (exit - trade.entryPrice) / trade.entryPrice * 100;
}

DateTime dateFromKey(String key) {
  final parts = key.split('-');
  final year = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 1970;
  final month = parts.length > 1 ? int.tryParse(parts[1]) ?? 1 : 1;
  final day = parts.length > 2 ? int.tryParse(parts[2]) ?? 1 : 1;
  return DateTime(year, month, day);
}

String monthTitle(DateTime date) => '${kMonthNames[date.month - 1]} ${date.year}';

String dayTitle(String key) {
  final date = dateFromKey(key);
  return '${kWeekdayFull[date.weekday - 1]}, ${kMonthNames[date.month - 1]} ${date.day}, ${date.year}';
}

String shortDate(String key) {
  final date = dateFromKey(key);
  return '${kMonthShort[date.month - 1]} ${date.day}';
}

/// "Wed, Dec 16" for the metrics period label.
String focusDayLabel(String key) {
  final date = dateFromKey(key);
  return '${kWeekdayShort[date.weekday - 1]}, ${kMonthShort[date.month - 1]} ${date.day}';
}

String _pad2(int value) => value.toString().padLeft(2, '0');

String timestamp(String iso) {
  final date = DateTime.tryParse(iso);
  if (date == null) return '—';
  final local = date.toLocal();
  return '${kMonthShort[local.month - 1]} ${local.day}, ${_pad2(local.hour)}:${_pad2(local.minute)}';
}

String relativeTime(String iso, {DateTime? now}) {
  final date = DateTime.tryParse(iso);
  if (date == null) return 'Never';
  final reference = (now ?? DateTime.now()).toUtc();
  final seconds = (reference.difference(date.toUtc()).inMilliseconds / 1000).round();
  if (seconds < 10) return 'Just now';
  if (seconds < 60) return '${seconds}s ago';
  final minutes = (seconds / 60).round();
  if (minutes < 60) return '${minutes}m ago';
  final hours = (minutes / 60).round();
  if (hours < 24) return '${hours}h ago';
  return timestamp(iso);
}
