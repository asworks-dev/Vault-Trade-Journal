// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
//
// PDF exports — ported from the desktop app's `src/services/pdf/*` kit so a
// trade, a day log, a playbook, a watchlist stock and the analysis sheet look
// the same on the phone as they do on the desktop.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/models.dart';
import 'all_time_analysis.dart';
import 'currencies.dart';
import 'format.dart';
import 'metrics.dart';

// ------------------------------------------------------------------ palette

const PdfColor _ink = PdfColor.fromInt(0xFF0F172A);
const PdfColor _body = PdfColor.fromInt(0xFF334155);
const PdfColor _muted = PdfColor.fromInt(0xFF5A697E);
const PdfColor _faint = PdfColor.fromInt(0xFF7F8DA2);
const PdfColor _line = PdfColor.fromInt(0xFFE2E8F0);
const PdfColor _hairline = PdfColor.fromInt(0xFFEEF2F7);
const PdfColor _soft = PdfColor.fromInt(0xFFF8FAFC);
const PdfColor _softAlt = PdfColor.fromInt(0xFFF1F5F9);
const PdfColor _white = PdfColor.fromInt(0xFFFFFFFF);
const PdfColor _accent = PdfColor.fromInt(0xFF2563EB);
const PdfColor _accentSoft = PdfColor.fromInt(0xFFEEF3FF);
const PdfColor _green = PdfColor.fromInt(0xFF047857);
const PdfColor _greenBright = PdfColor.fromInt(0xFF10B981);
const PdfColor _red = PdfColor.fromInt(0xFFDC2626);
const PdfColor _redBright = PdfColor.fromInt(0xFFF05252);
const PdfColor _amber = PdfColor.fromInt(0xFFB45309);
const PdfColor _amberBg = PdfColor.fromInt(0xFFFEF3C7);
const PdfColor _teal = PdfColor.fromInt(0xFF0F766E);
const PdfColor _violet = PdfColor.fromInt(0xFF7C3AED);
const PdfColor _cyan = PdfColor.fromInt(0xFF0E7490);
const PdfColor _cyanBg = PdfColor.fromInt(0xFFE0F2FE);
const PdfColor _windowsBlue = PdfColor.fromInt(0xFF1D4ED8);
const PdfColor _slate = PdfColor.fromInt(0xFF64748B);
const PdfColor _winBg = PdfColor.fromInt(0xFFE4F6EF);
const PdfColor _lossBg = PdfColor.fromInt(0xFFFDEAEA);
const PdfColor _beBg = PdfColor.fromInt(0xFFEEF2F7);
const PdfColor _areaGreen = PdfColor.fromInt(0xFFE4F6EF);
const PdfColor _areaRed = PdfColor.fromInt(0xFFFDEAEA);

// A4 with 42 pt side margins — 595.28 - 84 = 511.28 pt of content.
const double _contentWidth = 511.28;

// --------------------------------------------------------------- core fonts

// The desktop sheets use the built-in Helvetica / Courier families. The same
// core fonts keep the phone PDF identical and need no asset loading. They only
// cover WinAnsi, so money falls back to the ISO code for other symbols.
final pw.Font _sans = pw.Font.helvetica();
final pw.Font _bold = pw.Font.helveticaBold();
final pw.Font _mono = pw.Font.courier();
final pw.Font _monoBold = pw.Font.courierBold();

pw.TextStyle _ts({pw.Font? font, double size = 9, PdfColor color = _ink, double? lineSpacing, double? letterSpacing}) => pw.TextStyle(
      font: font ?? _sans,
      fontSize: size,
      color: color,
      lineSpacing: lineSpacing,
      letterSpacing: letterSpacing,
    );

/// Core PDF fonts cover Latin-1 only; fold the typographic punctuation the
/// app uses into safe ASCII so no glyph is ever dropped from an export.
String _safeText(String input) => input
    .replaceAll('\u2014', '-')
    .replaceAll('\u2013', '-')
    .replaceAll('\u221e', 'No losses')
    .replaceAll('\u00d7', 'x')
    .replaceAll('\u2713', 'x')
    .replaceAll('\u2018', "'")
    .replaceAll('\u2019', "'")
    .replaceAll('\u201c', '"')
    .replaceAll('\u201d', '"');

pw.Widget _eyebrow(String text, {PdfColor color = _muted, double size = 7}) =>
    pw.Text(_safeText(text).toUpperCase(), style: _ts(font: _bold, size: size, color: color, letterSpacing: 1.1));

final RegExp _winAnsi = RegExp(r'^[\x20-\x7e\u00a3\u00a5\u20ac]+$');

String _money(Fmt fmt, num value, {bool signed = true, int decimals = 2}) {
  final symbol = currencyFor(fmt.currency).symbol;
  if (_winAnsi.hasMatch(symbol)) return fmt.money(value, signed: signed, decimals: decimals);
  return Fmt('USD').money(value, signed: signed, decimals: decimals).replaceFirst(r'$', '${fmt.currency} ');
}

PdfColor _tone(double value) => value > 0.004 ? _green : (value < -0.004 ? _red : _muted);
PdfColor _toneBright(double value) => value > 0.004 ? _greenBright : (value < -0.004 ? _redBright : _slate);

String _factor(AggregateStats s) {
  final pf = s.profitFactor;
  if (pf != null) return pf.toStringAsFixed(2);
  return s.grossWin > 0 ? 'No losses' : '-';
}

String _longDate(DateTime date) => '${kMonthNames[date.month - 1]} ${date.day}, ${date.year}';

({String label, String title, PdfColor color}) _ruleGroup(String key) => switch (key) {
      'entry' => (label: 'Entry rules', title: 'Entry rules', color: _green),
      'exit' => (label: 'Exit rules', title: 'Exit rules', color: _windowsBlue),
      'risk' => (label: 'Risk rules', title: 'Risk rules', color: _red),
      'manage' => (label: 'Management', title: 'Trade management', color: _violet),
      'nogo' => (label: 'No-go', title: 'Do not trade when', color: _amber),
      'mind' => (label: 'Mindset', title: 'Mindset rules', color: _teal),
      _ => (label: 'Review', title: 'Review after every trade', color: _slate),
    };

({PdfColor color, PdfColor bg, String label}) _outcomeStyle(TradeOutcome outcome) => switch (outcome) {
      TradeOutcome.win => (color: _green, bg: _winBg, label: 'Win'),
      TradeOutcome.loss => (color: _red, bg: _lossBg, label: 'Loss'),
      TradeOutcome.breakeven => (color: _slate, bg: _beBg, label: 'Breakeven'),
    };

// ------------------------------------------------------------------- assets

Future<pw.MemoryImage?> _loadLogo() async {
  try {
    final data = await rootBundle.load('assets/monogram_dark.png');
    return pw.MemoryImage(data.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

Future<Map<String, pw.MemoryImage>> _loadImages(
  Future<Uint8List?> Function(String url) read,
  Iterable<String> urls, {
  int limit = 24,
}) async {
  final out = <String, pw.MemoryImage>{};
  for (final url in urls) {
    if (url.isEmpty || out.containsKey(url)) continue;
    if (out.length >= limit) break;
    try {
      final bytes = await read(url);
      if (bytes != null && bytes.isNotEmpty) out[url] = pw.MemoryImage(bytes);
    } catch (_) {}
  }
  return out;
}

// ------------------------------------------------------------ shared pieces

pw.Document _doc(String title) => pw.Document(title: title, author: 'AS Works', creator: 'Vault Trade Journal');

pw.PageTheme _pageTheme() => pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(42, 34, 42, 42),
    );

pw.Widget _brandHeader({required String rightLabel, required pw.MemoryImage? logo}) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Container(
              width: 24,
              height: 24,
              decoration: pw.BoxDecoration(color: _ink, borderRadius: pw.BorderRadius.circular(6)),
              alignment: pw.Alignment.center,
              child: logo != null
                  ? pw.Padding(padding: const pw.EdgeInsets.all(3), child: pw.Image(logo, fit: pw.BoxFit.contain))
                  : pw.Text('VT', style: _ts(font: _bold, size: 7, color: _white)),
            ),
            pw.SizedBox(width: 8),
            pw.Text('VAULT TRADE', style: _ts(font: _bold, size: 9.6, color: _ink, letterSpacing: 1.35)),
            pw.Spacer(),
            pw.Text(rightLabel.toUpperCase(), style: _ts(font: _bold, size: 7, color: _muted, letterSpacing: 1.25)),
          ],
        ),
        pw.SizedBox(height: 9),
        pw.Container(height: 0.8, color: _line),
      ],
    );

