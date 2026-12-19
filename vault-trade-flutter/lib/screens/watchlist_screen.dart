// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/format.dart';
import '../logic/reminders.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/ui.dart';
import 'watch_detail_screen.dart';
import 'watch_editor_screen.dart';

void openWatchDetail(BuildContext context, VaultController controller, WatchItem item) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WatchDetailScreen(controller: controller, item: item)));
}

void openWatchEditor(BuildContext context, VaultController controller, {WatchItem? item}) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WatchEditorScreen(controller: controller, item: item)));
}

Color watchBiasColor(VaultPalette p, String bias) => switch (bias) {
      'Bullish' => p.green,
      'Bearish' => p.red,
      _ => p.muted,
    };

Color watchStatusColor(VaultPalette p, String status) => switch (status) {
      'Planned' => p.accent,
      'Entered' => p.green,
      'Exited' => p.gold,
      'Passed' => p.red,
      _ => p.muted,
    };

/// Watchlist: desktop-style summary strip, compact reminders, three dropdown
/// filters plus search, and stock cards with inline session and status menus.
class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({super.key, required this.controller});
  final VaultController controller;

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  final TextEditingController _search = TextEditingController();
  String _status = 'All';
  String _session = 'All';
  String _sort = 'pinned';

  VaultController get controller => widget.controller;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<WatchItem> _filtered() {
    final query = _search.text.trim().toLowerCase();
    final list = controller.watchlist.where((w) {
      if (_status != 'All' && w.status != _status) return false;
      if (_session != 'All' && w.session != _session) return false;
      if (query.isEmpty) return true;
      return w.symbol.toLowerCase().contains(query) ||
          w.thesis.toLowerCase().contains(query) ||
          w.reminderNote.toLowerCase().contains(query) ||
          w.notes.any((n) => n.text.toLowerCase().contains(query));
    }).toList();
    switch (_sort) {
      case 'symbol':
        list.sort((a, b) => a.symbol.compareTo(b.symbol));
      case 'reminder':
        list.sort((a, b) {
          final sa = parseReminderSlot(a.reminderDate, a.reminderTime);
          final sb = parseReminderSlot(b.reminderDate, b.reminderTime);
          if (sa == null && sb == null) return a.symbol.compareTo(b.symbol);
          if (sa == null) return 1;
          if (sb == null) return -1;
          return sa.at.compareTo(sb.at);
        });
      case 'status':
        list.sort((a, b) => kWatchStatuses.indexOf(a.status).compareTo(kWatchStatuses.indexOf(b.status)));
      default:
        list.sort((a, b) {
          if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
          return b.createdAt.compareTo(a.createdAt);
        });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final all = controller.watchlist;
        final list = _filtered();
        final reminders = controller.upcomingReminders;
        int countOf(String s) => all.where((w) => w.status == s).length;
        final filtersActive = _status != 'All' || _session != 'All' || _search.text.trim().isNotEmpty;

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 118),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('MARKET PREP', style: context.eyebrow(size: 8.6, color: p.muted)),
                      const SizedBox(height: 2),
                      Text('Watchlist', style: context.sans(size: 17, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1)),
                    ],
                  ),
                ),
                VaultButton(
                  label: 'Add stock',
                  icon: Icons.add_rounded,
                  size: VaultButtonSize.sm,
                  variant: VaultButtonVariant.primary,
                  onTap: () => openWatchEditor(context, controller),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _SummaryStrip(total: all.length, planned: countOf('Planned'), entered: countOf('Entered'), exited: countOf('Exited'), passed: countOf('Passed')),
            const SizedBox(height: 10),
            if (reminders.isNotEmpty) ...[
              SectionHeader('Upcoming reminders', subtitle: '${reminders.length} scheduled · they fire on this phone'),
              const SizedBox(height: 6),
              SizedBox(
                height: 80,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: reminders.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => _ReminderCard(item: reminders[i], controller: controller),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (all.isNotEmpty) ...[
              _SearchField(controller: _search, onChanged: (_) => setState(() {})),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _FilterSelect(
                      semanticLabel: 'Session filter',
                      value: _session,
                      items: ['All', ...kWatchSessions],
                      labelOf: (v) => v == 'All' ? 'All sessions' : v,
                      onChanged: (v) => setState(() => _session = v),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _FilterSelect(
                      semanticLabel: 'Status filter',
                      value: _status,
                      items: ['All', ...kWatchStatuses],
                      labelOf: (v) => v == 'All' ? 'All statuses' : v,
                      onChanged: (v) => setState(() => _status = v),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _FilterSelect(
                      semanticLabel: 'Sort watchlist',
                      value: _sort,
                      items: const ['pinned', 'symbol', 'reminder', 'status'],
                      labelOf: (v) => switch (v) { 'symbol' => 'Symbol A–Z', 'reminder' => 'Reminder time', 'status' => 'Status', _ => 'Recently added' },
                      onChanged: (v) => setState(() => _sort = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (all.isEmpty)
              _EmptyWatchlist(onAdd: () => openWatchEditor(context, controller))
            else if (list.isEmpty)
              VaultCard(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                radius: 12,
                shadow: false,
                child: Column(
                  children: [
                    Icon(Icons.filter_alt_off_rounded, size: 24, color: p.muted),
                    const SizedBox(height: 6),
                    Text('No stocks match these filters', style: context.sans(size: 13.5, weight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text('Try another status, session or search phrase.', textAlign: TextAlign.center, style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted)),
                    const SizedBox(height: 10),
                    VaultButton(
                      label: 'Clear filters',
                      size: VaultButtonSize.sm,
                      onTap: () => setState(() {
                        _status = 'All';
                        _session = 'All';
                        _search.clear();
                      }),
                    ),
                  ],
                ),
              )
            else ...[
              for (final item in list) ...[
                _WatchCard(
                  item: item,
                  controller: controller,
                  onTap: () => openWatchDetail(context, controller, item),
                  onPin: () => controller.toggleWatchPin(item.id),
                ),
                const SizedBox(height: 6),
              ],
              if (filtersActive)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('Showing ${list.length} of ${all.length} stocks', style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.muted)),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.total, required this.planned, required this.entered, required this.exited, required this.passed});
  final int total, planned, entered, exited, passed;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      radius: 12,
      shadow: false,
      child: Row(
        children: [
          _SummaryCell(label: 'Marked', value: total, first: true),
          _SummaryCell(label: 'Planned', value: planned),
          _SummaryCell(label: 'Entered', value: entered, color: entered > 0 ? p.green : null),
          _SummaryCell(label: 'Exited', value: exited),
          _SummaryCell(label: 'Passed', value: passed, color: passed > 0 ? p.red : null),
        ],
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({required this.label, required this.value, this.first = false, this.color});
  final String label;
  final int value;
  final bool first;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          border: first ? null : Border(left: BorderSide(color: p.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(label.toUpperCase(), style: context.eyebrow(size: 7.4, color: p.muted)),
            ),
            const SizedBox(height: 2),
            Text('$value', style: context.mono(size: 13, weight: FontWeight.w800, color: color ?? p.ink, height: 1.1)),
          ],
        ),
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.item, required this.controller});
  final WatchItem item;
  final VaultController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final now = DateTime.now();
    final status = reminderStatus(item, now);
    final slot = parseReminderSlot(item.reminderDate, item.reminderTime);
    final tone = status.tone == 'good' ? p.green : (status.tone == 'warn' ? p.gold : p.muted);
    return Pressable(
      onTap: () => openWatchDetail(context, controller, item),
      semanticLabel: 'Reminder for ${item.symbol}: ${status.text}',
      excludeSemantics: true,
      pressedScale: 0.98,
      child: Container(
        width: 198,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.notifications_active_rounded, size: 13, color: tone),
                const SizedBox(width: 4),
                Text(item.symbol, style: context.mono(size: 12, weight: FontWeight.w800)),
                const Spacer(),
                Text(slot == null ? '—' : '${slot.at.month}/${slot.at.day}', style: context.mono(size: 9.5, weight: FontWeight.w600, color: p.muted)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              slot == null ? 'Add a time' : '${slot.time} · ${slot.at.day == now.day && slot.at.month == now.month && slot.at.year == now.year ? 'Today' : kWeekdayShort[slot.at.weekday - 1]}',
              style: context.sans(size: 11.5, weight: FontWeight.w700, color: p.ink),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: Text(
                item.reminderNote.trim().isEmpty ? status.text : item.reminderNote.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.sans(size: 10, weight: FontWeight.w500, color: p.muted, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return SizedBox(
      height: 36,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: context.sans(size: 12.5, weight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: 'Search ticker, thesis or note',
          hintStyle: context.sans(size: 12, weight: FontWeight.w500, color: p.muted),
          prefixIcon: Icon(Icons.search_rounded, size: 17, color: p.muted),
          prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  icon: Icon(Icons.close_rounded, size: 16, color: p.muted),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          filled: true,
          fillColor: p.isDark ? p.surface : p.surface,
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: p.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: p.accent, width: 1.3)),
        ),
      ),
    );
  }
}

class _FilterSelect extends StatelessWidget {
  const _FilterSelect({
    required this.semanticLabel,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });
  final String semanticLabel;
  final String value;
  final List<String> items;
  final String Function(String) labelOf;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Semantics(
      label: semanticLabel,
      container: true,
      explicitChildNodes: true,
      child: Container(
        height: 36,
        padding: const EdgeInsets.only(left: 8, right: 4),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: p.border),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            isDense: true,
            dropdownColor: p.surface,
            borderRadius: BorderRadius.circular(10),
            icon: Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: p.muted),
            style: context.sans(size: 10.8, weight: FontWeight.w600, color: p.ink),
            selectedItemBuilder: (ctx) => [
              for (final item in items)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(labelOf(item), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.8, weight: FontWeight.w600, color: p.ink)),
                ),
            ],
            items: [
              for (final item in items)
                DropdownMenuItem<String>(
                  value: item,
                  child: Text(labelOf(item), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 12, weight: FontWeight.w600, color: p.ink)),
                ),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ),
    );
  }
}

