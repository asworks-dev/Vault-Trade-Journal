// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../theme/tokens.dart';
import 'all_time_analysis_screen.dart';
import 'consistency_screen.dart';
import 'journal_screen.dart';
import 'playbook_screen.dart';
import 'watchlist_screen.dart';

/// Top-level frame: the active page (each page brings its own 48px top bar
/// with the Sync icon left of the Settings gear) and the V5 pill-morph
/// capsule navigation floating over the content.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, required this.controller});

  final VaultController controller;

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _seenReminderNonce = 0;

  VaultController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _seenReminderNonce = controller.reminderFocusNonce;
    controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (controller.reminderFocusNonce == _seenReminderNonce) return;
    _seenReminderNonce = controller.reminderFocusNonce;
    final id = controller.reminderFocusItemId;
    controller.clearReminderFocus();
    if (id == null || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final item = controller.watchlist.where((w) => w.id == id).firstOrNull;
      if (item == null) return;
      openWatchDetail(context, controller, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final showWatch = controller.settings.watchlist;
        return Scaffold(
          backgroundColor: p.bg,
          extendBody: true,
          body: IndexedStack(
            index: controller.tab,
            children: [
              JournalScreen(controller: controller),
              PlaybookScreen(controller: controller),
              AllTimeAnalysisScreen(controller: controller),
              ConsistencyScreen(controller: controller),
              if (showWatch) WatchlistScreen(controller: controller) else const SizedBox.shrink(),
            ],
          ),
          bottomNavigationBar: _MorphNav(controller: controller),
        );
      },
    );
  }
}

class _NavEntry {
  const _NavEntry({required this.icon, required this.activeIcon, required this.label, required this.tab});
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int tab;
}

const Curve _navCurve = Cubic(0.23, 1, 0.32, 1);

/// V5 pill-morph capsule: the active tab expands (flex 2.35) into an accent
/// pill with icon and label; idle tabs keep the icon and a 3px dot. Holding an
/// idle tab peeks its label above the bar and double-tapping the active tab
/// pins every label under its icon.
class _MorphNav extends StatefulWidget {
  const _MorphNav({required this.controller});
  final VaultController controller;

  @override
  State<_MorphNav> createState() => _MorphNavState();
}

class _MorphNavState extends State<_MorphNav> {
  Timer? _holdTimer;
  int? _peekTab;
  bool _pinned = false;

  VaultController get controller => widget.controller;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  List<_NavEntry> get _entries => [
        const _NavEntry(icon: Icons.edit_note_rounded, activeIcon: Icons.edit_note_rounded, label: 'Journal', tab: 0),
        const _NavEntry(icon: Icons.menu_book_rounded, activeIcon: Icons.menu_book_rounded, label: 'Playbook', tab: 1),
        const _NavEntry(icon: Icons.bar_chart_rounded, activeIcon: Icons.bar_chart_rounded, label: 'Analysis', tab: 2),
        const _NavEntry(icon: Icons.grid_view_rounded, activeIcon: Icons.grid_view_rounded, label: 'Consistency', tab: 3),
        if (controller.settings.watchlist)
          const _NavEntry(icon: Icons.star_outline_rounded, activeIcon: Icons.star_rounded, label: 'Watchlist', tab: 4),
      ];

