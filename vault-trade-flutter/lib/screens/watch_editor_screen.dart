// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/defaults.dart';
import '../logic/format.dart';
import '../logic/reminders.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/shot_image.dart';
import '../widgets/ui.dart';

class _TriggerCtl {
  _TriggerCtl(String text, this.done) : ctl = TextEditingController(text: text);
  final TextEditingController ctl;
  bool done;
  void dispose() => ctl.dispose();
}

/// Add or edit a watchlist stock: levels, session/status/bias/catalyst,
/// triggers, review date, screenshots and the five reminder fields.
class WatchEditorScreen extends StatefulWidget {
  const WatchEditorScreen({super.key, required this.controller, this.item});
  final VaultController controller;
  final WatchItem? item;

  @override
  State<WatchEditorScreen> createState() => _WatchEditorScreenState();
}

class _WatchEditorScreenState extends State<WatchEditorScreen> {
  late final TextEditingController _symbol;
  late final TextEditingController _entry;
  late final TextEditingController _exit;
  late final TextEditingController _stop;
  late final TextEditingController _target;
  late final TextEditingController _thesis;
  late final TextEditingController _reminderNote;
  late final List<_TriggerCtl> _triggers;
  late List<String> _screenshots;

  late String _session;
  late String _status;
  late String _bias;
  late String _catalyst;
  late String _reviewDate;
  late bool _reminderOn;
  late String _reminderDate;
  late String _reminderTime;
  bool _saving = false;

  bool get _isEdit => widget.item != null;

  @override
  void initState() {
    super.initState();
    final w = widget.item;
    _symbol = TextEditingController(text: w?.symbol ?? '');
    _entry = TextEditingController(text: w?.entry ?? '');
    _exit = TextEditingController(text: w?.exit ?? '');
    _stop = TextEditingController(text: w?.stop ?? '');
    _target = TextEditingController(text: w?.target ?? '');
    _thesis = TextEditingController(text: w?.thesis ?? '');
    _reminderNote = TextEditingController(text: w?.reminderNote ?? '');
    _triggers = [for (final t in w?.triggers ?? const <WatchTrigger>[]) _TriggerCtl(t.t, t.d)];
    _screenshots = [...?w?.screenshots];
    _session = w?.session ?? 'Pre-market';
    _status = w?.status ?? 'Watching';
    _bias = w?.bias ?? 'Neutral';
    _catalyst = w?.catalyst ?? 'None';
    _reviewDate = w?.reviewDate ?? '';
    _reminderOn = w?.reminderOn ?? false;
    _reminderDate = (w?.reminderDate ?? '').isNotEmpty ? w!.reminderDate : todayKey();
    _reminderTime = (w?.reminderTime ?? '').isNotEmpty ? w!.reminderTime : '09:30';
  }

  @override
  void dispose() {
    for (final c in [_symbol, _entry, _exit, _stop, _target, _thesis, _reminderNote]) {
      c.dispose();
    }
    for (final t in _triggers) {
      t.dispose();
    }
    super.dispose();
  }

  WatchItem _preview() {
    final base = widget.item;
    final symbol = _symbol.text.trim().toUpperCase();
    List<WatchTrigger> triggers() => [for (final t in _triggers) if (t.ctl.text.trim().isNotEmpty) WatchTrigger(t: t.ctl.text.trim(), d: t.done)];
    List<String> shots() => _screenshots;
    if (base == null) {
      return WatchItem(
        id: uid('watch'),
        symbol: symbol,
        session: _session,
        status: _status,
        bias: _bias,
        catalyst: _catalyst,
        entry: _entry.text.trim(),
        exit: _exit.text.trim(),
        stop: _stop.text.trim(),
        target: _target.text.trim(),
        reviewDate: _reviewDate,
        thesis: _thesis.text.trim(),
        triggers: triggers(),
        notes: const [],
        screenshots: shots(),
        pinned: false,
        reminderOn: _reminderOn,
        reminderDate: _reminderOn ? _reminderDate : '',
        reminderTime: _reminderOn ? _reminderTime : '',
        reminderNote: _reminderNote.text.trim(),
        reminderFiredFor: '',
        createdAt: DateTime.now().toUtc().toIso8601String(),
      );
    }
    return base.copyWith(
      symbol: symbol,
      session: _session,
      status: _status,
      bias: _bias,
      catalyst: _catalyst,
      entry: _entry.text.trim(),
      exit: _exit.text.trim(),
      stop: _stop.text.trim(),
      target: _target.text.trim(),
      reviewDate: _reviewDate,
      thesis: _thesis.text.trim(),
      triggers: triggers(),
      screenshots: shots(),
      reminderOn: _reminderOn,
      reminderDate: _reminderOn ? _reminderDate : '',
      reminderTime: _reminderOn ? _reminderTime : '',
      reminderNote: _reminderNote.text.trim(),
    );
  }

