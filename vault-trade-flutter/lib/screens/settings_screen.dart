// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../data/vault_controller.dart';
import '../logic/all_time_analysis.dart';
import '../logic/currencies.dart';
import '../logic/format.dart';
import '../theme/tokens.dart';
import '../widgets/ui.dart';
import 'backup_screen.dart';

/// Settings (page 6): appearance, preferences, backup & reports, unboxed vault
/// summary with a quiet fact ledger, about, and the licence sheet. Sync lives
/// in the page top bars beside the Settings gear, not here.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});
  final VaultController controller;

  Future<void> _pickCurrency(BuildContext context) async {
    final search = TextEditingController();
    await showVaultSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final p = ctx.vp;
          final results = searchCurrencies(search.text);
          return VaultSheet(
            title: 'Display currency',
            scrollable: false,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10, top: 2),
                  child: Text('${results.length} of ${kCurrencies.length} · labels only, no FX math', style: ctx.sans(size: 11.5, weight: FontWeight.w500, color: p.muted)),
                ),
                Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: p.isDark ? p.surfaceAlt : p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borderStrong)),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 16, color: p.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: search,
                          onChanged: (_) => setSheetState(() {}),
                          style: ctx.sans(size: 13.5, weight: FontWeight.w600),
                          decoration: InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding: EdgeInsets.zero,
                            hintText: 'Search USD, Euro, Yen…',
                            hintStyle: ctx.sans(size: 13.5, weight: FontWeight.w500, color: p.faint),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: results.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text('No matching currencies.', style: ctx.sans(size: 13, weight: FontWeight.w500, color: p.muted)),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: results.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 5),
                          itemBuilder: (context, i) {
                            final c = results[i];
                            final selected = c.code == controller.currency;
                            return Pressable(
                              onTap: () {
                                controller.setCurrency(c.code);
                                Navigator.of(ctx).pop();
                              },
                              semanticLabel: '${c.code}, ${c.name}',
                              selected: selected,
                              excludeSemantics: true,
                              pressedScale: 0.98,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: selected ? p.accentSoft : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: selected ? p.accent.withValues(alpha: 0.5) : p.border),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(width: 40, child: Text(c.symbol.trim().isEmpty ? c.code : c.symbol.trim(), style: ctx.mono(size: 13, weight: FontWeight.w700, color: p.accent))),
                                    SizedBox(width: 44, child: Text(c.code, style: ctx.mono(size: 13, weight: FontWeight.w800))),
                                    Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ctx.sans(size: 13, weight: FontWeight.w600, color: p.inkDim))),
                                    if (selected) Icon(Icons.check_rounded, size: 16, color: p.accent),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    search.dispose();
  }

  void _openBackup(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BackupScreen(controller: controller)));
  }

  String _rangeHint(AnalysisRange range) => switch (range) {
        AnalysisRange.all => 'Every trade in the journal',
        AnalysisRange.m12 => 'Rolling 12 months',
        AnalysisRange.d90 => 'Rolling 90 days',
        AnalysisRange.d30 => 'Rolling 30 days',
      };

  Future<void> _pickAnalysisRange(BuildContext context) async {
    await showVaultSheet<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.vp;
        return VaultSheet(
          title: 'Share analysis as PDF',
          scrollable: false,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10, top: 2),
                child: Text('Pick the lookback window for the analysis report.', style: ctx.sans(size: 11.5, weight: FontWeight.w500, color: p.muted)),
              ),
              for (final range in AnalysisRange.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Pressable(
                    onTap: () {
                      Navigator.of(ctx).pop();
                      controller.shareAnalysisPdf(range);
                    },
                    semanticLabel: 'Share ${range.label} analysis as PDF',
                    excludeSemantics: true,
                    pressedScale: 0.98,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
                      child: Row(
                        children: [
                          Icon(Icons.file_download_outlined, size: 18, color: p.accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(range.label, style: ctx.sans(size: 13.5, weight: FontWeight.w700, color: p.ink, height: 1.2)),
                                const SizedBox(height: 2),
                                Text(_rangeHint(range), style: ctx.sans(size: 11, weight: FontWeight.w500, color: p.muted, height: 1.3)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, size: 16, color: p.faint),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context) async {
    if (controller.deletingAll) return;
    final trades = controller.trades.length;
    final strategies = controller.strategies.length;
    final watchlist = controller.watchlist.length;
    final ok = await showConfirmDialog(
      context: context,
      title: 'Delete all data?',
      message: 'This permanently removes $trades trade${trades == 1 ? '' : 's'}, '
          '$strategies strateg${strategies == 1 ? 'y' : 'ies'}, '
          '$watchlist watchlist stock${watchlist == 1 ? '' : 's'}, every screenshot, all reminders and '
          'your settings from this phone.\n\nThis cannot be undone.',
      confirmLabel: 'Delete everything',
      cancelLabel: 'Cancel',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await controller.deleteAllData();
  }

  Future<void> _pickStrategyPdf(BuildContext context) async {
    await showVaultSheet<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.vp;
        final strategies = controller.strategies;
        return VaultSheet(
          title: 'Share a strategy as PDF',
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10, top: 2),
                child: Text('Pick a strategy from the playbook to export as a PDF.', style: ctx.sans(size: 11.5, weight: FontWeight.w500, color: p.muted)),
              ),
              if (strategies.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text('No strategies in the playbook yet. Add one in Playbook, then share it here.', textAlign: TextAlign.center, style: ctx.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.45)),
                )
              else
                for (final strategy in strategies)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Pressable(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        controller.sharePlaybookPdf(strategy);
                      },
                      semanticLabel: 'Share ${strategy.displayName} as PDF',
                      excludeSemantics: true,
                      pressedScale: 0.98,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
                        child: Row(
                          children: [
                            Icon(Icons.file_download_outlined, size: 18, color: p.accent),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(strategy.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: ctx.sans(size: 13.5, weight: FontWeight.w700, color: p.ink, height: 1.2)),
                                  const SizedBox(height: 2),
                                  Text(
                                    strategy.thesis.trim().isEmpty ? 'No thesis yet' : strategy.thesis.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ctx.sans(size: 11, weight: FontWeight.w500, color: p.muted, height: 1.3),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, size: 16, color: p.faint),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  void _openLicence(BuildContext context) {
    showVaultSheet<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.vp;
        return VaultSheet(
          title: 'Licence & notices',
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Vault Trade Journal v${controller.appVersion} · AS Works', style: ctx.sans(size: 11.5, weight: FontWeight.w500, color: p.muted)),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.55 : 0.6), borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SOFTWARE LICENCE', style: ctx.eyebrow(size: 9, color: p.muted)),
                    const SizedBox(height: 5),
                    Text('GNU General Public License v3.0 only', style: ctx.sans(size: 14, weight: FontWeight.w800, height: 1.25)),
                    const SizedBox(height: 6),
                    Text(
                      'Copyright (c) 2026 AS Works. Made by AS Works.\n\nThis app is free software: you can redistribute it and modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 only. It comes with no warranty, to the extent permitted by law.',
                      style: ctx.sans(size: 12, weight: FontWeight.w500, color: p.inkDim, height: 1.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: p.surfaceAlt.withValues(alpha: p.isDark ? 0.55 : 0.6), borderRadius: BorderRadius.circular(14), border: Border.all(color: p.border)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TYPOGRAPHY', style: ctx.eyebrow(size: 9, color: p.muted)),
                    const SizedBox(height: 5),
                    Text('Instrument Serif, Manrope & JetBrains Mono', style: ctx.sans(size: 14, weight: FontWeight.w800, height: 1.25)),
                    const SizedBox(height: 6),
                    Text(
                      'Bundled locally under the SIL Open Font License 1.1. Their licence files are included in the project under licenses/.',
                      style: ctx.sans(size: 12, weight: FontWeight.w500, color: p.inkDim, height: 1.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              VaultButton(
                label: 'Open-source package licences',
                icon: Icons.description_outlined,
                variant: VaultButtonVariant.secondary,
                expand: true,
                onTap: () => showLicensePage(
                  context: ctx,
                  applicationName: kAppName,
                  applicationVersion: 'v${controller.appVersion}',
                  applicationLegalese: 'Copyright (c) 2026 AS Works · GPL-3.0-only',
                ),
              ),
              const SizedBox(height: 10),
              Center(child: Text('$kAppName · v${controller.appVersion} · $kMakerMark', style: ctx.sans(size: 11, weight: FontWeight.w600, color: p.muted))),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.vp;
        final c = currencyFor(controller.currency);
        final isDark = controller.settings.isDark;
        final ccyLabel = c.symbol.trim().isEmpty ? c.code : '${c.symbol.trim()} ${c.code}';
        final topInset = MediaQuery.paddingOf(context).top;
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
                    padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
                    child: Row(
                      children: [
                        IconBtn(icon: Icons.arrow_back_ios_new_rounded, semanticLabel: 'Back', size: 38, iconSize: 16, onTap: () => Navigator.of(context).maybePop()),
                        const SizedBox(width: 4),
                        Expanded(child: Text('Settings', style: context.sans(size: 16, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1))),
                        const AppLogo(size: 22),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 20, bottom: 36),
                  children: [
                    // 1. Appearance.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _SecHead('Appearance', sub: 'Desktop palette tuned for mobile legibility'),
                          Row(
                            children: [
                              Expanded(child: _ThemeOption(label: 'Daylight', sub: 'Clean slate', dark: false, selected: !isDark, onTap: () => controller.setTheme('light'))),
                              const SizedBox(width: 10),
                              Expanded(child: _ThemeOption(label: 'Obsidian', sub: 'Deep OLED ink', dark: true, selected: isDark, onTap: () => controller.setTheme('dark'))),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // 2. Preferences.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 20),
                          const _SecHead('Preferences'),
                          _Ledger(children: [
                            _SetRow(
                              icon: Icons.payments_outlined,
                              title: 'Display currency',
                              subtitle: '${c.name} · label only, no FX math',
                              trailing: Text(ccyLabel, style: context.mono(size: 12, weight: FontWeight.w700, color: p.accent)),
                              onTap: () => _pickCurrency(context),
                            ),
                            _SetRow(
                              icon: Icons.star_outline_rounded,
                              title: 'Watchlist tab',
                              subtitle: controller.settings.watchlist ? 'Visible in bottom navigation bar' : 'Hidden · toggle on anytime',
                              trailing: VaultSwitch(value: controller.settings.watchlist, label: 'Watchlist tab', onChanged: controller.setWatchlistEnabled),
                            ),
                            _SetRow(
                              icon: Icons.notifications_active_outlined,
                              title: 'Phone reminders',
                              subtitle: controller.mode == 'preview' ? 'Preview shows in-app alerts only' : 'Send a test notification, or fix permissions',
                              trailing: controller.mode == 'preview' ? null : Icon(Icons.chevron_right_rounded, color: p.faint, size: 16),
                              onTap: controller.mode == 'preview' ? null : controller.testReminder,
                            ),
                          ]),
                        ],
                      ),
                    ),

                    // 3. Backup & Reports.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 20),
                          const _SecHead('Backup & Reports', sub: 'One vault backup, plus PDF reports for analysis, strategies & watchlist'),
                          _Ledger(children: [
                            _SetRow(
                              icon: Icons.backup_outlined,
                              title: 'Backup',
                              subtitle: '${controller.trades.length} trades · ${controller.strategies.length} strategies · ${controller.watchlist.length} stocks · export, import & sample data',
                              trailing: controller.exporting || controller.importing
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                  : Icon(Icons.chevron_right_rounded, color: p.faint, size: 16),
                              onTap: controller.exporting || controller.importing ? null : () => _openBackup(context),
                            ),
                            _SetRow(
                              icon: Icons.file_download_outlined,
                              title: 'Share all-time analysis as PDF',
                              subtitle: 'Full-history analysis report',
                              trailing: controller.pdfBusy
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                  : Icon(Icons.chevron_right_rounded, color: p.faint, size: 16),
                              onTap: controller.pdfBusy ? null : () => controller.shareAnalysisPdf(AnalysisRange.all),
                            ),
                            _SetRow(
                              icon: Icons.file_download_outlined,
                              title: 'Share analysis by range',
                              subtitle: 'Choose all time, 12 months, 90 days or 30 days',
                              trailing: Icon(Icons.chevron_right_rounded, color: p.faint, size: 16),
                              onTap: controller.pdfBusy ? null : () => _pickAnalysisRange(context),
                            ),
                            _SetRow(
                              icon: Icons.file_download_outlined,
                              title: 'Share a strategy as PDF',
                              subtitle: controller.strategies.isEmpty ? 'No strategies in the playbook yet' : 'Pick one of ${controller.strategies.length} strateg${controller.strategies.length == 1 ? 'y' : 'ies'} to export',
                              trailing: Icon(Icons.chevron_right_rounded, color: p.faint, size: 16),
                              onTap: controller.pdfBusy || controller.strategies.isEmpty ? null : () => _pickStrategyPdf(context),
                            ),
                            _SetRow(
                              icon: Icons.file_download_outlined,
                              title: 'Share watchlist as PDF',
                              subtitle: 'Printable prep list without live price tracking',
                              trailing: Icon(Icons.chevron_right_rounded, color: p.faint, size: 16),
                              onTap: controller.pdfBusy ? null : () => controller.shareWatchlistPdf(),
                            ),
                          ]),
                        ],
                      ),
                    ),

                    // 4. Your Vault (unboxed strip + quiet fact ledger).
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 20),
                          const _SecHead('Your Vault'),
                          Container(
                            decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.border))),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                _VaultCell(value: '${controller.trades.length}', label: 'Trades'),
                                _VaultCell(value: '${controller.strategies.length}', label: 'Strategies'),
                                _VaultCell(value: '${controller.watchlist.length}', label: 'Watchlist'),
                                _VaultCell(value: controller.currency, label: 'Currency', last: true),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 12, 0, 2),
                            child: Column(
                              children: [
                                _Fact(label: 'Storage', value: controller.mode == 'preview' ? 'Browser preview storage' : 'On-device local vault'),
                                _Fact(label: 'Files', value: 'journal · strategies · watchlist · settings', mono: true),
                                _Fact(label: 'Last saved', value: relativeTime(controller.updatedAt)),
                                _Fact(label: 'Device', value: '${controller.device.name} · ${controller.device.platform}'),
                                if (controller.dataDir.isNotEmpty) _Fact(label: 'Folder', value: controller.dataDir, mono: true),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 5. Start fresh.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 20),
                          const _SecHead('Start fresh', sub: 'Erase everything on this phone'),
                          _Ledger(children: [
                            _SetRow(
                              icon: Icons.delete_forever_outlined,
                              title: 'Delete all data',
                              subtitle: controller.deletingAll
                                  ? 'Deleting…'
                                  : 'Remove all trades, strategies, watchlist stocks, screenshots and settings',
                              danger: true,
                              trailing: controller.deletingAll
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                  : Icon(Icons.chevron_right_rounded, color: p.red, size: 16),
                              onTap: controller.deletingAll || controller.importing || controller.exporting
                                  ? null
                                  : () => _confirmDeleteAll(context),
                            ),
                          ]),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
                            child: Text(
                              'The journal opens again empty with the default settings. This cannot be undone; export a backup first if you may want your history.',
                              style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted, height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 6. About.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 20),
                          const _SecHead('About'),
                          _Ledger(children: [
                            _SetRow(
                              icon: Icons.balance_rounded,
                              title: 'Licence & notices',
                              subtitle: 'GPL-3.0-only · AS Works · Open-source font notices',
                              trailing: Icon(Icons.chevron_right_rounded, color: p.faint, size: 16),
                              onTap: () => _openLicence(context),
                            ),
                            _SetRow(
                              icon: Icons.info_outline_rounded,
                              title: 'App version',
                              subtitle: 'Vault Trade Journal · Mobile',
                              trailing: Text('v${controller.appVersion}', style: context.mono(size: 12, weight: FontWeight.w700, color: p.accent)),
                            ),
                          ]),
                        ],
                      ),
                    ),

                    // Colophon.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
                      child: Column(
                        children: [
                          const AppLogo(size: 22),
                          const SizedBox(height: 6),
                          Text('Vault Trade Journal', style: context.sans(size: 12, weight: FontWeight.w700, color: p.inkDim)),
                          const SizedBox(height: 3),
                          Text('Local-first · No account · No cloud', style: context.sans(size: 11, weight: FontWeight.w500, color: p.faint)),
                        ],
                      ),
                    ),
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

class _SecHead extends StatelessWidget {
  const _SecHead(this.title, {this.sub});
  final String title;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.sans(size: 13, weight: FontWeight.w700, letterSpacing: -0.1, color: p.ink, height: 1.2)),
          if (sub != null) ...[
            const SizedBox(height: 3),
            Text(sub!, style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.4)),
          ],
        ],
      ),
    );
  }
}

