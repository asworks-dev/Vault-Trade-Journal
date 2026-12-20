// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/format.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import 'ui.dart';

/// Trade summary shown when a chart dot, bar or streak square is selected.
/// Title Case labels and mono values match the fact grids elsewhere; the whole
/// card opens the full trade ticket.
class TradePeekCard extends StatelessWidget {
  const TradePeekCard({
    super.key,
    required this.trade,
    required this.fmt,
    required this.index,
    required this.total,
    required this.pnl,
    required this.onOpen,
    this.caption,
  });

  final Trade trade;
  final Fmt fmt;
  final int index;
  final int total;
  final double pnl;
  final VoidCallback onOpen;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final outcome = tradeOutcome(trade);
    final tone = pnlColor(context, pnl);
    final targets = trade.takeProfits ?? const <double>[];
    final stop = trade.stopLoss;
    final target = targets.isEmpty ? null : targets.reduce(math.max);
    final risk = stop != null && stop > 0 && stop < trade.entryPrice ? trade.entryPrice - stop : null;
    final r = risk != null && target != null ? (target - trade.entryPrice) / risk : null;
    final when = [shortDate(trade.date), trade.entryTime, trade.exitTime].where((s) => s != null && s.isNotEmpty).join(' · ');
    final move = tradeMovePct(trade);
    final note = trade.notes.trim();
    final icon = outcome == TradeOutcome.win
        ? Icons.trending_up_rounded
        : (outcome == TradeOutcome.loss ? Icons.trending_down_rounded : Icons.trending_flat_rounded);

    return Pressable(
      onTap: onOpen,
      semanticLabel: 'Trade $index of $total, ${trade.symbol}, ${fmt.money(pnl)}${caption == null ? '' : ', $caption'}. Open trade.',
      excludeSemantics: true,
      pressedScale: 0.985,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(13, 11, 11, 11),
        decoration: BoxDecoration(
          color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.7) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Trade $index of $total', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.muted, height: 1.2)),
                const Spacer(),
                Pill(
                  label: outcomeLabel(outcome),
                  fg: tone,
                  bg: tone.withValues(alpha: 0.14),
                  fontSize: 9.5,
                  height: 20,
                  padding: 7,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 18, color: tone),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trade.symbol, style: context.mono(size: 15.5, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1)),
                      const SizedBox(height: 2),
                      Text(when, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono(size: 9.5, weight: FontWeight.w500, color: p.muted, height: 1.2)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(fmt.money(pnl), style: context.mono(size: 15, weight: FontWeight.w800, color: tone, letterSpacing: -0.2, height: 1.1)),
                    const SizedBox(height: 2),
                    Text(r == null ? '—' : '${r.toStringAsFixed(2)}R', style: context.mono(size: 9.5, weight: FontWeight.w600, color: p.muted, height: 1.2)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(9), border: Border.all(color: p.border)),
              child: Column(
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _MiniDetail(label: 'Entry', value: fmt.money(trade.entryPrice, signed: false)),
                        Container(width: 1, color: p.border),
                        _MiniDetail(label: 'Stop loss', value: stop == null ? '—' : fmt.money(stop, signed: false)),
                      ],
                    ),
                  ),
                  Container(height: 1, color: p.border),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _MiniDetail(label: 'Take profits', value: targets.isEmpty ? '—' : targets.map((t) => fmt.money(t, signed: false)).join(' · ')),
                        Container(width: 1, color: p.border),
                        _MiniDetail(label: 'Move · captured', value: '${percent(move, 2)}${trade.percentage == null ? '' : ' · ${percent(trade.percentage!, 0)}'}'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (caption != null) ...[
              const SizedBox(height: 8),
              Text(caption!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.muted, height: 1.3)),
            ],
            if (note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted, height: 1.35)),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.open_in_new_rounded, size: 13, color: p.accent),
                const SizedBox(width: 5),
                Text('Open trade', style: context.sans(size: 11.5, weight: FontWeight.w700, color: p.accent)),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text('Tap for full ticket', maxLines: 1, style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.faint)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniDetail extends StatelessWidget {
  const _MiniDetail({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 7, 8, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 9.8, weight: FontWeight.w500, color: p.muted, height: 1.2)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, maxLines: 1, style: context.mono(size: 11, weight: FontWeight.w700, color: p.inkDim, height: 1.25)),
            ),
          ],
        ),
      ),
    );
  }
}
