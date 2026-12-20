// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../data/import_drop.dart';
import '../data/vault_controller.dart';
import '../theme/tokens.dart';
import '../widgets/ledger.dart';
import '../widgets/top_bar.dart';
import '../widgets/ui.dart';

/// Backup page: export the full vault ZIP, import a backup by tapping or (in
/// the browser preview) dropping a file on the box, and load sample data.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key, required this.controller});
  final VaultController controller;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  BackupDropHandle? _drop;
  bool _dragging = false;

  VaultController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _drop = attachBackupDrop(
      onHover: (hover) {
        if (mounted && hover != _dragging) setState(() => _dragging = hover);
      },
      onDrop: (filename, bytes) {
        if (mounted) setState(() => _dragging = false);
        controller.importVaultBytes(filename, bytes);
      },
    );
  }

  @override
  void dispose() {
    _drop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final isWeb = controller.mode == 'preview';
        final busy = controller.exporting || controller.importing || controller.pdfBusy;
        return Scaffold(
          backgroundColor: p.bg,
          body: Column(
            children: [
              SubPageBar(
                title: 'Backup',
                subtitle: '$kAppName · export & import',
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
                  children: [
                    Text(
                      'Keep a full copy of your vault, move it to another device, or fill the app with sample data to try every screen.',
                      style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.5),
                    ),
                    const SizedBox(height: 16),

                    // Export.
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
                      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.border)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12)),
                                alignment: Alignment.center,
                                child: Icon(Icons.archive_outlined, size: 20, color: p.accent),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Full vault backup', style: context.sans(size: 14.5, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.2)),
                                    const SizedBox(height: 3),
                                    Text('One ZIP with the journal, playbook, watchlist, settings and every attached screenshot.', style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.4)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _CountPill(label: '${controller.trades.length} trades'),
                              _CountPill(label: '${controller.strategies.length} strategies'),
                              _CountPill(label: '${controller.watchlist.length} watchlist'),
                            ],
                          ),
                          const SizedBox(height: 14),
                          VaultButton(
                            label: controller.exporting ? 'Preparing archive…' : 'Export full vault',
                            icon: Icons.file_download_outlined,
                            variant: VaultButtonVariant.primary,
                            expand: true,
                            busy: controller.exporting,
                            onTap: controller.exporting ? null : controller.exportVault,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Import: click or drop.
                    Text(isWeb ? 'Import a backup' : 'Restore a backup', style: context.sans(size: 13, weight: FontWeight.w700, letterSpacing: -0.1, height: 1.2)),
                    const SizedBox(height: 8),
                    DashedBox(
                      radius: 18,
                      color: _dragging ? p.accent : p.borderStrong,
                      strokeWidth: _dragging ? 1.8 : 1.3,
                      dash: 6,
                      gap: 4,
                      onTap: controller.importing ? null : controller.importVault,
                      semanticLabel: isWeb
                          ? 'Import backup. Drop a ZIP or JSON file here, or tap to choose a file.'
                          : 'Import backup. Tap to choose a ZIP or JSON file.',
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                        decoration: BoxDecoration(
                          color: _dragging ? p.accentSoft : p.surfaceAlt.withValues(alpha: p.isDark ? 0.4 : 0.55),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(color: _dragging ? p.accent : p.surface, shape: BoxShape.circle, border: Border.all(color: _dragging ? p.accent : p.border)),
                              alignment: Alignment.center,
                              child: controller.importing
                                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
                                  : Icon(_dragging ? Icons.file_download_rounded : Icons.upload_file_rounded, size: 22, color: _dragging ? p.onAccent : p.accent),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              controller.importing
                                  ? 'Importing backup…'
                                  : _dragging
                                      ? 'Release to import'
                                      : isWeb
                                          ? 'Drop your backup here'
                                          : 'Choose a backup file',
                              style: context.sans(size: 15, weight: FontWeight.w800, letterSpacing: -0.2, color: _dragging ? p.accent : p.ink, height: 1.2),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              isWeb ? 'or click this box to pick a .zip or .json file' : 'Tap this box to pick a .zip or .json file',
                              textAlign: TextAlign.center,
                              style: context.sans(size: 12, weight: FontWeight.w600, color: p.accent, height: 1.35),
                            ),
                            const SizedBox(height: 9),
                            Text(
                              'Adds missing trades, strategies, watchlist stocks and screenshots. Existing local entries are kept; nothing is deleted.',
                              textAlign: TextAlign.center,
                              style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted, height: 1.45),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (isWeb) ...[
                      const SizedBox(height: 7),
                      Text(
                        'Drag the ZIP anywhere on this page, or click the box above.',
                        textAlign: TextAlign.center,
                        style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.faint, height: 1.35),
                      ),
                    ],
                    const SizedBox(height: 18),

                    // Sample data.
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
                      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.border)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12)),
                                alignment: Alignment.center,
                                child: Icon(Icons.auto_awesome_outlined, size: 20, color: p.accent),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Try it with sample data', style: context.sans(size: 14.5, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.2)),
                                    const SizedBox(height: 3),
                                    Text('Fills Journal, Analysis, Consistency, Playbook and Watchlist so every chart and screen has something to show.', style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.4)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Demo trades are dated relative to today across the last five months, with 3 strategies and 6 watchlist stocks. Existing entries are kept and loading again skips duplicates.',
                            style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.45),
                          ),
                          const SizedBox(height: 13),
                          VaultButton(
                            label: controller.importing ? 'Please wait…' : 'Load sample vault',
                            icon: Icons.auto_awesome_outlined,
                            variant: VaultButtonVariant.secondary,
                            expand: true,
                            busy: busy && !controller.exporting && !controller.pdfBusy,
                            onTap: busy ? null : controller.loadDemoData,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Backups are plain ZIP files made from the same journal.json, strategies.json, watchlist.json and settings.json files the app saves on this device.',
                      style: context.sans(size: 11, weight: FontWeight.w500, color: p.faint, height: 1.45),
                    ),
                    const SizedBox(height: 18),
                    const AppSignature(padding: EdgeInsets.only(top: 12, bottom: 4)),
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

class _CountPill extends StatelessWidget {
  const _CountPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(99), border: Border.all(color: p.border)),
      child: Text(label, style: context.mono(size: 10.5, weight: FontWeight.w700, color: p.inkDim, height: 1.1)),
    );
  }
}
