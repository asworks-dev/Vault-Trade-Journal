// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.

// Planned risk/reward is stored as a canonical `risk:reward` string.
// Ported from the desktop app's shared/rr.ts.
const double rrMaxPart = 1000;

String? _cleanPart(num value) {
  if (!value.isFinite || value <= 0 || value > rrMaxPart) return null;
  var fixed = value.toDouble().toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
  if (fixed.endsWith('.')) fixed = fixed.substring(0, fixed.length - 1);
  return fixed.isEmpty ? null : fixed;
}

String? formatRr(num risk, num reward) {
  final left = _cleanPart(risk);
  final right = _cleanPart(reward);
  if (left == null || right == null) return null;
  return '$left:$right';
}

/// The planned ratio for a long trade, normalized to `1:R`.
/// Risk is entry minus stop; reward is the highest take profit above entry.
String? calculateRr({
  required num entry,
  required num stop,
  List<num> targets = const [],
}) {
  if (!entry.isFinite || !stop.isFinite || entry <= 0 || stop <= 0 || stop >= entry) {
    return null;
  }
  final risk = entry - stop;
  num? target;
  for (final value in targets) {
    if (!value.isFinite || value <= entry) continue;
    if (target == null || value > target) target = value;
  }
  if (target == null) return null;
  final reward = target - entry;
  return formatRr(1, (reward / risk * 100).round() / 100);
}

class RrParseResult {
  const RrParseResult({this.rr, this.error});

  final String? rr;
  final String? error;
}

/// Forgiving parser: `1:2`, `1 / 2`, `1 to 2`, `1x2` and a bare `2`
/// (meaning 1:2) all normalize to the same canonical text.
RrParseResult parseRr(String input) {
  final text = input.trim();
  if (text.isEmpty) return const RrParseResult();

  var cleaned = text
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll('×', ':')
      .replaceAll('x', ':')
      .replaceAll('to', ':')
      .replaceAll(RegExp(r'[/\-]'), ':')
      .replaceAll(RegExp(r'rr|r$'), '')
      .replaceFirst(RegExp(r'^r:r'), '');

  final ratio = RegExp(r'^(\d+(?:\.\d+)?):(\d+(?:\.\d+)?)$').firstMatch(cleaned);
  if (ratio != null) {
    final rr = formatRr(double.parse(ratio.group(1)!), double.parse(ratio.group(2)!));
    return rr != null
        ? RrParseResult(rr: rr)
        : const RrParseResult(error: 'RR must be two numbers above zero, like 1:2.');
  }

  if (RegExp(r'^\d+(?:\.\d+)?$').hasMatch(cleaned)) {
    final rr = formatRr(1, double.parse(cleaned));
    return rr != null
        ? RrParseResult(rr: rr)
        : const RrParseResult(error: 'RR must be a positive number, like 1:2.');
  }

  return const RrParseResult(error: 'Use a ratio like 1:1, 1:1.5, 1:2 or 30:1.');
}

/// Re-normalizes a stored value so older or hand-edited journals stay tidy.
String? normalizeRr(Object? input) {
  if (input is! String) return null;
  return parseRr(input).rr;
}