pw.Widget _footer(pw.Context ctx, {required String left, required String right}) {
  final total = ctx.pagesCount;
  final label = total > 1 ? '$right · Page ${ctx.pageNumber} of $total' : right;
  return pw.Column(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Container(height: 0.8, color: _line),
      pw.SizedBox(height: 6),
      pw.Row(
        children: [
          pw.Expanded(child: pw.Text(_safeText(left), style: _ts(size: 7.4, color: _muted))),
          pw.Text(_safeText(label), style: _ts(size: 7.4, color: _muted)),
        ],
      ),
    ],
  );
}

pw.Widget _panel({
  required pw.Widget child,
  PdfColor fill = _white,
  PdfColor stroke = _line,
  double radius = 8,
  double pad = 14,
}) =>
    pw.Container(
      padding: pw.EdgeInsets.all(pad),
      decoration: pw.BoxDecoration(
        color: fill,
        border: pw.Border.all(color: stroke, width: 0.7),
        borderRadius: pw.BorderRadius.circular(radius),
      ),
      child: child,
    );

pw.Widget _pill(String text, PdfColor fg, PdfColor bg, {bool outline = false}) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: pw.BoxDecoration(
        color: outline ? null : bg,
        border: outline ? pw.Border.all(color: _line, width: 0.7) : null,
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Text(_safeText(text), style: _ts(font: _bold, size: 7.2, color: fg, letterSpacing: 0.4)),
    );

pw.Widget _statCard({
  required String label,
  required String value,
  required String sub,
  PdfColor valueColor = _ink,
  bool accent = false,
}) =>
    _panel(
      fill: accent ? _accentSoft : _soft,
      stroke: accent ? const PdfColor.fromInt(0xFFD6E4FF) : _line,
      radius: 6,
      pad: 9,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _eyebrow(label, color: accent ? _accent : _muted),
          pw.SizedBox(height: 5),
          pw.Text(_safeText(value), style: _ts(font: _monoBold, size: 11.5, color: valueColor)),
          pw.SizedBox(height: 3),
          pw.Text(_safeText(sub), style: _ts(size: 6.8, color: _muted, lineSpacing: 2)),
        ],
      ),
    );

pw.Widget _checkBox(bool done, {double size = 8.5}) => pw.Container(
      width: size,
      height: size,
      decoration: pw.BoxDecoration(
        color: done ? _teal : _white,
        border: pw.Border.all(color: done ? _teal : const PdfColor.fromInt(0xFFCBD5E1), width: 0.8),
        borderRadius: pw.BorderRadius.circular(2),
      ),
      child: done
          ? pw.CustomPaint(
              size: PdfPoint(size, size),
              painter: (PdfGraphics canvas, PdfPoint s) {
                canvas.moveTo(s.x * 0.22, s.y * 0.48);
                canvas.lineTo(s.x * 0.43, s.y * 0.28);
                canvas.lineTo(s.x * 0.8, s.y * 0.72);
                canvas.setStrokeColor(_white);
                canvas.setLineWidth(1.2);
                canvas.strokePath();
              },
            )
          : null,
    );

// --------------------------------------------------------------- trade sheet

int _filledShares(Trade trade) =>
    (trade.filledTargets ?? const <int>[]).where((v) => v > 0).fold<int>(0, (a, b) => a + b);

pw.Widget _priceStrip(Trade trade, Fmt fmt) {
  final targets = trade.takeProfits ?? const <double>[];
  final stop = trade.stopLoss;
  final risk = stop != null && stop > 0 && stop < trade.entryPrice ? trade.entryPrice - stop : null;
  final filled = _filledShares(trade);

  pw.Widget cell(String label, String value, String sub, PdfColor color, {bool first = false}) => pw.Expanded(
        child: pw.Padding(
          padding: pw.EdgeInsets.fromLTRB(first ? 10 : 9, 5, 9, 5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _eyebrow(label, size: 6.6),
              pw.SizedBox(height: 3),
              pw.Text(value, style: _ts(font: _monoBold, size: value.length > 14 ? 8 : 9.4, color: color)),
              if (sub.isNotEmpty) ...[
                pw.SizedBox(height: 1),
                pw.Text(sub, style: _ts(size: 6.4, color: _faint)),
              ],
            ],
          ),
        ),
      );

  return pw.Container(
    decoration: pw.BoxDecoration(color: _softAlt, borderRadius: pw.BorderRadius.circular(6)),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        cell('Entry', _money(fmt, trade.entryPrice, signed: false), trade.entryTime != null ? 'at ${trade.entryTime}' : '', _ink, first: true),
        pw.Container(width: 0.7, height: 33, color: _line),
        cell(
          'Stop loss',
          stop == null ? '-' : _money(fmt, stop, signed: false),
          risk != null ? '${_money(fmt, risk, signed: false)} risk' : 'No stop recorded',
          stop != null ? _red : _faint,
        ),
        pw.Container(width: 0.7, height: 33, color: _line),
        cell(
          targets.length > 1 ? 'Take profits' : 'Take profit',
          targets.isEmpty ? '-' : targets.map((t) => _money(fmt, t, signed: false)).join(' · '),
          filled > 0 ? '$filled shares filled' : '',
          targets.isNotEmpty ? _green : _faint,
        ),
      ],
    ),
  );
}

pw.Widget _tradeStatsRow(Trade trade, Fmt fmt) {
  final targets = trade.takeProfits ?? const <double>[];
  final stop = trade.stopLoss;
  final risk = stop != null && stop > 0 && stop < trade.entryPrice ? trade.entryPrice - stop : null;
  final high = targets.isEmpty ? null : targets.reduce(math.max);
  final targetR = risk != null && high != null ? (high - trade.entryPrice) / risk : null;
  final move = tradeMovePct(trade);
  final cells = <({String label, String value, PdfColor color})>[
    (label: 'Move', value: percent(move, 2), color: move >= 0.004 ? _green : (move < -0.004 ? _red : _ink)),
    (label: 'Captured', value: trade.percentage != null ? percent(trade.percentage!, 0) : '-', color: _ink),
    (label: 'Planned RR', value: (trade.rr == null || trade.rr!.isEmpty) ? '-' : trade.rr!, color: _ink),
    (label: 'Target R', value: targetR != null ? '${targetR.toStringAsFixed(2)}R' : '-', color: targetR != null && targetR >= 1 ? _green : _ink),
    (label: 'Shares', value: trade.shares != null ? '${trade.shares}' : '-', color: _ink),
  ];
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(vertical: 5),
    decoration: const pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _hairline, width: 0.7), bottom: pw.BorderSide(color: _hairline, width: 0.7)),
    ),
    child: pw.Row(
      children: [
        for (var i = 0; i < cells.length; i++) ...[
          if (i > 0) pw.Container(width: 0.7, height: 22, color: _hairline),
          pw.Expanded(
            child: pw.Padding(
              padding: pw.EdgeInsets.only(left: i == 0 ? 2 : 7, right: 4),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _eyebrow(cells[i].label, size: 6.6),
                  pw.SizedBox(height: 3),
                  pw.Text(cells[i].value, style: _ts(font: _monoBold, size: 8.6, color: cells[i].color)),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

pw.Widget _shotGrid(List<pw.MemoryImage> shots, {int columns = 2, double gap = 8, double? fixedHeight, double innerWidth = _contentWidth - 28}) {
  final colW = (innerWidth - gap * (columns - 1)) / columns;
  final h = fixedHeight ?? colW * 10 / 16;
  return pw.Wrap(
    spacing: gap,
    runSpacing: gap,
    children: [
      for (final img in shots)
        pw.Container(
          width: colW,
          height: h,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.7), borderRadius: pw.BorderRadius.circular(5)),
          child: pw.ClipRRect(horizontalRadius: 5, verticalRadius: 5, child: pw.Image(img, fit: pw.BoxFit.cover)),
        ),
    ],
  );
}

pw.Widget _tradePanel(Trade trade, Fmt fmt, Map<String, pw.MemoryImage> images, {String? headerLabel, int maxShots = 4}) {
  final outcome = _outcomeStyle(tradeOutcome(trade));
  final pnl = tradePnl(trade);
  final times = (trade.entryTime != null || trade.exitTime != null) ? '${trade.entryTime ?? '-'} to ${trade.exitTime ?? '-'}' : 'Times not recorded';
  final shots = <pw.MemoryImage>[
    for (final url in (trade.screenshots ?? const <String>[]))
      if (images[url] != null) images[url]!,
  ].take(maxShots).toList();
  final note = trade.notes.trim();

  return _panel(
    pad: 12,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (headerLabel != null) ...[
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(_safeText(trade.symbol), style: _ts(font: _bold, size: 13.5)),
              pw.SizedBox(width: 7),
              _pill(outcome.label.toUpperCase(), outcome.color, outcome.bg),
              if (trade.rr != null && trade.rr!.isNotEmpty) ...[
                pw.SizedBox(width: 5),
                _pill('RR ${trade.rr}', _muted, _white, outline: true),
              ],
              pw.Spacer(),
              pw.Text(_money(fmt, pnl), style: _ts(font: _monoBold, size: 13, color: outcome.color)),
            ],
          ),
          pw.SizedBox(height: 6),
          _eyebrow('$headerLabel · $times', size: 6.6),
          pw.SizedBox(height: 7),
        ],
        _priceStrip(trade, fmt),
        pw.SizedBox(height: 3),
        _tradeStatsRow(trade, fmt),
        pw.SizedBox(height: 8),
        _eyebrow('Notes'),
        pw.SizedBox(height: 4),
        pw.Text(
          note.isEmpty ? 'No notes recorded for this trade.' : _safeText(note),
          style: _ts(size: 8.5, color: note.isEmpty ? _faint : _body, lineSpacing: 2.4),
        ),
        if (shots.isNotEmpty) ...[
          pw.SizedBox(height: 10),
          _eyebrow('Screenshots · ${shots.length}'),
          pw.SizedBox(height: 6),
          _shotGrid(shots, innerWidth: _contentWidth - 28),
        ],
      ],
    ),
  );
}

