// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../models/models.dart';
import '../services/system_insets.dart';
import '../theme/tokens.dart';
import 'ui.dart';

/// One toast layer for the whole app. It lives above the navigator so messages
/// keep showing on full-screen routes too, and clears the bottom bars.
class VaultToastHost extends StatelessWidget {
  const VaultToastHost({super.key, required this.controller, required this.routeDepth});

  final VaultController controller;
  final ValueNotifier<int> routeDepth;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, routeDepth]),
      builder: (context, _) {
        final toast = controller.toast;
        final depth = routeDepth.value;
        final mq = MediaQuery.of(context);
        final keyboard = mq.viewInsets.bottom;
        // Keep toasts above the system navigation bar even when Flutter's
        // reported padding is smaller than the Android window insets.
        final safeBottom = keyboard > 0
            ? mq.padding.bottom
            : [mq.padding.bottom, SystemInsets.instance.bottom].reduce(math.max);
        final bottom = keyboard + safeBottom + 16 + (depth <= 1 ? 86 : 18);
        return Positioned(
          left: 14,
          right: 14,
          bottom: bottom,
          child: IgnorePointer(
            ignoring: toast == null,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(begin: const Offset(0, 0.22), end: Offset.zero).animate(animation),
                      child: child,
                    ),
                  ),
                  child: toast == null
                      ? const SizedBox.shrink(key: ValueKey('no-toast'))
                      : _ToastCard(key: ValueKey('toast-${toast.id}'), toast: toast, onTap: controller.dismissToast),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({super.key, required this.toast, required this.onTap});

  final ToastState toast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final bg = p.isDark ? p.surfaceAlt : const Color(0xFF0F172A);
    const fg = Color(0xFFFFFFFF);
    final icon = switch (toast.tone) {
      'error' => Icons.error_outline_rounded,
      'info' => Icons.info_outline_rounded,
      _ => Icons.check_circle_outline_rounded,
    };
    final iconColor = switch (toast.tone) {
      'error' => const Color(0xFFF05252),
      'info' => const Color(0xFF66F4FF),
      _ => const Color(0xFF10B981),
    };
    return Semantics(
      liveRegion: true,
      label: toast.message,
      button: true,
      hint: 'Dismiss message',
      child: ExcludeSemantics(
        child: Pressable(
          onTap: onTap,
          button: false,
          pressedScale: 0.99,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 10))],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 18, color: iconColor)),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    toast.message,
                    style: context.sans(size: 13, weight: FontWeight.w600, color: fg, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
