// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/ledger.dart';
import '../widgets/top_bar.dart';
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

/// Reference status colors: Entered cyan, Exited green, Planned ink,
/// Watching muted, Passed faint.
Color watchStatusColor(VaultPalette p, String status) => switch (status) {
      'Entered' => p.accent,
      'Exited' => p.green,
      'Planned' => p.ink,
      'Passed' => p.faint,
      _ => p.muted,
    };

const List<String> _summaryTabs = ['Marked', 'Planned', 'Entered', 'Exited', 'Passed'];
const List<({String value, String label})> _sortOptions = [
  (value: 'pinned', label: 'Pinned first'),
  (value: 'recent', label: 'Recently added'),
  (value: 'symbol', label: 'Ticker A–Z'),
];

/// Watchlist (page 5): clickable summary strip, 44px search and filter button,
/// Filter & Sort sheet, and hairline stock rows with pin, bias tag, bell and
/// status; long-press selection lives in the detail screen actions.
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
      case 'recent':
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      default:
        list.sort((a, b) {
          if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
          return b.createdAt.compareTo(a.createdAt);
        });
    }
    return list;
  }

  int get _activeFilterCount {
    var count = 0;
    if (_status != 'All') count++;
    if (_session != 'All') count++;
    if (_sort != 'pinned') count++;
    return count;
  }

  void _clearFilters() {
    setState(() {
      _status = 'All';
      _session = 'All';
      _sort = 'pinned';
      _search.clear();
    });
  }

  Future<void> _openFilterSheet(int shownCount, int Function(String status, String session) countFor) {
    var draftStatus = _status;
    var draftSession = _session;
    var draftSort = _sort;
    return showVaultSheet<void>(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final p = sheetCtx.vp;
          Widget chip(String label, bool selected, VoidCallback onTap) => Pressable(
                onTap: onTap,
                semanticLabel: '$label${selected ? ', selected' : ''}',
                excludeSemantics: true,
                pressedScale: 0.96,
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: selected ? p.accentSoft : p.surface,
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(color: selected ? p.accent.withValues(alpha: 0.45) : p.borderStrong),
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Text(label, style: sheetCtx.sans(size: 12.5, weight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? p.accent : p.inkDim, height: 1.1)),
                  ),
                ),
              );
          final count = countFor(draftStatus, draftSession);
          return VaultSheet(
            title: 'Filter & sort',
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
            trailing: TextAction(
              label: 'Reset',
              onTap: () => setSheetState(() {
                draftStatus = 'All';
                draftSession = 'All';
                draftSort = 'pinned';
              }),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('SESSION', style: sheetCtx.eyebrow(size: 10)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    chip('All sessions', draftSession == 'All', () => setSheetState(() => draftSession = 'All')),
                    for (final s in kWatchSessions) chip(s, draftSession == s, () => setSheetState(() => draftSession = s)),
                  ],
                ),
                const SizedBox(height: 18),
                Text('STATUS', style: sheetCtx.eyebrow(size: 10)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    chip('All statuses', draftStatus == 'All', () => setSheetState(() => draftStatus = 'All')),
                    for (final s in kWatchStatuses) chip(s, draftStatus == s, () => setSheetState(() => draftStatus = s)),
                  ],
                ),
                const SizedBox(height: 18),
                Text('SORT BY', style: sheetCtx.eyebrow(size: 10)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in _sortOptions) chip(option.label, draftSort == option.value, () => setSheetState(() => draftSort = option.value)),
                  ],
                ),
                const SizedBox(height: 22),
                VaultButton(
                  label: 'Show $count stock${count == 1 ? '' : 's'}',
                  variant: VaultButtonVariant.primary,
                  expand: true,
                  onTap: () {
                    setState(() {
                      _status = draftStatus;
                      _session = draftSession;
                      _sort = draftSort;
                    });
                    Navigator.of(sheetCtx).pop();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final all = controller.watchlist;
        final list = _filtered();
        final query = _search.text.trim();
        int countOf(String status, String session) => all.where((w) {
              if (status != 'All' && w.status != status) return false;
              if (session != 'All' && w.session != session) return false;
              return true;
            }).length;
        final filtersActive = _session != 'All' || _status != 'All';

        return Column(
          children: [
            PageTopBar(
              controller: controller,
              title: 'Watchlist',
              actions: [
                if (all.isNotEmpty)
                  IconBtn(
                    icon: Icons.file_download_outlined,
                    semanticLabel: 'Share watchlist as PDF',
                    size: 40,
                    iconSize: 19,
                    onTap: controller.pdfBusy ? null : () => controller.shareWatchlistPdf(),
                  ),
                IconBtn(icon: Icons.add_rounded, semanticLabel: 'Add stock', size: 40, iconSize: 22, onTap: () => openWatchEditor(context, controller)),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 12, bottom: 132),
                children: [
                  if (all.isEmpty)
                    EmptyBlock(
                      icon: Icons.star_outline_rounded,
                      title: 'No stocks yet',
                      body: 'Keep a short list of setups you are waiting on. Triggers, notes and reminders stay on this phone.',
                      topPadding: 48,
                      actions: [
                        PillButton(label: 'Add stock', icon: Icons.add_rounded, primary: true, height: 40, padding: 16, onTap: () => openWatchEditor(context, controller)),
                        PillButton(label: controller.importing ? 'Loading sample…' : 'Load sample vault', icon: Icons.auto_awesome_outlined, height: 40, padding: 16, onTap: controller.importing ? null : controller.loadDemoData),
                      ],
                    )
                  else ...[
                    // Summary strip: Marked / Planned / Entered / Exited / Passed.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
                        child: Row(
                          children: [
                            for (final tab in _summaryTabs)
                              Builder(builder: (context) {
                                final statusValue = tab == 'Marked' ? 'All' : tab;
                                final active = _status == statusValue;
                                final count = tab == 'Marked' ? all.length : countOf(tab, 'All');
                                return Expanded(
                                  child: Semantics(
                                    button: true,
                                    selected: active,
                                    label: '$tab, $count stock${count == 1 ? '' : 's'}',
                                    onTap: () => setState(() => _status = active && tab != 'Marked' ? 'All' : statusValue),
                                    child: Pressable(
                                      onTap: () => setState(() => _status = active && tab != 'Marked' ? 'All' : statusValue),
                                      excludeSemantics: true,
                                      button: false,
                                      pressedScale: 0.97,
                                      child: Container(
                                        height: 58,
                                        decoration: BoxDecoration(
                                          color: active ? p.accentSoft : Colors.transparent,
                                          border: Border(bottom: BorderSide(color: active ? p.accent : Colors.transparent, width: 2)),
                                        ),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text('$count', style: context.mono(size: 16, weight: FontWeight.w800, color: active ? p.accent : p.ink, height: 1.05)),
                                            ),
                                            const SizedBox(height: 3),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(tab, style: context.sans(size: 9.5, weight: FontWeight.w600, color: active ? p.accent : p.muted, height: 1.1)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Search + filter.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 44,
                              padding: const EdgeInsets.only(left: 12, right: 4),
                              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.border)),
                              child: Row(
                                children: [
                                  Icon(Icons.search_rounded, size: 18, color: p.muted),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: TextField(
                                      controller: _search,
                                      onChanged: (_) => setState(() {}),
                                      textInputAction: TextInputAction.search,
                                      style: context.sans(size: 13.5, weight: FontWeight.w600, color: p.ink),
                                      decoration: InputDecoration(
                                        isCollapsed: true,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        filled: false,
                                        contentPadding: EdgeInsets.zero,
                                        hintText: 'Search ticker, thesis, note…',
                                        hintStyle: context.sans(size: 13.5, weight: FontWeight.w500, color: p.faint),
                                      ),
                                    ),
                                  ),
                                  if (_search.text.isNotEmpty)
                                    Pressable(
                                      onTap: () => setState(_search.clear),
                                      semanticLabel: 'Clear search',
                                      excludeSemantics: true,
                                      child: Container(
                                        width: 32,
                                        height: 36,
                                        alignment: Alignment.center,
                                        child: Icon(Icons.close_rounded, size: 16, color: p.muted),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconBtn(
                            icon: Icons.tune_rounded,
                            semanticLabel: 'Filter and sort',
                            size: 44,
                            iconSize: 19,
                            filled: true,
                            active: _activeFilterCount > 0,
                            badge: _activeFilterCount > 0 ? '$_activeFilterCount' : null,
                            onTap: () => _openFilterSheet(list.length, countOf),
                          ),
                        ],
                      ),
                    ),

                    if (filtersActive) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${_session == 'All' ? 'All sessions' : _session} · ${_status == 'All' ? 'All statuses' : _status}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.muted),
                              ),
                            ),
                            TextAction(label: 'Clear', onTap: () => setState(() {
                                  _status = 'All';
                                  _session = 'All';
                                })),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),

                    if (list.isEmpty)
                      EmptyBlock(
                        icon: Icons.search_off_rounded,
                        title: 'No stocks match',
                        body: query.isEmpty ? 'Nothing matches the current filters. Clear them to see every stock again.' : 'No stock matches “$query”. Try another search or clear the filters.',
                        actions: [
                          PillButton(label: 'Clear filters', height: 38, onTap: _clearFilters),
                        ],
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
                          child: Column(
                            children: [
                              for (var i = 0; i < list.length; i++)
                                _WatchRow(
                                  item: list[i],
                                  last: i == list.length - 1,
                                  onTap: () => openWatchDetail(context, controller, list[i]),
                                  onPin: () => controller.toggleWatchPin(list[i].id),
                                ),
                            ],
                          ),
                        ),
                      ),
                    const AppSignature(padding: EdgeInsets.fromLTRB(20, 22, 20, 4)),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _WatchRow extends StatelessWidget {
  const _WatchRow({required this.item, required this.last, required this.onTap, required this.onPin});
  final WatchItem item;
  final bool last;
  final VoidCallback onTap;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final biasColor = watchBiasColor(p, item.bias);
    final statusColor = watchStatusColor(p, item.status);
    final done = item.triggers.where((t) => t.d).length;
    final meta = '${item.catalyst} · $done/${item.triggers.length} trig · ${item.notes.length} note${item.notes.length == 1 ? '' : 's'}';
    return Container(
      decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.border))),
      child: Row(
        children: [
          Pressable(
            onTap: onPin,
            semanticLabel: item.pinned ? 'Unpin ${item.symbol}' : 'Pin ${item.symbol}',
            excludeSemantics: true,
            haptic: true,
            child: SizedBox(
              width: 42,
              height: 62,
              child: Center(
                child: Icon(
                  item.pinned ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 21,
                  color: item.pinned ? p.accent : p.faint,
                ),
              ),
            ),
          ),
          Expanded(
            child: Pressable(
              onTap: onTap,
              semanticLabel: '${item.symbol}, ${item.bias}, ${item.status}, ${item.session}, $meta. Open stock.',
              excludeSemantics: true,
              pressedScale: 0.99,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 12, 10, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(item.symbol, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono(size: 14, weight: FontWeight.w700, color: p.ink, letterSpacing: -0.2)),
                                ),
                                const SizedBox(width: 7),
                                Text(item.bias, style: context.sans(size: 10.5, weight: FontWeight.w700, color: biasColor, height: 1.1)),
                                if (item.reminderOn) ...[
                                  const SizedBox(width: 6),
                                  Icon(Icons.notifications_none_rounded, size: 13, color: p.muted),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(item.status, style: context.sans(size: 11.5, weight: FontWeight.w700, color: statusColor, height: 1.15)),
                          const SizedBox(height: 3),
                          Text(item.session, style: context.sans(size: 10, weight: FontWeight.w500, color: p.faint, height: 1.15)),
                        ],
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, size: 16, color: p.faint),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