Future<Uint8List> buildTradePdf(Trade trade, Fmt fmt, {required Future<Uint8List?> Function(String url) readScreenshot}) async {
  final logo = await _loadLogo();
  final shots = await _loadImages(readScreenshot, trade.screenshots ?? const <String>[], limit: 6);
  final images = <pw.MemoryImage>[
    for (final url in (trade.screenshots ?? const <String>[]))
      if (shots[url] != null) shots[url]!,
  ].take(6).toList();
  final outcome = _outcomeStyle(tradeOutcome(trade));
  final pnl = tradePnl(trade);
  final times = (trade.entryTime != null || trade.exitTime != null) ? '${trade.entryTime ?? '-'} to ${trade.exitTime ?? '-'}' : 'Times not recorded';
  final meta = '${dayTitle(trade.date)} · $times';
  final doc = _doc('Vault Trade - Trade - ${trade.symbol} - ${trade.date}');
  final colW = (_contentWidth - 28 - 8) / 2;

  doc.addPage(pw.MultiPage(
    pageTheme: _pageTheme(),
    header: (ctx) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 12), child: _brandHeader(rightLabel: 'Trading journal', logo: logo)),
    footer: (ctx) => _footer(ctx, left: 'Trading Journal · ${trade.symbol} · ${trade.date}', right: 'Made by AS Works'),
    build: (ctx) => [
      pw.SizedBox(height: 4),
      _eyebrow('Trading journal · Trade', color: _accent),
      pw.SizedBox(height: 6),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(_safeText(trade.symbol), style: _ts(font: _bold, size: 26)),
          pw.SizedBox(width: 10),
          _pill(outcome.label.toUpperCase(), outcome.color, outcome.bg),
          if (trade.rr != null && trade.rr!.isNotEmpty) ...[
            pw.SizedBox(width: 5),
            _pill('RR ${trade.rr}', _muted, _white, outline: true),
          ],
          pw.Spacer(),
          pw.Text(_money(fmt, pnl), style: _ts(font: _monoBold, size: 20, color: outcome.color)),
        ],
      ),
      pw.SizedBox(height: 5),
      pw.Text(meta, style: _ts(size: 9.5, color: _muted)),
      pw.SizedBox(height: 12),
      _panel(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _priceStrip(trade, fmt),
            pw.SizedBox(height: 4),
            _tradeStatsRow(trade, fmt),
            pw.SizedBox(height: 10),
            _eyebrow('Notes'),
            pw.SizedBox(height: 4),
            pw.Text(
              trade.notes.trim().isEmpty ? 'No notes recorded for this trade.' : _safeText(trade.notes.trim()),
              style: _ts(size: 8.5, color: trade.notes.trim().isEmpty ? _faint : _body, lineSpacing: 2.4),
            ),
          ],
        ),
      ),
      if (images.isNotEmpty) ...[
        pw.SizedBox(height: 12),
        _eyebrow('Screenshots · ${images.length}'),
        pw.SizedBox(height: 6),
        pw.Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final img in images)
              pw.Container(
                width: colW,
                height: colW * 10 / 16,
                decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.7), borderRadius: pw.BorderRadius.circular(5)),
                child: pw.ClipRRect(horizontalRadius: 5, verticalRadius: 5, child: pw.Image(img, fit: pw.BoxFit.cover)),
              ),
          ],
        ),
      ],
    ],
  ));
  return doc.save();
}

// -------------------------------------------------------- day log / period

Future<Uint8List> buildPeriodPdf({
  required String title,
  required List<Trade> trades,
  required Fmt fmt,
  String? dayKey,
  Future<Uint8List?> Function(String url)? readScreenshot,
}) async {
  final logo = await _loadLogo();
  final ordered = [...trades]..sort((a, b) => (a.entryTime ?? '99:99').compareTo(b.entryTime ?? '99:99'));
  final stats = aggregate(ordered);
  final isDay = dayKey != null;
  final heading = isDay ? dayTitle(dayKey) : title;
  final footerLeft = isDay ? 'Trading Journal · $heading' : 'Trading Journal · $title';
  final images = readScreenshot == null
      ? <String, pw.MemoryImage>{}
      : await _loadImages(readScreenshot, [for (final t in ordered) ...(t.screenshots ?? const <String>[])], limit: 24);
  final tally = '${ordered.length} trade${ordered.length == 1 ? '' : 's'} · ${stats.wins}W / ${stats.losses}L'
      '${stats.breakeven > 0 ? ' / ${stats.breakeven}BE' : ''}${isDay ? ' · oldest first' : ''}';
  final netColor = _tone(stats.net);
  final doc = _doc(isDay ? 'Vault Trade - Trading Day - $dayKey' : 'Vault Trade - $title');

  doc.addPage(pw.MultiPage(
    pageTheme: _pageTheme(),
    header: (ctx) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 12), child: _brandHeader(rightLabel: 'Trading journal', logo: logo)),
    footer: (ctx) => _footer(ctx, left: footerLeft, right: 'Made by AS Works'),
    build: (ctx) => [
      pw.SizedBox(height: 4),
      _eyebrow(isDay ? 'Trading journal · Day log' : 'Trading journal · Period report', color: _accent),
      pw.SizedBox(height: 6),
      pw.Text(_safeText(heading), style: _ts(font: _bold, size: isDay ? 22 : 20)),
      pw.SizedBox(height: 6),
      pw.Text(tally, style: _ts(size: 9.5, color: _muted, lineSpacing: 3)),
      pw.SizedBox(height: 12),
      if (ordered.isEmpty)
        pw.Text('No trades in this period.', style: _ts(size: 10, color: _muted))
      else ...[
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: _statCard(
                label: 'Net P&L',
                value: _money(fmt, stats.net),
                sub: isDay ? 'Session result' : 'Period result',
                valueColor: netColor,
                accent: true,
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: _statCard(
                label: 'Win rate',
                value: stats.count == 0 ? '-' : percent(stats.winRate, 0),
                sub: '${stats.wins} W · ${stats.losses} L · ${stats.breakeven} BE',
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(child: _statCard(label: 'Profit factor', value: _factor(stats), sub: 'Gross win ÷ gross loss')),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: _statCard(
                label: 'Total trades',
                value: '${stats.count}',
                sub: '${stats.count == 1 ? 'Trade' : 'Trades'} logged',
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          children: [
            _eyebrow('Trade log'),
            pw.Spacer(),
            pw.Text('${ordered.length} trade${ordered.length == 1 ? '' : 's'}', style: _ts(size: 7.4, color: _muted)),
          ],
        ),
        pw.SizedBox(height: 7),
        for (var i = 0; i < ordered.length; i++) ...[
          if (i > 0) pw.SizedBox(height: 10),
          _tradePanel(ordered[i], fmt, images, headerLabel: 'Trade ${i + 1} of ${ordered.length}'),
        ],
      ],
    ],
  ));
  return doc.save();
}

