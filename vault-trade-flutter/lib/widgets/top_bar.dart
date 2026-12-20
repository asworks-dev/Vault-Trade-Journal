// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../screens/settings_screen.dart';
import '../screens/sync_screen.dart';
import '../theme/tokens.dart';
import 'ui.dart';

void openSyncPage(BuildContext context, VaultController controller) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SyncScreen(controller: controller)));
}

void openSettingsPage(BuildContext context, VaultController controller) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(controller: controller)));
}

/// 48px glass top bar from the page 1–5 designs: monogram and page title on the
/// left; page actions, the Sync icon and the Settings gear on the right.
class PageTopBar extends StatelessWidget {
  const PageTopBar({super.key, required this.controller, required this.title, this.actions = const [], this.eyebrow});

  final VaultController controller;
  final String title;
  final List<Widget> actions;

  /// Optional tiny line above the title, used once on Journal for the app name.
  final String? eyebrow;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final topInset = MediaQuery.paddingOf(context).top;
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: EdgeInsets.only(top: topInset),
          decoration: BoxDecoration(
            color: (p.isDark ? p.bg : p.bg).withValues(alpha: p.isDark ? 0.88 : 0.9),
            border: Border(bottom: BorderSide(color: p.border, width: 1)),
          ),
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.only(left: 20, right: 6),
              child: Row(
                children: [
                  const AppLogo(size: 23),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (eyebrow != null)
                          Text(
                            eyebrow!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.sans(size: 8.6, weight: FontWeight.w700, color: p.muted, letterSpacing: 0.5, height: 1.15),
                          ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title,
                            maxLines: 1,
                            style: context.sans(size: 17, weight: FontWeight.w700, letterSpacing: -0.3, height: 1.1),
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final action in actions) Padding(padding: const EdgeInsets.only(left: 2), child: action),
                  IconBtn(
                    icon: Icons.sync_rounded,
                    semanticLabel: 'Sync',
                    size: 40,
                    iconSize: 20,
                    onTap: () => openSyncPage(context, controller),
                  ),
                  IconBtn(
                    icon: Icons.settings_rounded,
                    semanticLabel: 'Settings',
                    size: 40,
                    iconSize: 20,
                    onTap: () => openSettingsPage(context, controller),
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

/// Top bar for pushed pages: circular back button, title and mono logo on the
/// right, with optional trailing actions.
class SubPageBar extends StatelessWidget {
  const SubPageBar({
    super.key,
    required this.title,
    this.onBack,
    this.actions = const [],
    this.showLogo = true,
    this.subtitle,
    this.leadingLabel,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final bool showLogo;
  final String? leadingLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.only(top: topInset),
      decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border, width: 1))),
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: const EdgeInsets.only(left: 6, right: 8),
          child: Row(
            children: [
              IconBtn(
                icon: Icons.arrow_back_ios_new_rounded,
                semanticLabel: 'Back',
                size: 38,
                iconSize: 16,
                onTap: onBack ?? () => Navigator.of(context).maybePop(),
              ),
              if (leadingLabel != null) ...[
                const SizedBox(width: 2),
                Text(leadingLabel!, style: context.sans(size: 13.5, weight: FontWeight.w700, color: p.inkDim)),
              ],
              SizedBox(width: leadingLabel == null ? 8 : 6),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(title, maxLines: 1, style: context.sans(size: 17, weight: FontWeight.w700, letterSpacing: -0.3, height: 1.15)),
                    ),
                    if (subtitle != null)
                      Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted, height: 1.2)),
                  ],
                ),
              ),
              for (final action in actions) Padding(padding: const EdgeInsets.only(left: 2), child: action),
              if (showLogo) ...[const SizedBox(width: 8), const AppLogo(size: 22), const SizedBox(width: 8)],
            ],
          ),
        ),
      ),
    );
  }
}
