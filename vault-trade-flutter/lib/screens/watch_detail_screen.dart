// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/format.dart';
import '../logic/reminders.dart';
import '../models/models.dart';
import '../services/notification_service.dart';
import '../theme/tokens.dart';
import '../widgets/shot_image.dart';
import '../widgets/ui.dart';
import 'watchlist_screen.dart' show openWatchEditor, watchBiasColor, watchStatusColor;

/// One watchlist stock: price ladder, thesis, triggers, reminder scheduler,
/// notes, screenshots, PDF share, edit and delete with undo.
class WatchDetailScreen extends StatefulWidget {
  const WatchDetailScreen({super.key, required this.controller, required this.item});
  final VaultController controller;
  final WatchItem item;

  @override
  State<WatchDetailScreen> createState() => _WatchDetailScreenState();
}

class _WatchDetailScreenState extends State<WatchDetailScreen> {
  final TextEditingController _note = TextEditingController();
  final TextEditingController _trigger = TextEditingController();
  bool _addingTrigger = false;
  bool _reminderBusy = false;

  VaultController get controller => widget.controller;

  @override
  void dispose() {
    _note.dispose();
    _trigger.dispose();
    super.dispose();
  }

  Future<void> _addNote(WatchItem item) async {
    final text = _note.text.trim();
    if (text.isEmpty) return;
    _note.clear();
    FocusScope.of(context).unfocus();
    await controller.addWatchNote(item, text);
  }

  Future<void> _addTrigger(WatchItem item) async {
    final text = _trigger.text.trim();
    if (text.isEmpty) return;
    if (item.triggers.length >= kWatchTriggerLimit) {
      controller.showToast('Up to $kWatchTriggerLimit triggers per stock.', tone: 'info');
      return;
    }
    _trigger.clear();
    setState(() => _addingTrigger = false);
    FocusScope.of(context).unfocus();
    await controller.saveWatchItem(item.copyWith(triggers: [...item.triggers, WatchTrigger(t: text)]), announce: false);
  }

  Future<void> _toggleTrigger(WatchItem item, int index) async {
    final next = [...item.triggers];
    next[index] = next[index].copyWith(d: !next[index].d);
    await controller.saveWatchItem(item.copyWith(triggers: next), announce: false);
  }

  Future<void> _removeTrigger(WatchItem item, int index) async {
    final next = [...item.triggers]..removeAt(index);
    await controller.saveWatchItem(item.copyWith(triggers: next), announce: false);
  }

  Future<void> _removeNote(WatchItem item, String id) async {
    await controller.saveWatchItem(item.copyWith(notes: item.notes.where((n) => n.id != id).toList(growable: false)), announce: false);
  }

  Future<void> _toggleReminder(WatchItem item, bool on) async {
    if (_reminderBusy) return;
    if (on && parseReminderSlot(item.reminderDate, item.reminderTime) == null) {
      openWatchEditor(context, controller, item: item);
      controller.showToast('Pick a reminder date and time, then save.', tone: 'info');
      return;
    }
    setState(() => _reminderBusy = true);
    try {
      if (!on) {
        await controller.notifications.cancel(NotificationService.idForItem(item.id));
        final saved = await controller.saveWatchItem(item.copyWith(reminderOn: false), announce: false);
        if (saved != null) controller.showToast('Reminder turned off.', tone: 'success');
      } else {
        final saved = await controller.saveWatchItem(item.copyWith(reminderOn: true), announce: false, askPermission: true);
        if (saved != null) {
          final ok = await controller.rescheduleReminder(saved, askPermission: false);
          if (controller.mode != 'preview' && !ok && mounted) {
            controller.showToast('Saved, but the phone declined the schedule. Check notification permissions.', tone: 'info');
          } else {
            controller.showToast('Reminder set.', tone: 'success');
          }
        }
      }
    } finally {
      if (mounted) setState(() => _reminderBusy = false);
    }
  }