// ------------------------------------------------------------- playbook sheet

Future<Uint8List> buildPlaybookPdf(Strategy strategy, {required Future<Uint8List?> Function(String url) readScreenshot}) async {
  final logo = await _loadLogo();
  final images = await _loadImages(
    readScreenshot,
    [for (final s in strategy.screenshots) if (s.url.isNotEmpty) s.url],
    limit: 16,
  );
  final taken = _longDate(DateTime.now());
  final doc = _doc('Vault Trade - ${strategy.displayName} - Strategy');

  pw.Widget? ruleColumn(String key) {
    final items = numberedItems(strategy.ruleList(key).where((r) => r.trim().isNotEmpty).toList());
    if (items.isEmpty) return null;
    final group = _ruleGroup(key);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _eyebrow(group.title, color: group.color),
        pw.SizedBox(height: 6),
        for (final item in items)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(width: 18, child: pw.Text(item.n, style: _ts(font: _monoBold, size: 8, color: group.color))),
                pw.Expanded(child: pw.Text(_safeText(item.t), style: _ts(size: 8.6, color: _body, lineSpacing: 2))),
              ],
            ),
          ),
      ],
    );
  }

  pw.Widget? ruleRow(List<String> keys, int slots) {
    final cols = [for (final k in keys) ruleColumn(k)];
    if (cols.every((c) => c == null)) return null;
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < slots; i++) ...[
          if (i > 0) pw.SizedBox(width: 18),
          pw.Expanded(child: cols[i] ?? pw.SizedBox()),
        ],
      ],
    );
  }

  final profileRows = strategy.profile.where((r) => r.k.trim().isNotEmpty || r.v.trim().isNotEmpty).toList();
  final checklist = strategy.checklist.where((c) => c.trim().isNotEmpty).toList();
  final shots = strategy.screenshots.where((s) => images[s.url] != null).toList();

  final sections = <pw.Widget>[];
  sections.addAll([
    pw.SizedBox(height: 4),
    _eyebrow('Strategy', color: _accent),
    pw.SizedBox(height: 6),
    pw.Text(_safeText(strategy.displayName), style: _ts(font: _bold, size: 26)),
    pw.SizedBox(height: 7),
    pw.Text(
      strategy.thesis.trim().isEmpty ? 'No thesis written yet.' : _safeText(strategy.thesis.trim()),
      style: _ts(size: 10.2, color: strategy.thesis.trim().isEmpty ? _faint : _body, lineSpacing: 3),
    ),
    pw.SizedBox(height: 16),
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _eyebrow('Strategy profile'),
              pw.SizedBox(height: 6),
              if (profileRows.isEmpty)
                pw.Text('No profile filled in yet.', style: _ts(size: 8.6, color: _faint))
              else
                for (final row in profileRows)
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(vertical: 5),
                    decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _hairline, width: 0.7))),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Expanded(flex: 4, child: pw.Text(_safeText(row.k), style: _ts(size: 8.2, color: _muted))),
                        pw.SizedBox(width: 8),
                        pw.Expanded(flex: 5, child: pw.Text(_safeText(row.v), textAlign: pw.TextAlign.right, style: _ts(font: _bold, size: 8.4, color: _ink))),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        pw.SizedBox(width: 24),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _eyebrow('Pre-trade checklist', color: _teal),
              pw.SizedBox(height: 6),
              if (checklist.isEmpty)
                pw.Text('No checklist items yet.', style: _ts(size: 8.6, color: _faint))
              else
                for (final item in checklist)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 5),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Padding(padding: const pw.EdgeInsets.only(top: 1.5), child: _checkBox(false)),
                        pw.SizedBox(width: 7),
                        pw.Expanded(child: pw.Text(_safeText(item.trim()), style: _ts(size: 8.6, color: _body, lineSpacing: 2))),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ],
    ),
  ]);

  final r1 = ruleRow(['entry', 'exit', 'risk'], 3);
  if (r1 != null) sections.addAll([pw.SizedBox(height: 16), r1]);
  final r2 = ruleRow(['manage', 'nogo'], 2);
  if (r2 != null) sections.addAll([pw.SizedBox(height: 16), r2]);
  final r3 = ruleRow(['mind', 'review'], 2);
  if (r3 != null) sections.addAll([pw.SizedBox(height: 16), r3]);

  if (shots.isNotEmpty) {
    final colW = (_contentWidth - 12) / 2;
    final imageH = colW * 10 / 16;
    sections.addAll([
      pw.SizedBox(height: 18),
      _eyebrow('Reference screenshots'),
      pw.SizedBox(height: 7),
      pw.Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final shot in shots)
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: colW,
                  height: imageH,
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.7), borderRadius: pw.BorderRadius.circular(5)),
                  child: pw.ClipRRect(horizontalRadius: 5, verticalRadius: 5, child: pw.Image(images[shot.url]!, fit: pw.BoxFit.cover)),
                ),
                if (shot.caption.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(_safeText(shot.caption.trim()), style: _ts(font: _bold, size: 8.2, color: _body)),
                ],
              ],
            ),
        ],
      ),
    ]);
  }

  doc.addPage(pw.MultiPage(
    pageTheme: _pageTheme(),
    header: (ctx) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 12), child: _brandHeader(rightLabel: 'Playbook', logo: logo)),
    footer: (ctx) => _footer(ctx, left: 'Made with Vault Trade Journal', right: taken),
    build: (ctx) => sections,
  ));
  return doc.save();
}

// ------------------------------------------------------------ watchlist sheet

Future<Uint8List> buildWatchlistListPdf(
  List<WatchItem> items,
  Fmt fmt, {
  required Future<Uint8List?> Function(String url) readScreenshot,
}) =>
    _buildWatchlistPdf(items, fmt, readScreenshot, single: false);

Future<Uint8List> buildWatchItemPdf(
  WatchItem item,
  Fmt fmt, {
  required Future<Uint8List?> Function(String url) readScreenshot,
}) =>
    _buildWatchlistPdf([item], fmt, readScreenshot, single: true);

PdfColor _biasColor(String bias) {
  final b = bias.toLowerCase();
  if (b.startsWith('bull')) return _green;
  if (b.startsWith('bear')) return _red;
  return _slate;
}

pw.Widget _levelCell(String label, String value, {PdfColor color = _ink, bool first = false}) => pw.Expanded(
      child: pw.Padding(
        padding: pw.EdgeInsets.fromLTRB(first ? 10 : 9, 0, 9, 0),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _eyebrow(label, size: 6.4),
            pw.SizedBox(height: 4),
            pw.Text(value.trim().isEmpty ? '-' : _safeText(value.trim()), style: _ts(font: _monoBold, size: 9.6, color: color)),
          ],
        ),
      ),
    );

