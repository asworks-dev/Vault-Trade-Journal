// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../data/vault_controller.dart';
import '../theme/tokens.dart';
import '../widgets/ui.dart';

/// Launch screen shown while the vault is read from storage. If reading fails
/// it explains the problem and offers a retry instead of hiding the error.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, required this.controller, this.error});

  final VaultController controller;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 30),
          child: Column(
            children: [
              const Spacer(flex: 3),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 480),
                curve: Curves.easeOutCubic,
                builder: (context, t, child) => Opacity(
                  opacity: t,
                  child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
                ),
                child: Column(
                  children: [
                    const AppLogo(size: 72),
                    const SizedBox(height: 18),
                    Text('VAULT TRADE', style: context.sans(size: 24, weight: FontWeight.w800, letterSpacing: 2.8, height: 1)),
                    const SizedBox(height: 7),
                    Text('JOURNAL', style: context.eyebrow(size: 10, color: p.muted).copyWith(letterSpacing: 4)),
                    const SizedBox(height: 14),
                    Text(
                      'Local-first trading journal for mobile',
                      textAlign: TextAlign.center,
                      style: context.sans(size: 12.5, color: p.muted, weight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const Spacer(flex: 4),
              if (error == null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
                      const SizedBox(width: 10),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Opening your vault…', maxLines: 1, style: context.sans(size: 12.5, color: p.muted, weight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                )
              else
                VaultCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Icon(Icons.folder_off_outlined, size: 30, color: p.red),
                      const SizedBox(height: 10),
                      Text('Your vault could not be opened', style: context.sans(size: 15, weight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(
                        'Check that the app has storage access, then try again. Your files were not changed. ($error)',
                        textAlign: TextAlign.center,
                        style: context.sans(size: 12.5, color: p.muted, weight: FontWeight.w500, height: 1.45),
                      ),
                      const SizedBox(height: 14),
                      VaultButton(label: 'Try again', icon: Icons.refresh_rounded, variant: VaultButtonVariant.primary, expand: true, onTap: controller.retry),
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              Text('$kMakerMark · v$kAppVersion · GPL-3.0-only', style: context.sans(size: 11, color: p.faint, weight: FontWeight.w600)),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}