class _InlineSelect extends StatelessWidget {
  const _InlineSelect({
    required this.value,
    required this.items,
    required this.semanticLabel,
    required this.onChanged,
    this.dotColor,
  });
  final String value;
  final List<String> items;
  final String semanticLabel;
  final ValueChanged<String> onChanged;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return PopupMenuButton<String>(
      tooltip: semanticLabel,
      initialValue: value,
      onSelected: onChanged,
      color: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: p.border)),
      padding: EdgeInsets.zero,
      itemBuilder: (ctx) => [
        for (final option in items)
          PopupMenuItem<String>(
            value: option,
            height: 36,
            child: Row(
              children: [
                Expanded(child: Text(option, style: context.sans(size: 12.5, weight: option == value ? FontWeight.w800 : FontWeight.w600, color: option == value ? p.accent : p.ink))),
                if (option == value) Icon(Icons.check_rounded, size: 15, color: p.accent),
              ],
            ),
          ),
      ],
      child: Semantics(
        label: value,
        button: true,
        excludeSemantics: true,
        child: Container(
          height: 26,
          padding: const EdgeInsets.only(left: 7, right: 3),
          decoration: BoxDecoration(
            color: p.isDark ? p.surfaceAlt : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: p.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(width: 5, height: 5, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
                const SizedBox(width: 4),
              ],
              Text(value, style: context.sans(size: 10.3, weight: FontWeight.w600, color: p.inkDim)),
              Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _WatchCard extends StatelessWidget {
  const _WatchCard({required this.item, required this.controller, required this.onTap, required this.onPin});
  final WatchItem item;
  final VaultController controller;
  final VoidCallback onTap;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final bias = watchBiasColor(p, item.bias);
    final status = watchStatusColor(p, item.status);
    final rem = reminderStatus(item, DateTime.now());
    final remTone = rem.tone == 'good' ? p.green : (rem.tone == 'warn' ? p.gold : p.muted);
    final doneTriggers = item.triggers.where((t) => t.d).length;
    final meta = [
      if (item.catalyst != 'None') item.catalyst,
      if (item.triggers.isNotEmpty) '$doneTriggers/${item.triggers.length} triggers',
      if (item.notes.isNotEmpty) '${item.notes.length} note${item.notes.length == 1 ? '' : 's'}',
    ].join(' · ');
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(10, 8, 7, 9),
      radius: 11,
      shadow: false,
      onTap: onTap,
      semanticLabel: '${item.symbol}, ${item.status}, ${item.bias}. Entry ${item.entry}, stop ${item.stop}, target ${item.target}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(item.symbol, style: context.mono(size: 15, weight: FontWeight.w800, letterSpacing: 0.1)),
                        const SizedBox(width: 6),
                        Container(width: 5, height: 5, decoration: BoxDecoration(color: bias, shape: BoxShape.circle)),
                        const SizedBox(width: 3),
                        Text(item.bias, style: context.sans(size: 10, weight: FontWeight.w700, color: bias)),
                      ],
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.3, weight: FontWeight.w500, color: p.muted)),
                    ],
                  ],
                ),
              ),
              IconBtn(
                icon: item.pinned ? Icons.star_rounded : Icons.star_border_rounded,
                semanticLabel: item.pinned ? 'Unpin ${item.symbol}' : 'Pin ${item.symbol}',
                tone: item.pinned ? p.gold : p.faint,
                size: 30,
                iconSize: 18,
                onTap: onPin,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _InlineSelect(
                value: item.session,
                items: kWatchSessions,
                semanticLabel: 'Session for ${item.symbol}',
                onChanged: (v) => controller.saveWatchItem(item.copyWith(session: v)),
              ),
              const SizedBox(width: 5),
              _InlineSelect(
                value: item.status,
                items: kWatchStatuses,
                semanticLabel: 'Status for ${item.symbol}',
                dotColor: status,
                onChanged: (v) => controller.saveWatchItem(item.copyWith(status: v)),
              ),
              const Spacer(),
              Icon(Icons.chevron_right_rounded, size: 17, color: p.faint),
            ],
          ),
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(color: p.isDark ? p.surfaceAlt : const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(7)),
            child: Row(
              children: [
                _LevelCol(label: 'Entry', value: item.entry),
                _LevelCol(label: 'Stop', value: item.stop, color: item.stop.trim().isEmpty ? null : p.red),
                _LevelCol(label: 'Target', value: item.target, color: item.target.trim().isEmpty ? null : p.green),
                _LevelCol(label: 'Exit', value: item.exit),
              ],
            ),
          ),
          if (item.reminderOn) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.notifications_active_rounded, size: 12, color: remTone),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    formatReminderSlotForItem(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.sans(size: 10.2, weight: FontWeight.w600, color: remTone),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LevelCol extends StatelessWidget {
  const _LevelCol({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: context.eyebrow(size: 7, color: p.muted)),
          const SizedBox(height: 1),
          Text(
            value.trim().isEmpty ? '—' : value.trim(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.mono(size: 10.4, weight: FontWeight.w700, color: value.trim().isEmpty ? p.faint : (color ?? p.ink)),
          ),
        ],
      ),
    );
  }
}

class _EmptyWatchlist extends StatelessWidget {
  const _EmptyWatchlist({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      radius: 12,
      shadow: false,
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: Icon(Icons.star_outline_rounded, size: 22, color: p.accent),
          ),
          const SizedBox(height: 10),
          Text('Nothing on the radar yet', style: context.sans(size: 14.5, weight: FontWeight.w800), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            'Add a stock with its levels, thesis, triggers and a reminder. When the time comes, this phone will notify you.',
            textAlign: TextAlign.center,
            style: context.sans(size: 11.2, color: p.muted, weight: FontWeight.w500, height: 1.4),
          ),
          const SizedBox(height: 12),
          VaultButton(label: 'Add first stock', icon: Icons.add_rounded, variant: VaultButtonVariant.primary, expand: true, onTap: onAdd),
        ],
      ),
    );
  }
}