/// Calm hairline ledger with top and bottom rules; rows draw their own bottom hairline.
class _Ledger extends StatelessWidget {
  const _Ledger({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border), bottom: BorderSide(color: p.border))),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++)
            Container(
              decoration: BoxDecoration(border: i == children.length - 1 ? null : Border(bottom: BorderSide(color: p.border))),
              child: children[i],
            ),
        ],
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({required this.icon, required this.title, required this.subtitle, this.trailing, this.onTap, this.danger = false});
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 34),
        child: Row(
          children: [
            Icon(icon, size: 18, color: danger ? p.red : p.muted),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: context.sans(size: 13.5, weight: FontWeight.w600, color: danger ? p.red : p.ink, height: 1.3)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.35)),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              trailing!,
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return content;
    return Pressable(onTap: onTap, semanticLabel: '$title. $subtitle', excludeSemantics: true, pressedScale: 0.99, child: content);
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({required this.label, required this.sub, required this.dark, required this.selected, required this.onTap});
  final String label, sub;
  final bool dark, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Pressable(
      onTap: onTap,
      semanticLabel: '$label theme, $sub${selected ? ', selected' : ''}',
      selected: selected,
      excludeSemantics: true,
      pressedScale: 0.97,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? p.accent : p.border),
        ),
        child: Row(
          children: [
            // Miniature theme preview: bar on top, green/red bars bottom.
            Container(
              width: 36,
              height: 36,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF09090B) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: dark ? const Color(0x24FFFFFF) : const Color(0x1F0F172A)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 18, height: 4, decoration: BoxDecoration(color: dark ? const Color(0xFF00F0FF) : const Color(0xFF1D4ED8), borderRadius: BorderRadius.circular(99))),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(width: 7, height: 11, decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 3),
                      Container(width: 7, height: 7, decoration: BoxDecoration(color: const Color(0xFFF05252), borderRadius: BorderRadius.circular(2))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 13, weight: FontWeight.w700, color: p.ink, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted, height: 1.2)),
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 4),
              Icon(Icons.check_rounded, size: 15, color: p.accent),
            ],
          ],
        ),
      ),
    );
  }
}

class _VaultCell extends StatelessWidget {
  const _VaultCell({required this.value, required this.label, this.last = false});
  final String value, label;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Expanded(
      child: Container(
        decoration: BoxDecoration(border: last ? null : Border(right: BorderSide(color: p.border))),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: context.mono(size: 16, weight: FontWeight.w700, color: p.ink, height: 1.1)),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted, height: 1.2)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.mono = false});
  final String label, value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(label, style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: mono
                  ? context.mono(size: 10.5, weight: FontWeight.w600, color: p.inkDim, height: 1.4)
                  : context.sans(size: 11.5, weight: FontWeight.w600, color: p.inkDim, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