  Future<void> _pickReviewDate() async {
    final initial = _reviewDate.isEmpty ? DateTime.now() : (DateTime.tryParse(_reviewDate) ?? DateTime.now());
    final picked = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(2100), helpText: 'Review date');
    if (picked != null && mounted) setState(() => _reviewDate = dateKey(picked));
  }

  Future<void> _pickReminderDate() async {
    final initial = DateTime.tryParse(_reminderDate) ?? DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(2100), helpText: 'Reminder date');
    if (picked != null && mounted) setState(() => _reminderDate = dateKey(picked));
  }

  Future<void> _pickReminderTime() async {
    final parts = _reminderTime.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 9, minute: int.tryParse(parts.length > 1 ? parts[1] : '30') ?? 30),
      helpText: 'Reminder time',
    );
    if (picked != null && mounted) {
      setState(() => _reminderTime = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _addScreenshots() async {
    final left = kWatchShotLimit - _screenshots.length;
    if (left <= 0) {
      widget.controller.showToast('Up to $kWatchShotLimit screenshots for a stock.', tone: 'info');
      return;
    }
    final urls = await widget.controller.pickScreenshots(limit: left > 6 ? 6 : left);
    if (urls == null || urls.isEmpty || !mounted) return;
    setState(() => _screenshots.addAll(urls.take(left)));
  }

  Future<void> _save() async {
    if (_saving) return;
    final symbol = _symbol.text.trim().toUpperCase();
    if (symbol.isEmpty) {
      widget.controller.showToast('Add a ticker symbol first.', tone: 'error');
      return;
    }
    if (_reminderOn && parseReminderSlot(_reminderDate, _reminderTime) == null) {
      widget.controller.showToast('Pick a valid reminder date and time.', tone: 'error');
      return;
    }
    setState(() => _saving = true);
    final saved = await widget.controller.saveWatchItem(_preview(), askPermission: _reminderOn);
    if (!mounted) return;
    if (saved == null) {
      setState(() => _saving = false);
      return;
    }
    if (saved.reminderOn && parseReminderSlot(saved.reminderDate, saved.reminderTime) != null) {
      final ok = await widget.controller.rescheduleReminder(saved, askPermission: false);
      if (!ok && widget.controller.mode != 'preview' && mounted) {
        widget.controller.showToast('Saved, but the phone declined the notification schedule. Check notification permissions.', tone: 'info');
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final preview = _preview();
    final status = reminderStatus(preview, DateTime.now());
    final statusColor = status.tone == 'good' ? p.green : (status.tone == 'warn' ? p.gold : p.muted);
    final priceFormatter = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,$ ]'))];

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
                  IconBtn(icon: Icons.arrow_back_ios_new_rounded, semanticLabel: 'Close stock editor', size: 38, iconSize: 16, onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _isEdit ? 'Edit stock' : 'New stock',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.sans(size: 16, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: _saving ? 'Saving' : 'Done',
                    child: Pressable(
                      onTap: _saving ? null : _save,
                      excludeSemantics: true,
                      pressedScale: 0.95,
                      child: Container(
                        height: 36,
                        constraints: const BoxConstraints(minWidth: 64),
                        padding: const EdgeInsets.symmetric(horizontal: 15),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(18)),
                        child: _saving
                            ? SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent))
                            : Text('Done', style: context.sans(size: 13, weight: FontWeight.w700, color: p.onAccent, height: 1.1)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 34 + MediaQuery.viewInsetsOf(context).bottom),
                children: [
                  VaultCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        VaultField(
                          label: 'Ticker symbol',
                          controller: _symbol,
                          hint: 'NVDA',
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 16,
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9.\-]'))],
                          style: context.mono(size: 18, weight: FontWeight.w800),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: VaultDropdown<String>(label: 'Session', value: _session, items: kWatchSessions, labelOf: (v) => v, onChanged: (v) => setState(() => _session = v ?? _session))),
                            const SizedBox(width: 10),
                            Expanded(child: VaultDropdown<String>(label: 'Status', value: _status, items: kWatchStatuses, labelOf: (v) => v, onChanged: (v) => setState(() => _status = v ?? _status))),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: VaultDropdown<String>(label: 'Bias', value: _bias, items: kWatchBiases, labelOf: (v) => v, onChanged: (v) => setState(() => _bias = v ?? _bias))),
                            const SizedBox(width: 10),
                            Expanded(child: VaultDropdown<String>(label: 'Catalyst', value: _catalyst, items: kWatchCatalysts, labelOf: (v) => v, onChanged: (v) => setState(() => _catalyst = v ?? _catalyst))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const SectionHeader('Price ladder', subtitle: 'Optional levels you are watching'),
                  const SizedBox(height: 9),
                  VaultCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: VaultField(label: 'Entry', controller: _entry, hint: '0.00', keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: priceFormatter)),
                            const SizedBox(width: 10),
                            Expanded(child: VaultField(label: 'Stop', controller: _stop, hint: '0.00', keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: priceFormatter)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: VaultField(label: 'Target', controller: _target, hint: '0.00', keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: priceFormatter)),
                            const SizedBox(width: 10),
                            Expanded(child: VaultField(label: 'Exit', controller: _exit, hint: '0.00', keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: priceFormatter)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('REVIEW DATE', style: context.eyebrow(size: 10)),
                                  const SizedBox(height: 6),
                                  Pressable(
                                    onTap: _pickReviewDate,
                                    semanticLabel: 'Review date ${_reviewDate.isEmpty ? 'not set' : _reviewDate}',
                                    excludeSemantics: true,
                                    child: Container(
                                      height: 50,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      decoration: BoxDecoration(
                                        color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
                                        borderRadius: BorderRadius.circular(15),
                                        border: Border.all(color: p.border),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.event_rounded, size: 16, color: p.muted),
                                          const SizedBox(width: 8),
                                          Expanded(child: Text(_reviewDate.isEmpty ? 'Optional' : shortDate(_reviewDate), style: _reviewDate.isEmpty ? context.sans(size: 14, color: p.faint, weight: FontWeight.w500) : context.mono(size: 13.5, weight: FontWeight.w700))),
                                          if (_reviewDate.isNotEmpty)
                                            Pressable(
                                              onTap: () => setState(() => _reviewDate = ''),
                                              semanticLabel: 'Clear review date',
                                              excludeSemantics: true,
                                              child: Icon(Icons.close_rounded, size: 17, color: p.muted),
                                            )
                                          else
                                            Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const SectionHeader('Thesis', subtitle: 'Why this stock is on your radar'),
                  const SizedBox(height: 9),
                  VaultField(label: 'Setup thesis', controller: _thesis, hint: 'Setup, catalyst, what would confirm or cancel it…', maxLines: 4, maxLength: 2000),
                  const SizedBox(height: 16),
                  SectionHeader(
                    'Triggers',
                    subtitle: '${_triggers.where((t) => t.done).length} of ${_triggers.length} triggered',
                    trailing: VaultButton(
                      label: 'Add trigger',
                      icon: Icons.add_rounded,
                      size: VaultButtonSize.xs,
                      onTap: () => setState(() {
                        if (_triggers.length < kWatchTriggerLimit) _triggers.add(_TriggerCtl('', false));
                      }),
                    ),
                  ),
                  const SizedBox(height: 9),
                  VaultCard(
                    padding: const EdgeInsets.all(12),
                    shadow: false,
                    child: _triggers.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                            child: Text('Add price or event triggers you are waiting for.', style: context.sans(size: 12, color: p.muted, weight: FontWeight.w500)),
                          )
                        : Column(
                            children: [
                              for (var i = 0; i < _triggers.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Pressable(
                                        onTap: () => setState(() => _triggers[i].done = !_triggers[i].done),
                                        semanticLabel: 'Trigger ${i + 1} ${_triggers[i].done ? 'completed' : 'open'}',
                                        excludeSemantics: true,
                                        child: Icon(
                                          _triggers[i].done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                          size: 22,
                                          color: _triggers[i].done ? p.green : p.muted,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: _triggers[i].ctl,
                                          maxLength: 200,
                                          style: context.sans(size: 13.5, weight: FontWeight.w600, color: _triggers[i].done ? p.muted : p.ink),
                                          decoration: InputDecoration(
                                            hintText: 'e.g. Holds 20-day MA on volume',
                                            counterText: '',
                                            hintStyle: TextStyle(color: p.faint, fontFamily: 'Manrope', fontSize: 12.5, height: 1.3),
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
                                            filled: true,
                                            fillColor: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
                                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.border)),
                                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.accent, width: 1.5)),
                                          ),
                                        ),
                                      ),
                                      IconBtn(icon: Icons.close_rounded, semanticLabel: 'Remove trigger ${i + 1}', size: 34, iconSize: 16, onTap: () => setState(() => _triggers.removeAt(i).dispose())),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 16),
                  const SectionHeader('Reminder', subtitle: 'Fires as a phone notification at the time you pick'),
                  const SizedBox(height: 9),
                  VaultCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(color: _reminderOn ? p.accentSoft : p.surfaceAlt.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(13)),
                              alignment: Alignment.center,
                              child: Icon(Icons.notifications_active_rounded, size: 20, color: _reminderOn ? p.accent : p.muted),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Send me a reminder', style: context.sans(size: 14, weight: FontWeight.w800)),
                                  const SizedBox(height: 2),
                                  Text('A local notification on this phone.', style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted)),
                                ],
                              ),
                            ),
                            VaultSwitch(value: _reminderOn, label: 'Reminder on', onChanged: (v) => setState(() => _reminderOn = v)),
                          ],
                        ),
                        if (_reminderOn) ...[
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('DATE', style: context.eyebrow(size: 10)),
                                    const SizedBox(height: 6),
                                    Pressable(
                                      onTap: _pickReminderDate,
                                      semanticLabel: 'Reminder date $_reminderDate',
                                      excludeSemantics: true,
                                      child: Container(
                                        height: 50,
                                        padding: const EdgeInsets.symmetric(horizontal: 13),
                                        decoration: BoxDecoration(
                                          color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
                                          borderRadius: BorderRadius.circular(15),
                                          border: Border.all(color: p.border),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(Icons.calendar_today_rounded, size: 15, color: p.muted),
                                            const SizedBox(width: 8),
                                            Expanded(child: Text(shortDate(_reminderDate), style: context.mono(size: 13, weight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 4,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('TIME', style: context.eyebrow(size: 10)),
                                    const SizedBox(height: 6),
                                    Pressable(
                                      onTap: _pickReminderTime,
                                      semanticLabel: 'Reminder time $_reminderTime',
                                      excludeSemantics: true,
                                      child: Container(
                                        height: 50,
                                        padding: const EdgeInsets.symmetric(horizontal: 13),
                                        decoration: BoxDecoration(
                                          color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
                                          borderRadius: BorderRadius.circular(15),
                                          border: Border.all(color: p.border),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(Icons.schedule_rounded, size: 15, color: p.muted),
                                            const SizedBox(width: 8),
                                            Text(_reminderTime, style: context.mono(size: 13, weight: FontWeight.w700)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          VaultField(
                            label: 'Reminder message',
                            controller: _reminderNote,
                            hint: 'What should the notification remind you?',
                            maxLength: 200,
                            maxLines: 2,
                            onChanged: (_) => setState(() {}),
                            helper: 'Leave empty to use the levels and next open trigger.',
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: statusColor.withValues(alpha: p.isDark ? 0.14 : 0.09), borderRadius: BorderRadius.circular(13), border: Border.all(color: statusColor.withValues(alpha: 0.35))),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.info_outline_rounded, size: 16, color: statusColor),
                                const SizedBox(width: 8),
                                Expanded(child: Text(status.text, style: context.sans(size: 12, weight: FontWeight.w600, color: p.inkDim, height: 1.4))),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          VaultCard(
                            padding: const EdgeInsets.all(12),
                            shadow: false,
                            color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.35 : 0.4),
                            borderColor: Colors.transparent,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('NOTIFICATION PREVIEW', style: context.eyebrow(size: 8.8, color: p.muted)),
                                const SizedBox(height: 6),
                                Text(reminderTitle(preview), style: context.sans(size: 13.5, weight: FontWeight.w800)),
                                const SizedBox(height: 3),
                                Text(reminderMessage(preview), style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted, height: 1.42)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Pressable(
                              onTap: widget.controller.testReminder,
                              semanticLabel: 'Test phone notifications',
                              excludeSemantics: true,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                                child: Text('Test phone notifications', style: context.sans(size: 12, weight: FontWeight.w700, color: p.accent)),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionHeader(
                    'Screenshots',
                    subtitle: '${_screenshots.length} of $kWatchShotLimit attached',
                    trailing: VaultButton(label: 'Add', icon: Icons.add_photo_alternate_outlined, size: VaultButtonSize.xs, onTap: _addScreenshots),
                  ),
                  const SizedBox(height: 9),
                  if (_screenshots.isEmpty)
                    VaultCard(
                      padding: const EdgeInsets.all(16),
                      shadow: false,
                      child: Row(
                        children: [
                          Icon(Icons.image_outlined, size: 22, color: p.muted),
                          const SizedBox(width: 10),
                          Expanded(child: Text('Attach charts or notes for this stock.', style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted))),
                        ],
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final url in _screenshots)
                          Stack(
                            children: [
                              VaultImage(controller: widget.controller, url: url, width: 96, height: 96, radius: 14, onTap: () => openShotViewer(context, widget.controller, _screenshots, _screenshots.indexOf(url))),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: Pressable(
                                  onTap: () => setState(() => _screenshots.remove(url)),
                                  semanticLabel: 'Remove screenshot',
                                  excludeSemantics: true,
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                    alignment: Alignment.center,
                                    child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  const SizedBox(height: 24),
                  VaultButton(
                    label: _saving ? 'Saving…' : (_isEdit ? 'Save changes' : 'Add to watchlist'),
                    icon: Icons.check_rounded,
                    variant: VaultButtonVariant.primary,
                    expand: true,
                    busy: _saving,
                    onTap: _save,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
