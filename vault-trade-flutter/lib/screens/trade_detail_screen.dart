// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/format.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/shot_image.dart';
import '../widgets/ui.dart';
import 'trade_form_screen.dart';

/// Read-only view of one trade: result, levels, ladder, risk maths, notes and
/// screenshots, with PDF sharing, editing and delete + undo.
class TradeDetailScreen extends StatelessWidget {
  const TradeDetailScreen({super.key, required this.controller, required this.trade});

  final VaultController controller;
  final Trade trade;

  Future<void> _edit(BuildContext context, Trade current) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TradeFormScreen(controller: controller, trade: current)));
  }

  Future<void> _delete(BuildContext context, Trade current) async {
    final ok = await showConfirmDialog(
      context: context,
      title: 'Delete this trade?',
      message: '${current.symbol} on ${dayTitle(current.date)} will be removed from the journal and all analysis. You can undo right after.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final removed = await controller.deleteTrade(current.id);
    if (!context.mounted) return;
    Navigator.of(context).pop();
    if (removed != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${removed.symbol} trade deleted.', style: context.sans(size: 13, weight: FontWeight.w600, color: Colors.white)),
            backgroundColor: const Color(0xFF13161C),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            action: SnackBarAction(label: 'Undo', textColor: const Color(0xFF00F0FF), onPressed: () => controller.restoreTrade(removed)),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final fmt = controller.fmt;
        final current = controller.trades.where((t) => t.id == trade.id).firstOrNull ?? trade;
        final pnl = tradePnl(current);
        final tone = pnlColor(context, pnl);
        final move = tradeMovePct(current);
        final shots = current.screenshots ?? const <String>[];
        final targets = current.takeProfits ?? const <double>[];
        final filled = current.filledTargets ?? const <int>[];
        final stop = current.stopLoss;
        final risk = stop != null && current.shares != null ? (current.entryPrice - stop) * current.shares! : null;
        final reward = current.shares != null ? (current.exitPrice - current.entryPrice) * current.shares! : null;

        return Scaffold(
          backgroundColor: p.bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Container(
                  height: 52,
                  padding: const EdgeInsets.fromLTRB(6, 0, 10, 0),
                  decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border))),
                  child: Row(
                    children: [
                      IconBtn(icon: Icons.arrow_back_ios_new_rounded, semanticLabel: 'Back', size: 38, iconSize: 16, onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 4),
                      Expanded(child: Text('Ticket', style: context.sans(size: 16, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1))),
                      IconBtn(icon: Icons.edit_outlined, semanticLabel: 'Edit ticket', size: 38, iconSize: 18, onTap: () => _edit(context, current)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
                    children: [
                      _TicketHero(trade: current, pnl: pnl, move: move, fmt: fmt),
                      const SizedBox(height: 14),
                      VaultCard(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SectionHeader('Execution', subtitle: 'Long only · planned and realized levels'),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: MiniStat(label: 'Entry', value: fmt.money(current.entryPrice, signed: false))),
                                Expanded(child: MiniStat(label: 'Exit', value: fmt.money(current.exitPrice, signed: false))),
                                Expanded(child: MiniStat(label: 'Stop', value: stop == null ? '—' : fmt.money(stop, signed: false), color: stop == null ? p.muted : p.red)),
                                Expanded(child: MiniStat(label: 'Move', value: '${move >= 0 ? '+' : ''}${move.toStringAsFixed(2)}%', color: tone, alignEnd: true)),
                              ],
                            ),
                            const SizedBox(height: 14),
                            VaultDivider(opacity: 0.7),
                            const SizedBox(height: 12),
                            _KvRow(label: 'Shares', value: current.shares == null ? '—' : '${current.shares}'),
                            _KvRow(label: 'Filled', value: current.percentage == null ? '—' : '${current.percentage!.toStringAsFixed(1)}%'),
                            _KvRow(label: 'Planned R:R', value: (current.rr ?? '').isEmpty ? '—' : current.rr!),
                            _KvRow(label: 'Entry time', value: current.entryTime ?? '—'),
                            _KvRow(label: 'Exit time', value: current.exitTime ?? '—'),
                            if (risk != null) _KvRow(label: 'Risk at stop', value: fmt.money(risk, signed: false), valueColor: p.red),
                            if (reward != null) _KvRow(label: 'Reward at exit', value: fmt.money(reward, signed: false), valueColor: pnlColor(context, reward)),
                          ],
                        ),
                      ),
                      if (targets.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        VaultCard(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SectionHeader('Take-profit ladder', subtitle: '${filled.length} of ${targets.length} marked filled'),
                              const SizedBox(height: 12),
                              for (var i = 0; i < targets.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: filled.contains(i + 1) ? p.greenSoft : p.surfaceAlt.withValues(alpha: 0.6),
                                          borderRadius: BorderRadius.circular(11),
                                          border: Border.all(color: filled.contains(i + 1) ? p.green : p.border),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text('T${i + 1}', style: context.mono(size: 10.5, weight: FontWeight.w800, color: filled.contains(i + 1) ? p.green : p.muted)),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(99),
                                          child: LinearProgressIndicator(
                                            value: ((targets[i] - current.entryPrice) / (targets.last - current.entryPrice <= 0 ? 1 : targets.last - current.entryPrice)).clamp(0.08, 1.0).toDouble(),
                                            minHeight: 6,
                                            backgroundColor: p.surfaceAlt.withValues(alpha: 0.6),
                                            color: i == targets.length - 1 ? p.accent : p.accent.withValues(alpha: 0.45),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(fmt.money(targets[i], signed: false), style: context.mono(size: 12.5, weight: FontWeight.w700)),
                                      if (filled.contains(i + 1)) ...[
                                        const SizedBox(width: 5),
                                        Icon(Icons.check_circle_rounded, size: 15, color: p.green),
                                      ],
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 2),
                              Text(
                                'The highest target, ${fmt.money(targets.last, signed: false)}, is the exit used in this ticket.',
                                style: context.sans(size: 11.5, color: p.muted, weight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (current.notes.trim().isNotEmpty) ...[
                        const SizedBox(height: 14),
                        VaultCard(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SectionHeader('Notes'),
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.4 : 0.45), borderRadius: BorderRadius.circular(16)),
                                child: Text(current.notes.trim(), style: context.sans(size: 13.5, weight: FontWeight.w500, color: p.inkDim, height: 1.55)),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (shots.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        VaultCard(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SectionHeader('Screenshots', subtitle: '${shots.length} attached · tap to zoom'),
                              const SizedBox(height: 12),
                              GridView.count(
                                crossAxisCount: 2,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                childAspectRatio: 1.25,
                                children: [
                                  for (var i = 0; i < shots.length; i++)
                                    VaultImage(
                                      controller: controller,
                                      url: shots[i],
                                      radius: 16,
                                      onTap: () => openShotViewer(context, controller, shots, i),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Pressable(
                            onTap: () => _delete(context, current),
                            semanticLabel: 'Delete trade',
                            excludeSemantics: true,
                            pressedScale: 0.94,
                            child: Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: p.isDark ? p.red.withValues(alpha: 0.12) : p.redSoft,
                                shape: BoxShape.circle,
                                border: Border.all(color: p.red.withValues(alpha: p.isDark ? 0.4 : 0.25)),
                              ),
                              alignment: Alignment.center,
                              child: Icon(Icons.delete_outline_rounded, size: 19, color: p.red),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: VaultButton(
                              label: controller.pdfBusy ? 'Preparing…' : 'PDF',
                              semanticLabel: 'Share ticket as PDF',
                              icon: Icons.file_download_outlined,
                              variant: VaultButtonVariant.secondary,
                              expand: true,
                              busy: controller.pdfBusy,
                              onTap: controller.pdfBusy ? null : () => controller.shareTradePdf(current),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: VaultButton(
                              label: 'Edit',
                              icon: Icons.edit_outlined,
                              variant: VaultButtonVariant.primary,
                              expand: true,
                              onTap: () => _edit(context, current),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TicketHero extends StatelessWidget {
  const _TicketHero({required this.trade, required this.pnl, required this.move, required this.fmt});
  final Trade trade;
  final double pnl;
  final double move;
  final Fmt fmt;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final toneColorValue = pnlColor(context, pnl);
    final outcome = outcomeLabel(tradeOutcome(trade));
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(dayTitle(trade.date).toUpperCase(), style: context.eyebrow(size: 8.6, color: p.muted)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(5)),
                child: Text('LONG', style: context.mono(size: 8.6, weight: FontWeight.w800, color: p.accent)),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text(trade.symbol, style: context.mono(size: 27, weight: FontWeight.w800, color: p.ink, height: 1.05, letterSpacing: -0.5))),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(fmt.money(pnl), style: context.mono(size: 18, weight: FontWeight.w800, color: toneColorValue)),
                  const SizedBox(height: 2),
                  Text('$outcome · ${move >= 0 ? '+' : ''}${move.toStringAsFixed(2)}%', style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: p.border),
          const SizedBox(height: 9),
          Text(
            '${fmt.money(trade.entryPrice, signed: false)}  →  ${fmt.money(trade.exitPrice, signed: false)}',
            style: context.mono(size: 12.5, weight: FontWeight.w600, color: p.inkDim),
          ),
        ],
      ),
    );
  }
}

class _KvRow extends StatelessWidget {
  const _KvRow({required this.label, required this.value, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.sans(size: 12.5, weight: FontWeight.w600, color: p.muted))),
          Text(value, style: context.mono(size: 12.5, weight: FontWeight.w700, color: valueColor ?? p.ink)),
        ],
      ),
    );
  }
}