pw.Widget _watchStockPanel(WatchItem item, Fmt fmt, Map<String, pw.MemoryImage> images, {required bool showTitle}) {
  final shots = <pw.MemoryImage>[
    for (final url in item.screenshots)
      if (images[url] != null) images[url]!,
  ].take(6).toList();
  final done = item.triggers.where((t) => t.d).length;
  final biasColor = _biasColor(item.bias);
  final metaTop = showTitle
      ? [
          item.status,
          item.session,
        ].where((s) => s.trim().isNotEmpty).join(' · ')
      : [
          item.session,
          item.status,
          if (item.catalyst != 'None' && item.catalyst.trim().isNotEmpty) item.catalyst,
          if (item.reviewDate.trim().isNotEmpty) 'Review ${item.reviewDate.trim()}',
          if (item.pinned) 'Pinned',
        ].where((s) => s.isNotEmpty).join(' · ');
  final metaSub = [
    if (item.catalyst != 'None' && item.catalyst.trim().isNotEmpty) 'Catalyst · ${item.catalyst}',
    if (item.reviewDate.trim().isNotEmpty) 'Review · ${item.reviewDate.trim()}',
    if (item.pinned) 'Pinned',
  ].join(' · ');

  return _panel(
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (showTitle) ...[
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(_safeText(item.symbol), style: _ts(font: _bold, size: 14.5)),
              pw.SizedBox(width: 8),
              _pill(item.bias.toUpperCase(), biasColor, _white, outline: true),
              pw.Spacer(),
              pw.Text(metaTop.toUpperCase(), style: _ts(font: _bold, size: 7, color: _muted, letterSpacing: 1)),
            ],
          ),
          if (metaSub.isNotEmpty) ...[
            pw.SizedBox(height: 5),
            _eyebrow(metaSub, size: 6.4),
          ],
          pw.SizedBox(height: 9),
        ],
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 8),
          decoration: pw.BoxDecoration(color: _softAlt, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _levelCell('Entry', item.entry, first: true),
              pw.Container(width: 0.7, height: 28, color: _line),
              _levelCell('Stop', item.stop, color: item.stop.trim().isEmpty ? _faint : _red),
              pw.Container(width: 0.7, height: 28, color: _line),
              _levelCell('Take profit', item.target, color: item.target.trim().isEmpty ? _faint : _green),
              pw.Container(width: 0.7, height: 28, color: _line),
              _levelCell('Exit', item.exit, color: item.exit.trim().isEmpty ? _faint : _body),
            ],
          ),
        ),
        if (item.thesis.trim().isNotEmpty) ...[
          pw.SizedBox(height: 11),
          _eyebrow('Thesis', color: _accent),
          pw.SizedBox(height: 4),
          pw.Text(_safeText(item.thesis.trim()), style: _ts(size: 8.8, color: _body, lineSpacing: 2.6)),
        ],
        if (item.triggers.isNotEmpty) ...[
          pw.SizedBox(height: 11),
          _eyebrow('Waiting for · $done/${item.triggers.length}', color: _teal),
          pw.SizedBox(height: 5),
          for (final trigger in item.triggers)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Padding(padding: const pw.EdgeInsets.only(top: 1.5), child: _checkBox(trigger.d)),
                  pw.SizedBox(width: 7),
                  pw.Expanded(
                    child: pw.Text(
                      _safeText(trigger.t),
                      style: _ts(size: 8.6, color: trigger.d ? _muted : _body, lineSpacing: 2),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (item.notes.isNotEmpty) ...[
          pw.SizedBox(height: 11),
          _eyebrow('Notes · ${item.notes.length}'),
          pw.SizedBox(height: 5),
          for (final note in item.notes)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(timestamp(note.at), style: _ts(font: _mono, size: 6.6, color: _faint)),
                  pw.SizedBox(height: 2),
                  pw.Text(_safeText(note.text), style: _ts(size: 8.6, color: _body, lineSpacing: 2.2)),
                ],
              ),
            ),
        ],
        if (shots.isNotEmpty) ...[
          pw.SizedBox(height: 11),
          _eyebrow('Screenshots · ${shots.length}'),
          pw.SizedBox(height: 6),
          _shotGrid(shots, columns: 3, fixedHeight: 64, innerWidth: _contentWidth - 28),
        ],
      ],
    ),
  );
}

Future<Uint8List> _buildWatchlistPdf(
  List<WatchItem> input,
  Fmt fmt,
  Future<Uint8List?> Function(String url) readScreenshot, {
  required bool single,
}) async {
  final logo = await _loadLogo();
  final items = single ? input : _sortWatchList(input);
  final first = items.isNotEmpty ? items.first : null;
  final taken = _longDate(DateTime.now());
  final images = await _loadImages(readScreenshot, [for (final item in items) ...item.screenshots], limit: 48);
  final doc = _doc(single ? 'Vault Trade - Watchlist - ${first?.symbol ?? ''}' : 'Vault Trade - Watchlist');
  final footerLeft = single
      ? 'Watchlist · ${first?.symbol ?? ''} · $taken'
      : 'Watchlist · ${items.length} stock${items.length == 1 ? '' : 's'} · $taken';

  final sections = <pw.Widget>[
    pw.SizedBox(height: 4),
    _eyebrow(single ? 'Watchlist stock' : 'Market prep'),
    pw.SizedBox(height: 6),
  ];

  if (single && first != null) {
    final meta = [
      first.session,
      first.status,
      if (first.catalyst != 'None' && first.catalyst.trim().isNotEmpty) first.catalyst,
      if (first.reviewDate.trim().isNotEmpty) 'Review ${first.reviewDate.trim()}',
      if (first.pinned) 'Pinned',
    ].where((s) => s.isNotEmpty).join(' · ');
    sections.addAll([
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(_safeText(first.symbol), style: _ts(font: _bold, size: 24)),
          pw.SizedBox(width: 10),
          _pill(first.bias.toUpperCase(), _biasColor(first.bias), _white, outline: true),
        ],
      ),
      pw.SizedBox(height: 6),
      pw.Text(_safeText(meta), style: _ts(size: 9.5, color: _muted)),
    ]);
  } else {
    sections.addAll([
      pw.Text('Watchlist', style: _ts(font: _bold, size: 24)),
      pw.SizedBox(height: 5),
      pw.Text('The names you are stalking, trading or holding.', style: _ts(size: 9.8, color: _muted)),
      pw.SizedBox(height: 12),
      _summaryStrip(items),
    ]);
  }

  sections.add(pw.SizedBox(height: 12));
  if (items.isEmpty) {
    sections.add(pw.Text('No stocks on the watchlist yet.', style: _ts(size: 10, color: _muted)));
  } else {
    for (final item in items) {
      sections.add(_watchStockPanel(item, fmt, images, showTitle: !single));
      sections.add(pw.SizedBox(height: 10));
    }
  }

  doc.addPage(pw.MultiPage(
    pageTheme: _pageTheme(),
    header: (ctx) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 12), child: _brandHeader(rightLabel: 'Watchlist', logo: logo)),
    footer: (ctx) => _footer(ctx, left: footerLeft, right: 'Made by AS Works'),
    build: (ctx) => sections,
  ));
  return doc.save();
}

List<WatchItem> _sortWatchList(List<WatchItem> items) {
  final out = [...items];
  out.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    final rd = a.reminderDate.compareTo(b.reminderDate);
    return rd != 0 ? rd : a.symbol.compareTo(b.symbol);
  });
  return out;
}

pw.Widget _summaryStrip(List<WatchItem> items) {
  String statusOf(String status) => kWatchStatuses.contains(status) ? status : kWatchStatuses.first;
  int countOf(String status) => items.where((w) => statusOf(w.status) == status).length;
  pw.Widget cell(String label, String value, {bool first = false}) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: pw.BoxDecoration(
            border: first ? null : const pw.Border(left: pw.BorderSide(color: _line, width: 0.7)),
          ),
          child: pw.Column(
            children: [
              _eyebrow(label, size: 6.2),
              pw.SizedBox(height: 4),
              pw.Text(value, style: _ts(font: _monoBold, size: 11.5)),
            ],
          ),
        ),
      );
  return _panel(
    fill: _soft,
    radius: 6,
    pad: 0,
    child: pw.Row(
      children: [
        cell('Stocks', '${items.length}', first: true),
        for (final status in kWatchStatuses) cell(status, '${countOf(status)}'),
      ],
    ),
  );
}

String? parseSlotLabel(WatchItem item) {
  final date = item.reminderDate.trim();
  final time = item.reminderTime.trim();
  if (date.isEmpty || time.isEmpty) return null;
  return '$date at $time${item.reminderNote.trim().isEmpty ? '' : ' · ${item.reminderNote.trim()}'}';
}

// ------------------------------------------------------------ analysis sheet

pw.Widget _kpiCard(AnalysisKpi kpi) {
  final color = switch (kpi.tone) {
    'pos' => _green,
    'neg' => _red,
    _ => _ink,
  };
  return _panel(
    fill: _soft,
    radius: 6,
    pad: 9,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _eyebrow(kpi.label, size: 6.4),
        pw.SizedBox(height: 5),
        pw.Text(_safeText(kpi.value), style: _ts(font: _monoBold, size: 12.5, color: color)),
        pw.SizedBox(height: 3),
        pw.Text(_safeText(kpi.sub), style: _ts(size: 6.9, color: _muted, lineSpacing: 2)),
      ],
    ),
  );
}

