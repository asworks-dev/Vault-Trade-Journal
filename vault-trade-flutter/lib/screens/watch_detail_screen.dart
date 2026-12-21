// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/defaults.dart';
import '../logic/format.dart';
import '../logic/reminders.dart';
import '../models/models.dart';
import '../services/notification_service.dart';
import '../theme/tokens.dart';
import '../widgets/ledger.dart';
import '../widgets/shot_image.dart';
import '../widgets/ui.dart';
import 'watchlist_screen.dart' show openWatchEditor, watchBiasColor, watchStatusColor;

/// One watchlist stock styled as the page 5 detail view: setup card, thesis,
/// wait-for triggers with inline add, dated notes with Post, phone reminder,
/// reference charts gallery and remove action.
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
    if (item.notes.length >= kWatchNoteLimit) {
      controller.showToast('Up to $kWatchNoteLimit notes per stock.', tone: 'info');
      return;
    }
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

  Future<void> _addChart(WatchItem item) async {
    if (item.screenshots.length >= kWatchShotLimit) {
      controller.showToast('Up to $kWatchShotLimit charts per stock.', tone: 'info');
      return;
    }
    final picked = await controller.pickScreenshots(limit: 1);
    if (picked == null || picked.isEmpty || !mounted) return;
    await controller.saveWatchItem(item.copyWith(screenshots: [...item.screenshots, picked.first]), announce: false);
  }

  Future<void> _removeChart(WatchItem item, int index) async {
    final next = [...item.screenshots]..removeAt(index);
    await controller.saveWatchItem(item.copyWith(screenshots: next), announce: false);
  }

  Future<void> _toggleReminder(WatchItem item, bool on) async {
    if (_reminderBusy) return;
    if (on && parseReminderSlot(item.reminderDate, item.reminderTime) == null) {
      // No time chosen yet: pick the date and time right here in two taps.
      await _quickEditReminder(item);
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

  /// Tap-to-edit reminder time: pick the date, pick the time, done. The
  /// reminder switches on and is rescheduled immediately; every other field
  /// stays in the full Edit screen.
  Future<void> _quickEditReminder(WatchItem item) async {
    if (_reminderBusy) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final existing = parseReminderSlot(item.reminderDate, item.reminderTime);
    // Open on the saved day, never on a past day the picker rejects.
    var initialDate = today;
    if (existing != null) {
      final savedDay = DateTime(existing.at.year, existing.at.month, existing.at.day);
      if (!savedDay.isBefore(today)) initialDate = savedDay;
    }
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: 'Reminder date',
    );
    if (date == null || !mounted) return;
    final TimeOfDay initialTime;
    if (existing != null) {
      initialTime = TimeOfDay(hour: existing.at.hour, minute: existing.at.minute);
    } else {
      // A brand-new reminder starts five minutes from now.
      final next = now.add(const Duration(minutes: 5));
      initialTime = TimeOfDay(hour: next.hour, minute: next.minute);
    }
    final time = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Reminder time',
    );
    if (time == null || !mounted) return;
    final picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!picked.isAfter(DateTime.now())) {
      controller.showToast('Pick a time in the future for the reminder.', tone: 'info');
      return;
    }
    final timeText = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    setState(() => _reminderBusy = true);
    try {
      final saved = await controller.saveWatchItem(
        item.copyWith(reminderOn: true, reminderDate: dateKey(picked), reminderTime: timeText),
        announce: false,
        askPermission: true,
      );
      if (saved == null || !mounted) return;
      final ok = await controller.rescheduleReminder(saved, askPermission: false);
      if (!mounted) return;
      final slot = parseReminderSlot(saved.reminderDate, saved.reminderTime);
      if (controller.mode != 'preview' && !ok) {
        controller.showToast('Saved, but the phone declined the schedule. Check notification permissions.', tone: 'info');
      } else {
        controller.showToast('Reminder set for ${slot == null ? 'the chosen time' : formatReminderSlot(slot)}.', tone: 'success');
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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
        final topInset = MediaQuery.paddingOf(context).top;
        final done = item.triggers.where((t) => t.d).length;
        final notes = [...item.notes]..sort((a, b) => b.at.compareTo(a.at));

        return Scaffold(
          backgroundColor: p.bg,
          body: Column(
            children: [
              Container(
                padding: EdgeInsets.only(top: topInset),
                decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border))),
                child: SizedBox(
                  height: 50,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4, right: 8),
                    child: Row(
                      children: [
                        Pressable(
                          onTap: () => Navigator.of(context).maybePop(),
                          semanticLabel: 'Back to watchlist',
                          excludeSemantics: true,
                          pressedScale: 0.96,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.chevron_left_rounded, size: 22, color: p.inkDim),
                                Text('List', style: context.sans(size: 13.5, weight: FontWeight.w700, color: p.inkDim)),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(item.symbol, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono(size: 15, weight: FontWeight.w800, color: p.ink, letterSpacing: -0.2)),
                          ),
                        ),
                        IconBtn(
                          icon: item.pinned ? Icons.star_rounded : Icons.star_outline_rounded,
                          semanticLabel: item.pinned ? 'Unpin stock' : 'Pin stock',
                          size: 38,
                          iconSize: 21,
                          tone: item.pinned ? p.accent : p.inkDim,
                          onTap: () => controller.toggleWatchPin(item.id),
                        ),
                        IconBtn(
                          icon: Icons.file_download_outlined,
                          semanticLabel: 'Share stock as PDF',
                          size: 38,
                          iconSize: 19,
                          onTap: controller.pdfBusy ? null : () => controller.shareWatchlistPdf(item: item),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 34),
                  children: [
                    // Setup card.
                    LedgerCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('SETUP', style: context.eyebrow(size: 10.5, color: p.accent)),
                              const Spacer(),
                              Text(item.bias, style: context.sans(size: 11, weight: FontWeight.w700, color: biasColor, height: 1.1)),
                              const SizedBox(width: 4),
                              Container(width: 6, height: 6, decoration: BoxDecoration(color: biasColor, shape: BoxShape.circle)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(child: Text(item.symbol, style: context.mono(size: 28, weight: FontWeight.w800, color: p.ink, height: 1.05, letterSpacing: -0.6))),
                              Text(item.status, style: context.sans(size: 13, weight: FontWeight.w800, color: stateColor)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(height: 1, color: p.border),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _Level(label: 'Entry', value: item.entry),
                              _Level(label: 'Stop', value: item.stop, tone: p.red),
                              _Level(label: 'Target', value: item.target, tone: p.green),
                              _Level(label: 'Exit', value: item.exit),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(height: 1, color: p.border),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: _MetaRow(label: 'Session', value: item.session)),
                              const SizedBox(width: 10),
                              Expanded(child: _MetaRow(label: 'Catalyst', value: item.catalyst)),
                            ],
                          ),
                          if (item.reviewDate.isNotEmpty) ...[
                            const SizedBox(height: 7),
                            _MetaRow(label: 'Review', value: shortDate(item.reviewDate)),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Thesis card.
                    LedgerCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('THESIS', style: context.eyebrow(size: 10.5, color: p.accent)),
                          const SizedBox(height: 8),
                          Text(
                            item.thesis.trim().isEmpty ? 'No thesis yet. Tap Edit stock to write why this setup is on your radar.' : item.thesis.trim(),
                            style: item.thesis.trim().isEmpty
                                ? context.sans(size: 13, weight: FontWeight.w500, color: p.muted, height: 1.55).copyWith(fontStyle: FontStyle.italic)
                                : context.sans(size: 13.5, weight: FontWeight.w500, color: p.inkDim, height: 1.55),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Waiting for triggers.
                    LedgerCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text('Waiting for triggers', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.2))),
                              const SizedBox(width: 8),
                              Text('$done / ${item.triggers.length} hit', style: context.sans(size: 11, weight: FontWeight.w600, color: p.faint)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (item.triggers.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8, top: 2),
                              child: Text('No triggers yet. Add what you are waiting for.', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted)),
                            ),
                          for (var i = 0; i < item.triggers.length; i++)
                            Container(
                              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.border))),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Semantics(
                                      button: true,
                                      label: '${item.triggers[i].t}, ${item.triggers[i].d ? 'hit' : 'waiting'}',
                                      onTap: () => _toggleTrigger(item, i),
                                      child: Pressable(
                                        onTap: () => _toggleTrigger(item, i),
                                        excludeSemantics: true,
                                        button: false,
                                        pressedScale: 0.99,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 11),
                                          child: Row(
                                            children: [
                                              CheckGlyph(done: item.triggers[i].d),
                                              const SizedBox(width: 11),
                                              Expanded(
                                                child: Text(
                                                  item.triggers[i].t,
                                                  style: item.triggers[i].d
                                                      ? context.sans(size: 13, weight: FontWeight.w500, color: p.muted, height: 1.4).copyWith(decoration: TextDecoration.lineThrough)
                                                      : context.sans(size: 13, weight: FontWeight.w600, color: p.inkDim, height: 1.4),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconBtn(icon: Icons.close_rounded, semanticLabel: 'Remove trigger ${i + 1}', size: 32, iconSize: 15, onTap: () => _removeTrigger(item, i)),
                                ],
                              ),
                            ),
                          if (item.triggers.length < kWatchTriggerLimit) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _trigger,
                                    maxLength: 200,
                                    textInputAction: TextInputAction.done,
                                    textCapitalization: TextCapitalization.sentences,
                                    onSubmitted: (_) => _addTrigger(item),
                                    style: context.sans(size: 13.5, weight: FontWeight.w600),
                                    decoration: _inlineDecoration(p, 'Add a trigger…'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Semantics(
                                  button: true,
                                  label: 'Save trigger',
                                  onTap: () => _addTrigger(item),
                                  child: Pressable(
                                    onTap: () => _addTrigger(item),
                                    excludeSemantics: true,
                                    pressedScale: 0.94,
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: p.accentSoft,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: p.accent.withValues(alpha: 0.3)),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(Icons.add_rounded, size: 21, color: p.accent),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Notes.
                    LedgerCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('Notes', style: context.sans(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.2)),
                              const Spacer(),
                              Text('${item.notes.length} of $kWatchNoteLimit', style: context.sans(size: 11, weight: FontWeight.w600, color: p.faint)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (notes.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text('No notes yet. Jot what you see on the chart.', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted)),
                            ),
                          for (var i = 0; i < notes.length; i++)
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.border))),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(timestamp(notes[i].at), style: context.mono(size: 9.5, weight: FontWeight.w700, color: p.muted)),
                                        const SizedBox(height: 3),
                                        Text(notes[i].text, style: context.sans(size: 13, weight: FontWeight.w500, color: p.inkDim, height: 1.45)),
                                      ],
                                    ),
                                  ),
                                  IconBtn(icon: Icons.close_rounded, semanticLabel: 'Delete note', size: 30, iconSize: 14, onTap: () => _removeNote(item, notes[i].id)),
                                ],
                              ),
                            ),
                          if (item.notes.length < kWatchNoteLimit) ...[
                            const SizedBox(height: 8),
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
                                const SizedBox(width: 8),
                                Semantics(
                                  button: true,
                                  label: 'Post note',
                                  onTap: () => _addNote(item),
                                  child: Pressable(
                                    onTap: () => _addNote(item),
                                    excludeSemantics: true,
                                    pressedScale: 0.95,
                                    child: Container(
                                      height: 44,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: p.accentSoft,
                                        borderRadius: BorderRadius.circular(22),
                                        border: Border.all(color: p.accent.withValues(alpha: 0.3)),
                                      ),
                                      child: Text('Post', style: context.sans(size: 12.5, weight: FontWeight.w700, color: p.accent, height: 1.1)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Reminder card.
                    LedgerCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Pressable(
                                  onTap: _reminderBusy ? null : () => _quickEditReminder(item),
                                  semanticLabel: slot == null
                                      ? 'Set reminder date and time'
                                      : 'Edit reminder time. ${formatReminderSlot(slot)}',
                                  excludeSemantics: true,
                                  pressedScale: 0.99,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(color: item.reminderOn ? p.accentSoft : p.surfaceAlt, borderRadius: BorderRadius.circular(12)),
                                        alignment: Alignment.center,
                                        child: Icon(item.reminderOn ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 19, color: item.reminderOn ? p.accent : p.muted),
                                      ),
                                      const SizedBox(width: 11),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('Reminder', style: context.sans(size: 13.5, weight: FontWeight.w800)),
                                            const SizedBox(height: 2),
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    slot == null ? 'Not scheduled · tap to set' : '${formatReminderSlot(slot)} · your local time',
                                                    style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.muted, height: 1.3),
                                                  ),
                                                ),
                                                const SizedBox(width: 5),
                                                Padding(
                                                  padding: const EdgeInsets.only(top: 1),
                                                  child: Icon(Icons.edit_outlined, size: 13, color: p.accent),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _reminderBusy
                                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                                  : VaultSwitch(value: item.reminderOn, label: 'Phone reminder on', onChanged: (v) => _toggleReminder(item, v)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(color: statusColor.withValues(alpha: p.isDark ? 0.12 : 0.09), borderRadius: BorderRadius.circular(12), border: Border.all(color: statusColor.withValues(alpha: 0.3))),
                            child: Text(status.text, style: context.sans(size: 12, weight: FontWeight.w600, color: p.inkDim, height: 1.4)),
                          ),
                          if (item.reminderOn && item.reminderNote.trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text('MESSAGE', style: context.eyebrow(size: 9.5)),
                            const SizedBox(height: 4),
                            Text(item.reminderNote.trim(), style: context.sans(size: 12.5, weight: FontWeight.w600, color: p.inkDim, height: 1.42)),
                          ],
                          if (item.reminderOn) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                PillButton(label: 'Edit reminder', icon: Icons.edit_calendar_outlined, height: 36, fontSize: 12, padding: 11, onTap: () => openWatchEditor(context, controller, item: item)),
                                const SizedBox(width: 6),
                                TextAction(label: 'Test notifications', onTap: controller.testReminder),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Reference charts gallery.
                    LedgerCard(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('Reference charts', style: context.sans(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.2)),
                              const Spacer(),
                              if (shots.length < kWatchShotLimit) TextAction(label: 'Add chart', icon: Icons.add_rounded, onTap: () => _addChart(item)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final tileWidth = (constraints.maxWidth - 10) / 2;
                              return Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  for (var i = 0; i < shots.length; i++)
                                    SizedBox(
                                      width: tileWidth,
                                      child: Stack(
                                        children: [
                                          AspectRatio(
                                            aspectRatio: 16 / 10,
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(10),
                                              child: VaultImage(
                                                controller: controller,
                                                url: shots[i],
                                                radius: 10,
                                                onTap: () => openShotViewer(context, controller, shots, i),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            right: 4,
                                            top: 4,
                                            child: Semantics(
                                              button: true,
                                              label: 'Remove chart ${i + 1}',
                                              onTap: () => _removeChart(item, i),
                                              child: Pressable(
                                                onTap: () => _removeChart(item, i),
                                                excludeSemantics: true,
                                                pressedScale: 0.9,
                                                child: Container(
                                                  width: 26,
                                                  height: 26,
                                                  decoration: const BoxDecoration(color: Color(0x99101014), shape: BoxShape.circle),
                                                  alignment: Alignment.center,
                                                  child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (shots.length < kWatchShotLimit)
                                    SizedBox(
                                      width: tileWidth,
                                      child: AspectRatio(
                                        aspectRatio: 16 / 10,
                                        child: DashedBox(
                                          radius: 10,
                                          onTap: () => _addChart(item),
                                          semanticLabel: 'Attach setup chart',
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(Icons.add_rounded, size: 18, color: p.muted),
                                              const SizedBox(height: 4),
                                              Text('Attach setup chart', style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted)),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    Row(
                      children: [
                        Expanded(
                          child: VaultButton(
                            label: 'Edit stock',
                            icon: Icons.edit_outlined,
                            variant: VaultButtonVariant.secondary,
                            expand: true,
                            onTap: () => openWatchEditor(context, controller, item: item),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: VaultButton(
                            label: controller.pdfBusy ? 'Preparing…' : 'PDF',
                            semanticLabel: 'Share stock as PDF',
                            icon: Icons.file_download_outlined,
                            variant: VaultButtonVariant.primary,
                            expand: true,
                            busy: controller.pdfBusy,
                            onTap: controller.pdfBusy ? null : () => controller.shareWatchlistPdf(item: item),
                          ),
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
        );
      },
    );
  }
}

InputDecoration _inlineDecoration(VaultPalette p, String hint) => InputDecoration(
      hintText: hint,
      counterText: '',
      hintStyle: TextStyle(color: p.faint, fontFamily: 'Manrope', fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      filled: true,
      fillColor: p.surface,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.borderStrong.withValues(alpha: p.isDark ? 0.85 : 1))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.accent, width: 1.5)),
    );

class _Level extends StatelessWidget {
  const _Level({required this.label, required this.value, this.tone});
  final String label, value;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final empty = value.trim().isEmpty;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: context.eyebrow(size: 8.4, color: p.muted)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(empty ? '—' : value.trim(), maxLines: 1, style: context.mono(size: 12, weight: FontWeight.w700, color: empty ? p.faint : (tone ?? p.ink))),
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Row(
      children: [
        Text(label, style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value.trim().isEmpty ? '—' : value.trim(),
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.sans(size: 11.5, weight: FontWeight.w700, color: p.inkDim),
          ),
        ),
      ],
    );
  }
}