  void _startHold(_NavEntry entry) {
    _holdTimer?.cancel();
    if (controller.tab == entry.tab) return;
    _holdTimer = Timer(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() => _peekTab = entry.tab);
    });
  }

  void _endHold() {
    _holdTimer?.cancel();
    if (_peekTab != null && mounted) setState(() => _peekTab = null);
  }

  void _tap(_NavEntry entry) {
    _endHold();
    if (controller.tab == entry.tab) return;
    HapticFeedback.selectionClick();
    controller.setTab(entry.tab);
  }

  void _doubleTap(_NavEntry entry) {
    if (controller.tab != entry.tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pinned = !_pinned;
      _peekTab = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final reduce = context.reduceMotion;
    final entries = _entries;
    final activeTab = controller.tab;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Align(
        alignment: Alignment.center,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: LayoutBuilder(
            builder: (context, constraints) {
              const horizontalPad = 6.0;
              const slotGap = 4.0;
              final innerWidth = constraints.maxWidth - horizontalPad * 2;
              final widths = <double>[];
              var totalFlex = 0.0;
              for (final entry in entries) {
                totalFlex += entry.tab == activeTab ? 235 : 100;
              }
              for (final entry in entries) {
                widths.add(innerWidth * (entry.tab == activeTab ? 235 : 100) / totalFlex);
              }
              final peek = _peekTab == null ? null : entries.where((e) => e.tab == _peekTab).firstOrNull;
              double? peekCenter;
              if (peek != null) {
                var x = horizontalPad;
                for (var i = 0; i < entries.length; i++) {
                  if (entries[i].tab == peek.tab) {
                    peekCenter = x + widths[i] / 2;
                    break;
                  }
                  x += widths[i];
                }
              }
              return SizedBox(
                height: 56,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                        child: Container(
                          height: 56,
                          padding: const EdgeInsets.all(horizontalPad),
                          decoration: BoxDecoration(
                            color: p.isDark ? const Color(0xDB121216) : p.surface.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: p.isDark ? const Color(0x24FFFFFF) : p.border, width: 1),
                            boxShadow: [
                              BoxShadow(
                                color: p.isDark ? const Color(0x80000000) : const Color(0x1F0F172A),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              for (var i = 0; i < entries.length; i++)
                                Padding(
                                  padding: EdgeInsets.only(left: i == 0 ? 0 : slotGap / 2, right: i == entries.length - 1 ? 0 : slotGap / 2),
                                  child: _slot(context, entries[i], widths[i] - (entries.length > 1 ? slotGap : 0), activeTab == entries[i].tab, reduce),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (peek != null && peekCenter != null)
                      Positioned(
                        top: -38,
                        left: (peekCenter - 60).clamp(0.0, constraints.maxWidth - 120),
                        width: 120,
                        child: IgnorePointer(
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: p.isDark ? p.surfaceAlt : p.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.borderStrong),
                                boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 16, offset: Offset(0, 6))],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(peek.icon, size: 13, color: p.accent),
                                  const SizedBox(width: 5),
                                  Text(peek.label, style: context.sans(size: 11, weight: FontWeight.w700, color: p.ink, height: 1.1)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _slot(BuildContext context, _NavEntry entry, double width, bool active, bool reduce) {
    final p = context.vp;
    final Color fg = active ? p.accent : p.muted;
    final Widget content;
    if (_pinned) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(active ? entry.activeIcon : entry.icon, size: 18, color: fg),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                entry.label,
                maxLines: 1,
                style: context.sans(size: active ? 9 : 8.5, weight: active ? FontWeight.w800 : FontWeight.w600, color: fg, height: 1.1, letterSpacing: 0.05),
              ),
            ),
          ),
        ],
      );
    } else if (active) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(entry.activeIcon, size: 20, color: p.accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              entry.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: context.sans(size: 11, weight: FontWeight.w800, color: p.accent, height: 1.1, letterSpacing: -0.1),
            ),
          ),
        ],
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(entry.icon, size: 20, color: fg),
          const SizedBox(height: 3),
          Container(width: 3, height: 3, decoration: BoxDecoration(color: p.faint.withValues(alpha: 0.8), shape: BoxShape.circle)),
        ],
      );
    }
    return Semantics(
      button: true,
      selected: active,
      label: entry.label,
      hint: active ? 'Active tab. Double-tap to ${_pinned ? 'unpin' : 'pin'} labels' : 'Hold to peek, tap to open',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _startHold(entry),
        onTapUp: (_) => _endHold(),
        onTapCancel: _endHold,
        onTap: () => _tap(entry),
        onDoubleTap: active ? () => _doubleTap(entry) : null,
        child: ExcludeSemantics(
          child: SizedBox(
            width: width,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 240),
                curve: _navCurve,
                width: _pinned ? width : (active ? width : 40),
                height: 44,
                padding: EdgeInsets.symmetric(horizontal: active || _pinned ? 6 : 0),
                decoration: BoxDecoration(
                  color: active ? p.accentSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: active ? p.accent.withValues(alpha: 0.22) : Colors.transparent),
                ),
                alignment: Alignment.center,
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