  Future<void> _delete(WatchItem item) async {
    final ok = await showConfirmDialog(
      context: context,
      title: 'Remove ${item.symbol}?',
      message: 'This stock, its triggers, notes and reminder will be removed from the watchlist. You can undo right after.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final removed = await controller.removeWatchItem(item.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (removed != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${removed.symbol} removed from watchlist.', style: context.sans(size: 13, weight: FontWeight.w600, color: Colors.white)),
            backgroundColor: const Color(0xFF13161C),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            action: SnackBarAction(label: 'Undo', textColor: const Color(0xFF00F0FF), onPressed: () => controller.restoreWatchItem(removed)),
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
        final item = controller.watchlist.where((w) => w.id == widget.item.id).firstOrNull ?? widget.item;
        final now = DateTime.now();
        final status = reminderStatus(item, now);
        final statusColor = status.tone == 'good' ? p.green : (status.tone == 'warn' ? p.gold : p.muted);
        final slot = parseReminderSlot(item.reminderDate, item.reminderTime);
        final biasColor = watchBiasColor(p, item.bias);
        final stateColor = watchStatusColor(p, item.status);
        final shots = item.screenshots;

        return Scaffold(
          backgroundColor: p.bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Container(
                  height: 58,
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                  decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border.withValues(alpha: 0.6)))),
                  child: Row(
                    children: [
                      IconBtn(icon: Icons.arrow_back_rounded, semanticLabel: 'Back to watchlist', onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 4),
                      Expanded(child: Text('Stock', style: context.display(size: 26, height: 1))),
                      IconBtn(
                        icon: item.pinned ? Icons.star_rounded : Icons.star_border_rounded,
                        semanticLabel: item.pinned ? 'Unpin stock' : 'Pin stock',
                        tone: item.pinned ? p.gold : p.inkDim,
                        onTap: () => controller.toggleWatchPin(item.id),
                      ),
                      IconBtn(icon: Icons.edit_outlined, semanticLabel: 'Edit stock', onTap: () => openWatchEditor(context, controller, item: item)),
                      IconBtn(icon: Icons.ios_share_rounded, semanticLabel: 'Share stock as PDF', onTap: controller.pdfBusy ? null : () => controller.shareWatchlistPdf(item: item)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
                    children: [
                      Container(
                        clipBehavior: Clip.antiAlias,
                                                  decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: p.border),
                          ),
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: Text('${item.session.toUpperCase()}${item.catalyst != 'None' ? ' · ${item.catalyst.toUpperCase()}' : ''}', style: context.eyebrow(size: 8.6, color: p.muted))),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.border)),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(width: 5, height: 5, decoration: BoxDecoration(color: biasColor, shape: BoxShape.circle)),
                                        const SizedBox(width: 4),
                                        Text(item.bias, style: context.mono(size: 8.8, weight: FontWeight.w700, color: p.inkDim)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(child: Text(item.symbol, style: context.mono(size: 27, weight: FontWeight.w800, color: p.ink, height: 1.05, letterSpacing: -0.5))),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(color: stateColor.withValues(alpha: p.isDark ? 0.16 : 0.09), borderRadius: BorderRadius.circular(6), border: Border.all(color: stateColor.withValues(alpha: 0.35))),
                                    child: Text(item.status, style: context.mono(size: 9.8, weight: FontWeight.w700, color: stateColor)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Container(height: 1, color: p.border),
                              const SizedBox(height: 9),
                              Row(
                                children: [
                                  _DarkLevel(label: 'Entry', value: item.entry),
                                  _DarkLevel(label: 'Stop', value: item.stop),
                                  _DarkLevel(label: 'Target', value: item.target),
                                  _DarkLevel(label: 'Exit', value: item.exit),
                                ],
                              ),
                              if (item.reviewDate.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(Icons.event_rounded, size: 12, color: p.muted),
                                    const SizedBox(width: 4),
                                    Text('Review ${shortDate(item.reviewDate)}', style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted)),
                                  ],
                                ),
                              ],
                            ],
                          ),
                      ),
                      const SizedBox(height: 14),
                      VaultCard(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(color: item.reminderOn ? p.accentSoft : p.surfaceAlt.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(13)),
                                  alignment: Alignment.center,
                                  child: Icon(item.reminderOn ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 20, color: item.reminderOn ? p.accent : p.muted),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Phone reminder', style: context.sans(size: 14, weight: FontWeight.w800)),
                                      const SizedBox(height: 2),
                                      Text(slot == null ? 'Not scheduled' : '${formatReminderSlot(slot)} · your local time', style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.muted, height: 1.35)),
                                    ],
                                  ),
                                ),
                                _reminderBusy
                                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                                    : VaultSwitch(value: item.reminderOn, label: 'Phone reminder on', onChanged: (v) => _toggleReminder(item, v)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(color: statusColor.withValues(alpha: p.isDark ? 0.14 : 0.09), borderRadius: BorderRadius.circular(13), border: Border.all(color: statusColor.withValues(alpha: 0.32))),
                              child: Text(status.text, style: context.sans(size: 12, weight: FontWeight.w600, color: p.inkDim, height: 1.4)),
                            ),
                            if (item.reminderOn && item.reminderNote.trim().isNotEmpty) ...[
                              const SizedBox(height: 9),
                              Text('MESSAGE', style: context.eyebrow(size: 8.8, color: p.muted)),
                              const SizedBox(height: 3),
                              Text(item.reminderNote.trim(), style: context.sans(size: 12.5, weight: FontWeight.w600, color: p.inkDim, height: 1.42)),
                            ],
                            if (item.reminderOn) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  VaultButton(label: 'Edit reminder', size: VaultButtonSize.xs, icon: Icons.edit_calendar_outlined, onTap: () => openWatchEditor(context, controller, item: item)),
                                  const SizedBox(width: 8),
                                  VaultButton(label: 'Test notifications', size: VaultButtonSize.xs, variant: VaultButtonVariant.ghost, onTap: controller.testReminder),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (item.thesis.trim().isNotEmpty) ...[
                        const SizedBox(height: 14),
                        VaultCard(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SectionHeader('Thesis'),
                              const SizedBox(height: 8),
                              Text(item.thesis.trim(), style: context.sans(size: 13.5, weight: FontWeight.w500, color: p.inkDim, height: 1.55)),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      VaultCard(
                        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: SectionHeader(
                                'Triggers',
                                subtitle: '${item.triggers.where((t) => t.d).length} of ${item.triggers.length} confirmed',
                                trailing: item.triggers.length < kWatchTriggerLimit
                                    ? IconBtn(icon: _addingTrigger ? Icons.close_rounded : Icons.add_rounded, semanticLabel: _addingTrigger ? 'Cancel new trigger' : 'Add trigger', size: 34, iconSize: 18, onTap: () => setState(() => _addingTrigger = !_addingTrigger))
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (item.triggers.isEmpty && !_addingTrigger)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Text('No triggers yet. Add what you are waiting for.', style: context.sans(size: 12, color: p.muted, weight: FontWeight.w500)),
                              ),
                            for (var i = 0; i < item.triggers.length; i++)
                              Row(
                                children: [
                                  Expanded(
                                    child: Pressable(
                                      onTap: () => _toggleTrigger(item, i),
                                      semanticLabel: '${item.triggers[i].t}, ${item.triggers[i].d ? 'confirmed' : 'open'}',
                                      excludeSemantics: true,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 9),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets.only(top: 1),
                                              child: Icon(item.triggers[i].d ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 20, color: item.triggers[i].d ? p.green : p.muted),
                                            ),
                                            const SizedBox(width: 9),
                                            Expanded(
                                              child: Text(
                                                item.triggers[i].t,
                                                style: context.sans(
                                                  size: 13.5,
                                                  weight: FontWeight.w600,
                                                  color: item.triggers[i].d ? p.muted : p.ink,
                                                  height: 1.4,
                                                ).copyWith(decoration: item.triggers[i].d ? TextDecoration.lineThrough : null),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconBtn(icon: Icons.close_rounded, semanticLabel: 'Remove trigger ${i + 1}', size: 32, iconSize: 15, onTap: () => _removeTrigger(item, i)),
                                ],
                              ),
                            if (_addingTrigger) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _trigger,
                                      autofocus: true,
                                      maxLength: 200,
                                      textInputAction: TextInputAction.done,
                                      onSubmitted: (_) => _addTrigger(item),
                                      style: context.sans(size: 13.5, weight: FontWeight.w600),
                                      decoration: _inlineDecoration(p, 'Add a trigger and press enter…'),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  IconBtn(icon: Icons.arrow_upward_rounded, semanticLabel: 'Save trigger', size: 38, iconSize: 19, filled: true, active: true, onTap: () => _addTrigger(item)),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      VaultCard(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SectionHeader('Notes', subtitle: '${item.notes.length} of $kWatchNoteLimit entries'),
                            const SizedBox(height: 8),
                            for (final note in item.notes)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(12, 9, 6, 10),
                                  decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.4 : 0.45), borderRadius: BorderRadius.circular(14)),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(timestamp(note.at), style: context.mono(size: 9.5, weight: FontWeight.w700, color: p.muted)),
                                            const SizedBox(height: 3),
                                            Text(note.text, style: context.sans(size: 13, weight: FontWeight.w500, color: p.inkDim, height: 1.45)),
                                          ],
                                        ),
                                      ),
                                      IconBtn(icon: Icons.close_rounded, semanticLabel: 'Delete note', size: 30, iconSize: 14, onTap: () => _removeNote(item, note.id)),
                                    ],
                                  ),
                                ),
                              ),
                            if (item.notes.length < kWatchNoteLimit)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _note,
                                      maxLength: 1000,
                                      maxLines: 3,
                                      minLines: 1,
                                      textCapitalization: TextCapitalization.sentences,
                                      style: context.sans(size: 13.5, weight: FontWeight.w600),
                                      decoration: _inlineDecoration(p, 'Add a note…'),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  IconBtn(icon: Icons.arrow_upward_rounded, semanticLabel: 'Add note', size: 40, iconSize: 19, filled: true, active: true, onTap: () => _addNote(item)),
                                ],
                              ),
                          ],
                        ),
                      ),
                      if (shots.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        VaultCard(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SectionHeader('Screenshots', subtitle: '${shots.length} attached · tap to zoom'),
                              const SizedBox(height: 10),
                              GridView.count(
                                crossAxisCount: 2,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                childAspectRatio: 1.25,
                                children: [
                                  for (var i = 0; i < shots.length; i++)
                                    VaultImage(controller: controller, url: shots[i], radius: 16, onTap: () => openShotViewer(context, controller, shots, i)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: VaultButton(label: 'Edit stock', icon: Icons.edit_outlined, variant: VaultButtonVariant.secondary, expand: true, onTap: () => openWatchEditor(context, controller, item: item)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: VaultButton(label: controller.pdfBusy ? 'Preparing…' : 'Share PDF', icon: Icons.picture_as_pdf_outlined, variant: VaultButtonVariant.primary, expand: true, busy: controller.pdfBusy, onTap: controller.pdfBusy ? null : () => controller.shareWatchlistPdf(item: item)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      VaultButton(label: 'Remove from watchlist', icon: Icons.delete_outline_rounded, variant: VaultButtonVariant.danger, expand: true, onTap: () => _delete(item)),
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

InputDecoration _inlineDecoration(VaultPalette p, String hint) => InputDecoration(
      hintText: hint,
      counterText: '',
      hintStyle: TextStyle(color: p.faint, fontFamily: 'Manrope', fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      filled: true,
      fillColor: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.accent, width: 1.5)),
    );

class _DarkLevel extends StatelessWidget {
  const _DarkLevel({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: context.eyebrow(size: 7.8, color: context.vp.muted)),
          const SizedBox(height: 3),
          Text(value.trim().isEmpty ? '—' : value.trim(), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono(size: 11.5, weight: FontWeight.w700, color: value.trim().isEmpty ? context.vp.faint : context.vp.ink)),
        ],
      ),
    );
  }
}
