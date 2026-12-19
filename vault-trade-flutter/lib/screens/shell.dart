// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../theme/tokens.dart';
import '../widgets/ui.dart';
import 'all_time_analysis_screen.dart';
import 'consistency_screen.dart';
import 'journal_screen.dart';
import 'playbook_screen.dart';
import 'settings_screen.dart';
import 'watchlist_screen.dart';

/// Top-level frame: a glass top bar with the VT logo, app name, current page
/// and a settings gear, the active page, and a floating glass island nav with
/// icon-only tabs that reveals the active tab name in the accent colour.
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
          body: Column(
            children: [
              _TopBar(controller: controller),
              Expanded(
                child: IndexedStack(
                  index: controller.tab,
                  children: [
                    JournalScreen(controller: controller),
                    PlaybookScreen(controller: controller),
                    AllTimeAnalysisScreen(controller: controller),
                    ConsistencyScreen(controller: controller),
                    if (showWatch) WatchlistScreen(controller: controller) else const SizedBox.shrink(),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: _BottomNav(controller: controller),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.controller});
  final VaultController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final topInset = MediaQuery.paddingOf(context).top;
    final title = controller.tab >= 0 && controller.tab < VaultController.tabTitles.length ? VaultController.tabTitles[controller.tab] : 'Journal';
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.only(top: topInset),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                p.surface.withValues(alpha: p.isDark ? 0.86 : 0.84),
                p.surface.withValues(alpha: p.isDark ? 0.72 : 0.68),
              ],
            ),
            border: Border(
              bottom: BorderSide(color: p.border.withValues(alpha: p.isDark ? 0.75 : 0.9), width: 0.8),
            ),
            boxShadow: [
              BoxShadow(
                color: p.isDark ? const Color(0x40000000) : const Color(0x0A0F172A),
                blurRadius: 14,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: SizedBox(
            height: 50,
            child: Padding(
              padding: const EdgeInsets.only(left: 14, right: 8),
              child: Row(
                children: [
                  const AppLogo(size: 23),
                  const SizedBox(width: 7),
                  Text(
                    'VAULT TRADE',
                    style: context.sans(size: 11.5, weight: FontWeight.w800, letterSpacing: 0.9, height: 1),
                  ),
                  const SizedBox(width: 7),
                  Icon(Icons.chevron_right_rounded, size: 15, color: p.faint),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.sans(size: 12.5, weight: FontWeight.w600, color: p.muted, height: 1),
                    ),
                  ),
                  IconBtn(
                    icon: Icons.settings_rounded,
                    semanticLabel: 'Settings',
                    size: 36,
                    iconSize: 19,
                    filled: false,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(controller: controller))),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.controller});
  final VaultController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final showWatch = controller.settings.watchlist;
    final items = <(IconData, String, int)>[
      (Icons.receipt_long_rounded, 'Journal', 0),
      (Icons.menu_book_rounded, 'Playbook', 1),
      (Icons.show_chart_rounded, 'Analysis', 2),
      (Icons.grid_on_rounded, 'Consistency', 3),
      if (showWatch) (Icons.star_outline_rounded, 'Watchlist', 4),
    ];
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(29),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  p.surface.withValues(alpha: p.isDark ? 0.74 : 0.82),
                  p.surface.withValues(alpha: p.isDark ? 0.9 : 0.92),
                ],
              ),
              borderRadius: BorderRadius.circular(29),
              border: Border.all(color: p.isDark ? p.borderStrong.withValues(alpha: 0.75) : p.border, width: 0.9),
              boxShadow: [
                BoxShadow(
                  color: p.isDark ? const Color(0x80000000) : const Color(0x1F0F172A),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final item in items)
                      Pressable(
                        onTap: () => controller.setTab(item.$3),
                        semanticLabel: item.$2,
                        selected: controller.tab == item.$3,
                        excludeSemantics: true,
                        pressedScale: 0.94,
                        haptic: true,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          height: 40,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: EdgeInsets.symmetric(horizontal: controller.tab == item.$3 ? 12 : 11),
                          decoration: BoxDecoration(
                            color: controller.tab == item.$3 ? p.accentSoft : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.$1,
                                size: controller.tab == item.$3 ? 21 : 23,
                                color: controller.tab == item.$3 ? p.accent : p.muted,
                              ),
                              if (controller.tab == item.$3) ...[
                                const SizedBox(width: 6),
                                Text(
                                  item.$2,
                                  maxLines: 1,
                                  style: context.sans(size: 12, weight: FontWeight.w800, color: p.accent, height: 1),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