pw.Widget _equityPanel(AnalysisModel model, Fmt fmt) {
  final points = model.equity;
  final lastTone = _tone(model.equityEnd);
  final inner = _contentWidth - 24;
  const chartH = 138.0;
  final header = pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Equity curve', style: _ts(font: _bold, size: 10.5)),
            pw.SizedBox(height: 2),
            pw.Text('Cumulative P&L, trade by trade', style: _ts(size: 7.4, color: _muted)),
          ],
        ),
      ),
      pw.Text('Ends at ${_money(fmt, model.equityEnd)}', style: _ts(font: _monoBold, size: 9, color: lastTone)),
    ],
  );
  if (model.count == 0) {
    return _panel(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          header,
          pw.SizedBox(height: 10),
          pw.Text('No trades in this period yet.', style: _ts(size: 9, color: _muted)),
        ],
      ),
    );
  }
  final values = points.map((p) => p.value).toList();
  final lo = math.min(0.0, values.reduce(math.min));
  final hi = math.max(0.0, values.reduce(math.max));
  final span = (hi - lo).abs() < 0.01 ? 1.0 : hi - lo;
  const left = 34.0;
  const top = 132.0;
  const bottom = 46.0;
  const ddTop = 34.0;
  const ddBottom = 8.0;
  double yOf(double v) => bottom + (v - lo) / span * (top - bottom);
  final maxDd = math.min(0.0, model.maxDrawdown);
  double ddY(double dd) => maxDd.abs() < 0.0001 ? ddTop : ddTop - (dd / maxDd).clamp(0.0, 1.0) * (ddTop - ddBottom);
  final lineColor = _toneBright(model.equityEnd);
  final areaColor = model.equityEnd < -0.004 ? _areaRed : _areaGreen;
  final guideColor = const PdfColor.fromInt(0xFFE2E8F0);
  final zeroColor = const PdfColor.fromInt(0xFFCBD5E1);
  final zeroY = yOf(0);

  return _panel(
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        header,
        pw.SizedBox(height: 8),
        pw.CustomPaint(
          size: PdfPoint(inner, chartH),
          painter: (PdfGraphics canvas, PdfPoint size) {
            final w = size.x;
            final rr = w - 6;
            double xAt(int i) => points.length <= 1 ? (left + rr) / 2 : left + i / (points.length - 1) * (rr - left);
            // Horizontal guides: zero, high and low.
            for (final gy in [yOf(hi), zeroY, yOf(lo)]) {
              canvas.setStrokeColor(gy == zeroY ? zeroColor : guideColor);
              canvas.setLineWidth(gy == zeroY ? 0.8 : 0.5);
              canvas.moveTo(left, gy);
              canvas.lineTo(rr, gy);
              canvas.strokePath();
            }
            // Equity area.
            canvas.setFillColor(areaColor);
            canvas.moveTo(xAt(0), zeroY);
            for (var i = 0; i < points.length; i++) {
              canvas.lineTo(xAt(i), yOf(points[i].value));
            }
            canvas.lineTo(xAt(points.length - 1), zeroY);
            canvas.fillPath();
            // Equity line.
            canvas.setStrokeColor(lineColor);
            canvas.setLineWidth(1.7);
            canvas.moveTo(xAt(0), yOf(points[0].value));
            for (var i = 1; i < points.length; i++) {
              canvas.lineTo(xAt(i), yOf(points[i].value));
            }
            canvas.strokePath();
            // Last point.
            final lx = xAt(points.length - 1);
            final ly = yOf(points.last.value);
            canvas.setFillColor(lineColor);
            canvas.drawRect(lx - 2, ly - 2, 4, 4);
            canvas.fillPath();
            // Drawdown strip.
            canvas.setFillColor(const PdfColor.fromInt(0xFFFADADA));
            canvas.moveTo(xAt(0), ddTop);
            for (var i = 0; i < points.length; i++) {
              canvas.lineTo(xAt(i), ddY(points[i].drawdown));
            }
            canvas.lineTo(xAt(points.length - 1), ddTop);
            canvas.fillPath();
            canvas.setStrokeColor(_redBright);
            canvas.setLineWidth(1);
            canvas.moveTo(xAt(0), ddY(points[0].drawdown));
            for (var i = 1; i < points.length; i++) {
              canvas.lineTo(xAt(i), ddY(points[i].drawdown));
            }
            canvas.strokePath();
          },
        ),
        pw.SizedBox(height: 4),
        pw.Row(
          children: [
            _eyebrow('Drawdown · worst ${_money(fmt, model.maxDrawdown)}', color: _red, size: 6.4),
            pw.Spacer(),
            pw.Text(
              points.first.date.isEmpty ? '' : '${shortDate(points.first.date)} to ${shortDate(points.last.date)}',
              style: _ts(font: _mono, size: 6.4, color: _faint),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _outcomePanel(AnalysisModel model) {
  final stats = model.stats;
  final total = stats.count;
  const size = 74.0;
  const radius = 29.0;
  final slices = <({double value, PdfColor color})>[
    (value: stats.wins.toDouble(), color: _greenBright),
    (value: stats.losses.toDouble(), color: _redBright),
    (value: stats.breakeven.toDouble(), color: const PdfColor.fromInt(0xFFCBD5E1)),
  ];
  final legend = <({String label, int value, PdfColor color})>[
    (label: 'Wins', value: stats.wins, color: _greenBright),
    (label: 'Losses', value: stats.losses, color: _redBright),
    (label: 'Breakeven', value: stats.breakeven, color: const PdfColor.fromInt(0xFFCBD5E1)),
  ];

  return _panel(
    pad: 12,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Outcome mix', style: _ts(font: _bold, size: 10.5)),
        pw.SizedBox(height: 2),
        pw.Text('Every trade in range', style: _ts(size: 7.4, color: _muted)),
        pw.SizedBox(height: 10),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Stack(
              alignment: pw.Alignment.center,
              children: [
                pw.CustomPaint(
                  size: const PdfPoint(size, size),
                  painter: (PdfGraphics canvas, PdfPoint s) {
                    final cx = s.x / 2;
                    final cy = s.y / 2;
                    const steps = 48;
                    if (total == 0) {
                      canvas.setStrokeColor(const PdfColor.fromInt(0xFFE2E8F0));
                      canvas.setLineWidth(9);
                      for (var i = 0; i <= steps; i++) {
                        final theta = i / steps * 2 * math.pi;
                        final px = cx + radius * math.sin(theta);
                        final py = cy + radius * math.cos(theta);
                        if (i == 0) {
                          canvas.moveTo(px, py);
                        } else {
                          canvas.lineTo(px, py);
                        }
                      }
                      canvas.strokePath();
                      return;
                    }
                    var cursor = 0.0;
                    for (final slice in slices) {
                      if (slice.value <= 0) continue;
                      final fraction = slice.value / total;
                      final gap = total > 1 ? 0.03 : 0.0;
                      final start = -cursor * 2 * math.pi - gap / 2;
                      final end = -(cursor + fraction) * 2 * math.pi + gap / 2;
                      canvas.setStrokeColor(slice.color);
                      canvas.setLineWidth(9);
                      for (var i = 0; i <= steps; i++) {
                        final theta = start + (end - start) * i / steps;
                        final px = cx + radius * math.sin(theta);
                        final py = cy + radius * math.cos(theta);
                        if (i == 0) {
                          canvas.moveTo(px, py);
                        } else {
                          canvas.lineTo(px, py);
                        }
                      }
                      canvas.strokePath();
                      cursor += fraction;
                    }
                    // Inner hole mask so the ring reads as a donut.
                    canvas.setFillColor(_white);
                    canvas.drawEllipse(cx, cy, radius - 4.5, radius - 4.5);
                    canvas.fillPath();
                  },
                ),
                pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    pw.Text(total == 0 ? '-' : percent(stats.winRate, 0), style: _ts(font: _monoBold, size: 13, color: _ink)),
                    pw.SizedBox(height: 1),
                    _eyebrow('Win rate', size: 5.6),
                  ],
                ),
              ],
            ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              child: pw.Column(
                children: [
                  for (final row in legend)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 6),
                      child: pw.Row(
                        children: [
                          pw.Container(width: 7, height: 7, decoration: pw.BoxDecoration(color: row.color, borderRadius: pw.BorderRadius.circular(2))),
                          pw.SizedBox(width: 6),
                          pw.Expanded(child: pw.Text(row.label, style: _ts(size: 8.2, color: _body))),
                          pw.Text('${row.value}', style: _ts(font: _monoBold, size: 8.4)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _streaksPanel(AnalysisModel model) {
  final s = model.streaks;
  pw.Widget stat(String label, String value, {PdfColor color = _ink}) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: pw.BoxDecoration(color: _softAlt, borderRadius: pw.BorderRadius.circular(5)),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _eyebrow(label, size: 6.2),
            pw.SizedBox(height: 4),
            pw.Text(_safeText(value), style: _ts(font: _monoBold, size: 12, color: color)),
          ],
        ),
      );
  PdfColor toneOf(String outcome) => outcome == 'win' ? _greenBright : (outcome == 'loss' ? _redBright : const PdfColor.fromInt(0xFFCBD5E1));

  return _panel(
    pad: 12,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Streaks & rhythm', style: _ts(font: _bold, size: 10.5)),
        pw.SizedBox(height: 2),
        pw.Text('Last 20 trades, oldest to newest', style: _ts(size: 7.4, color: _muted)),
        pw.SizedBox(height: 9),
        if (s.outcomes.isEmpty)
          pw.Text('No trades in range yet.', style: _ts(size: 8.4, color: _faint))
        else
          pw.Wrap(
            spacing: 3,
            runSpacing: 3,
            children: [
              for (final outcome in s.outcomes)
                pw.Container(width: 9, height: 9, decoration: pw.BoxDecoration(color: toneOf(outcome), borderRadius: pw.BorderRadius.circular(2))),
            ],
          ),
        pw.SizedBox(height: 10),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: stat('Best win streak', '${s.bestWin}W', color: _green)),
            pw.SizedBox(width: 8),
            pw.Expanded(child: stat('Worst loss streak', '${s.worstLoss}L', color: s.worstLoss > 0 ? _red : _ink)),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: stat('Current streak', s.currentLabel, color: s.currentTone == 'pos' ? _cyan : (s.currentTone == 'neg' ? _red : _ink)),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(child: stat('Avg win streak', s.avgWin)),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _bucketPanel(String title, String subtitle, List<BucketRow> rows, String note, Fmt fmt) {
  const colW = (_contentWidth - 10) / 2;
  const inner = colW - 24;
  const labelW = 44.0;
  const rightW = 58.0;
  const trackW = inner - labelW - 6 - 6 - rightW;
  return _panel(
    pad: 12,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(_safeText(title), style: _ts(font: _bold, size: 10.5)),
        pw.SizedBox(height: 2),
        pw.Text(_safeText(subtitle), style: _ts(size: 7.4, color: _muted)),
        pw.SizedBox(height: 9),
        for (final row in rows)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Row(
              children: [
                pw.SizedBox(width: labelW, child: pw.Text(_safeText(row.label), style: _ts(size: 7.8, color: _body))),
                pw.SizedBox(width: 6),
                pw.Container(
                  width: trackW,
                  height: 6,
                  decoration: pw.BoxDecoration(color: _hairline, borderRadius: pw.BorderRadius.circular(3)),
                  child: row.barPct <= 0
                      ? null
                      : pw.Align(
                          alignment: pw.Alignment.centerLeft,
                          child: pw.Container(
                            width: math.max(2.0, trackW * (row.barPct / 100).clamp(0.0, 1.0)),
                            height: 6,
                            decoration: pw.BoxDecoration(color: row.count == 0 ? _line : _toneBright(row.net), borderRadius: pw.BorderRadius.circular(3)),
                          ),
                        ),
                ),
                pw.SizedBox(width: 6),
                pw.SizedBox(
                  width: rightW,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(row.count == 0 ? '-' : _money(fmt, row.net, decimals: 0), style: _ts(font: _monoBold, size: 7.2, color: row.count == 0 ? _faint : _tone(row.net))),
                      pw.Text(
                        row.count == 0 ? '0 trades' : '${percent(row.winRate, 0)} · ${row.count} tr',
                        style: _ts(size: 6, color: _faint),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        pw.SizedBox(height: 2),
        pw.Text(_safeText(note), style: _ts(size: 7.1, color: _muted, lineSpacing: 2)),
      ],
    ),
  );
}

pw.Widget _monthsPanel(AnalysisModel model, Fmt fmt) {
  final months = model.months;
  final maxAbs = months.isEmpty ? 1.0 : months.map((m) => m.net.abs()).reduce(math.max).clamp(1.0, double.infinity);
  return _panel(
    pad: 12,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Month by month', style: _ts(font: _bold, size: 10.5)),
                  pw.SizedBox(height: 2),
                  pw.Text(_safeText(model.monthSubtitle), style: _ts(size: 7.4, color: _muted)),
                ],
              ),
            ),
            if (model.bestMonthLabel.isNotEmpty && model.bestMonthLabel != '—')
              _pill(_safeText(model.bestMonthLabel), _green, _winBg),
          ],
        ),
        pw.SizedBox(height: 10),
        if (months.isEmpty)
          pw.Text('No months with trades in this range.', style: _ts(size: 8.4, color: _faint))
        else
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              for (final m in months)
                pw.Expanded(
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      if (m.net.abs() >= 0.005)
                        pw.Text(
                          _money(fmt, m.net, decimals: 0),
                          style: _ts(font: _monoBold, size: 5.8, color: _tone(m.net)),
                        ),
                      pw.SizedBox(height: 3),
                      pw.Container(
                        width: 16,
                        height: 3 + 48 * (m.net.abs() / maxAbs),
                        decoration: pw.BoxDecoration(
                          color: m.net.abs() < 0.005 ? const PdfColor.fromInt(0xFFCBD5E1) : (m.best ? _cyan : _toneBright(m.net)),
                          borderRadius: pw.BorderRadius.circular(2),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(_safeText(m.label), style: _ts(font: _mono, size: 6.6, color: _muted)),
                    ],
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}

pw.Widget _rPanel(AnalysisModel model) {
  const panelW = 200.0;
  const barColors = [
    PdfColor.fromInt(0xFFF05252),
    PdfColor.fromInt(0xFFF59E0B),
    PdfColor.fromInt(0xFF34D399),
    PdfColor.fromInt(0xFF10B981),
    PdfColor.fromInt(0xFF047857),
  ];
  final maxPct = model.rBuckets.isEmpty ? 1.0 : model.rBuckets.map((b) => b.pct).reduce(math.max).clamp(0.0001, 1.0);
  return pw.SizedBox(
    width: panelW,
    child: _panel(
      pad: 12,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('R-multiple distribution', style: _ts(font: _bold, size: 10.5)),
          pw.SizedBox(height: 2),
          pw.Text('Result measured in units of risk', style: _ts(size: 7.4, color: _muted)),
          pw.SizedBox(height: 10),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < model.rBuckets.length; i++) ...[
                if (i > 0) pw.SizedBox(width: 4),
                pw.Expanded(
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Text(
                        model.rBuckets[i].count == 0 ? '' : '${model.rBuckets[i].count}',
                        style: _ts(font: _monoBold, size: 6.6, color: i == 4 ? _green : (i == 0 ? _red : _ink)),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Container(
                        width: 14,
                        height: model.rBuckets[i].count == 0 ? 1.5 : 3 + 40 * (model.rBuckets[i].pct / maxPct),
                        decoration: pw.BoxDecoration(
                          color: model.rBuckets[i].count == 0
                              ? const PdfColor.fromInt(0xFFE2E8F0)
                              : barColors[i.clamp(0, barColors.length - 1)],
                          borderRadius: pw.BorderRadius.circular(2),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        _safeText(model.rBuckets[i].label.replaceAll('R', '')),
                        textAlign: pw.TextAlign.center,
                        style: _ts(font: _mono, size: 5.8, color: _muted),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Text(_safeText(model.rNote), style: _ts(size: 7.1, color: _muted, lineSpacing: 2)),
        ],
      ),
    ),
  );
}

pw.Widget _leaderPanel(AnalysisModel model, Fmt fmt) {
  pw.Widget headCell(String label, {double? width, pw.TextAlign? align, bool expand = false}) {
    final child = _eyebrow(label, size: 6.2);
    if (expand) return pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(left: 6), child: child));
    return pw.SizedBox(
      width: width,
      child: pw.Text(
        label.toUpperCase(),
        textAlign: align ?? pw.TextAlign.left,
        style: _ts(font: _bold, size: 6.2, color: _muted, letterSpacing: 1.1),
      ),
    );
  }

  return _panel(
    pad: 12,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Symbol leaderboard', style: _ts(font: _bold, size: 10.5)),
                pw.SizedBox(height: 2),
                pw.Text(
                  model.leaders.isEmpty
                      ? 'Where the profit comes from'
                      : 'Where the profit comes from · ${model.totalSymbols} symbol${model.totalSymbols == 1 ? '' : 's'}',
                  style: _ts(size: 7.4, color: _muted),
                ),
              ],
            ),
            pw.Spacer(),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Row(
          children: [
            headCell('Symbol', width: 42),
            headCell('Share of profit', expand: true),
            headCell('Trades', width: 36, align: pw.TextAlign.right),
            headCell('Win', width: 34, align: pw.TextAlign.right),
            headCell('Net', width: 58, align: pw.TextAlign.right),
          ],
        ),
        pw.SizedBox(height: 5),
        pw.Container(height: 0.7, color: _line),
        if (model.leaders.isEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8),
            child: pw.Text('No symbols traded in this period.', style: _ts(size: 8.4, color: _faint)),
          )
        else
          for (final row in model.leaders)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 5),
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _hairline, width: 0.7))),
              child: pw.Row(
                children: [
                  pw.SizedBox(width: 42, child: pw.Text(_safeText(row.symbol), style: _ts(font: _monoBold, size: 8))),
                  pw.Expanded(
                    child: pw.Padding(
                      padding: const pw.EdgeInsets.only(left: 6, right: 8),
                      child: pw.Container(
                        height: 5,
                        decoration: pw.BoxDecoration(color: _hairline, borderRadius: pw.BorderRadius.circular(3)),
                        child: pw.Align(
                          alignment: pw.Alignment.centerLeft,
                          child: pw.Container(
                            width: math.max(2.0, 60 * (row.barPct / 100).clamp(0.0, 1.0)),
                            height: 5,
                            decoration: pw.BoxDecoration(
                              color: _toneBright(row.net),
                              borderRadius: pw.BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 36, child: pw.Text('${row.count}', textAlign: pw.TextAlign.right, style: _ts(font: _mono, size: 7.6, color: _muted))),
                  pw.SizedBox(width: 34, child: pw.Text(percent(row.winRate, 0), textAlign: pw.TextAlign.right, style: _ts(font: _mono, size: 7.6, color: _muted))),
                  pw.SizedBox(width: 58, child: pw.Text(_money(fmt, row.net, decimals: 0), textAlign: pw.TextAlign.right, style: _ts(font: _monoBold, size: 7.8, color: _tone(row.net)))),
                ],
              ),
            ),
      ],
    ),
  );
}

Future<Uint8List> buildAnalysisPdf(AnalysisModel model, Fmt fmt) async {
  final logo = await _loadLogo();
  final taken = _longDate(DateTime.now());
  final doc = _doc('Vault Trade - All-Time Analysis - ${model.range.label}');
  final intro = model.range == AnalysisRange.all
      ? 'Every trade you have ever recorded, distilled into edge, risk, rhythm and where your money is made.'
      : 'The last ${model.range.label.toLowerCase()} of trading, distilled into edge, risk, rhythm and where your money is made.';
  final tip = model.edgeLabel.trim().isEmpty ? null : model.edgeLabel.trim();
  final edgeText = tip == null ? null : (tip.length > 74 ? '${tip.substring(0, 74)}…' : tip);

  final sections = <pw.Widget>[
    pw.SizedBox(height: 4),
    _eyebrow('Lifetime performance'),
    pw.SizedBox(height: 6),
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text('All-Time Analysis', style: _ts(font: _bold, size: 24)),
        if (edgeText != null) ...[
          pw.SizedBox(width: 10),
          _pill(_safeText(edgeText).toUpperCase(), _cyan, _cyanBg),
        ],
      ],
    ),
    pw.SizedBox(height: 7),
    pw.Text(_safeText(intro), style: _ts(size: 9.8, color: _body, lineSpacing: 2.6)),
    pw.SizedBox(height: 12),
    _panel(
      fill: _soft,
      radius: 6,
      pad: 10,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _eyebrow('Showing'),
          pw.SizedBox(height: 4),
          pw.Text(_safeText(model.showing), style: _ts(font: _bold, size: 11)),
        ],
      ),
    ),
    pw.SizedBox(height: 10),
  ];

  for (var row = 0; row < 3; row++) {
    sections.add(pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (var col = 0; col < 4; col++) ...[
          if (col > 0) pw.SizedBox(width: 8),
          pw.Expanded(
            child: row * 4 + col < model.kpis.length ? _kpiCard(model.kpis[row * 4 + col]) : pw.SizedBox(),
          ),
        ],
      ],
    ));
    sections.add(pw.SizedBox(height: 8));
  }

  sections.addAll([
    pw.SizedBox(height: 2),
    _equityPanel(model, fmt),
    pw.SizedBox(height: 10),
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(width: 196, child: _outcomePanel(model)),
        pw.SizedBox(width: 10),
        pw.Expanded(child: _streaksPanel(model)),
      ],
    ),
    pw.SizedBox(height: 10),
    _monthsPanel(model, fmt),
    pw.SizedBox(height: 10),
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: _bucketPanel('Day of week', 'Net P&L per weekday', model.weekdays, model.weekdayNote, fmt)),
        pw.SizedBox(width: 10),
        pw.Expanded(child: _bucketPanel('Time of day', 'Net P&L per session block', model.timeRows, model.timeNote, fmt)),
      ],
    ),
    pw.SizedBox(height: 10),
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _rPanel(model),
        pw.SizedBox(width: 10),
        pw.Expanded(child: _leaderPanel(model, fmt)),
      ],
    ),
    pw.SizedBox(height: 12),
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < model.insights.length; i++) ...[
          if (i > 0) pw.SizedBox(width: 8),
          pw.Expanded(child: _insightCard(model.insights[i])),
        ],
      ],
    ),
    pw.SizedBox(height: 10),
    pw.Text(
      'Currency labels only; amounts are not converted. Generated with Vault Trade Journal.',
      style: _ts(size: 6.8, color: _faint),
    ),
  ]);

  doc.addPage(pw.MultiPage(
    pageTheme: _pageTheme(),
    header: (ctx) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 12), child: _brandHeader(rightLabel: 'All-time analysis', logo: logo)),
    footer: (ctx) => _footer(ctx, left: 'All-Time Analysis · ${model.range.label} · $taken', right: 'Made by AS Works'),
    build: (ctx) => sections,
  ));
  return doc.save();
}

pw.Widget _insightCard(({String tag, String title, String body, String tone}) insight) {
  final color = switch (insight.tone) {
    'green' => _green,
    'gold' => _amber,
    'neg' || 'red' => _red,
    _ => _cyan,
  };
  final bg = switch (insight.tone) {
    'green' => _winBg,
    'gold' => _amberBg,
    'neg' || 'red' => _lossBg,
    _ => _cyanBg,
  };
  return _panel(
    fill: _soft,
    radius: 7,
    pad: 9,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: pw.BoxDecoration(color: bg, borderRadius: pw.BorderRadius.circular(3)),
          child: pw.Text(_safeText(insight.tag).toUpperCase(), style: _ts(font: _bold, size: 6, color: color, letterSpacing: 0.8)),
        ),
        pw.SizedBox(height: 5),
        pw.Text(_safeText(insight.title), style: _ts(font: _bold, size: 8.8, color: _ink, lineSpacing: 2)),
        pw.SizedBox(height: 3),
        pw.Text(_safeText(insight.body), style: _ts(size: 7.2, color: _body, lineSpacing: 2.2)),
      ],
    ),
  );
}
