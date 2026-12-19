// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../data/vault_controller.dart';
import '../logic/currencies.dart';
import '../logic/format.dart';
import '../theme/tokens.dart';
import '../widgets/ui.dart';
import 'sync_screen.dart';

/// Settings: appearance, currency, watchlist toggle, sync, reminders, backup
/// and restore, PDF exports, local vault facts and licence information.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});
  final VaultController controller;

  Future<void> _pickCurrency(BuildContext context) async {
    final search = TextEditingController();
    await showVaultSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final results = searchCurrencies(search.text);
          return VaultSheet(
            title: 'Display currency',
            scrollable: false,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: search,
                    autofocus: false,
                    onChanged: (_) => setSheetState(() {}),
                    style: context.sans(size: 14.5, weight: FontWeight.w600),
                    decoration: InputDecoration(
                      hintText: 'Search code or name…',
                      prefixIcon: Icon(Icons.search_rounded, size: 19, color: context.vp.muted),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      filled: true,
                      fillColor: context.vp.isDark ? context.vp.surfaceAlt.withValues(alpha: 0.65) : context.vp.surface,
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: context.vp.border)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: context.vp.accent, width: 1.5)),
                    ),
                  ),
                ),
                Text('${results.length} of ${kCurrencies.length} currencies · labels only, no conversion', style: context.sans(size: 11, weight: FontWeight.w600, color: context.vp.muted)),
                const SizedBox(height: 8),
                Flexible(
                  child: results.isEmpty
                      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('No currency matches that search.', style: context.sans(size: 13, weight: FontWeight.w500, color: context.vp.muted))))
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
                              pressedScale: 0.99,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: selected ? context.vp.accentSoft : context.vp.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: selected ? context.vp.accent.withValues(alpha: 0.45) : context.vp.border),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(width: 42, child: Text(c.symbol.trim(), style: context.mono(size: 14, weight: FontWeight.w800, color: context.vp.accent))),
                                    SizedBox(width: 46, child: Text(c.code, style: context.mono(size: 13, weight: FontWeight.w800))),
                                    Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 13, weight: FontWeight.w600, color: context.vp.inkDim))),
                                    if (selected) Icon(Icons.check_circle_rounded, size: 19, color: context.vp.accent),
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

  void _openLicence(BuildContext context) {
    showVaultSheet<void>(
      context: context,
      builder: (ctx) => VaultSheet(
        title: 'Licence & notices',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VaultCard(
              padding: const EdgeInsets.all(16),
              shadow: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('VAULT TRADE JOURNAL', style: context.eyebrow(size: 9.5, color: context.vp.accent)),
                  const SizedBox(height: 6),
                  Text('GNU General Public License v3.0 only', style: context.sans(size: 14.5, weight: FontWeight.w800)),
                  const SizedBox(height: 7),
                  Text(
                    'Copyright (c) 2026 AS Works. Made by AS Works.\n\nThis app is free software: you can redistribute it and modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 only. It comes with no warranty, to the extent permitted by law.',
                    style: context.sans(size: 12.5, weight: FontWeight.w500, color: context.vp.inkDim, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            VaultCard(
              padding: const EdgeInsets.all(16),
              shadow: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('BUNDLED TYPEFACES', style: context.eyebrow(size: 9.5, color: context.vp.accent)),
                  const SizedBox(height: 6),
                  Text(
                    'Instrument Serif, Manrope and JetBrains Mono are bundled under the SIL Open Font License 1.1. Their licence files are included in the project under licenses/.',
                    style: context.sans(size: 12.5, weight: FontWeight.w500, color: context.vp.inkDim, height: 1.5),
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
            const SizedBox(height: 8),
            Center(child: Text('$kAppName · v${controller.appVersion} · $kMakerMark', style: context.sans(size: 11, weight: FontWeight.w600, color: context.vp.muted))),
          ],
        ),
      ),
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
        final syncActive = controller.syncReady && controller.syncEngine.state.isActive;
        return Scaffold(
          backgroundColor: p.bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Container(
                  height: 50,
                  padding: const EdgeInsets.fromLTRB(8, 0, 10, 0),
                  decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border.withValues(alpha: 0.8)))),
                  child: Row(
                    children: [
                      IconBtn(icon: Icons.arrow_back_rounded, semanticLabel: 'Back', size: 36, iconSize: 18, onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 4),
                      Expanded(child: Text('Settings', style: context.sans(size: 16, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1))),
                      const AppLogo(size: 20),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
                    children: [
                      const SectionHeader('Appearance', subtitle: 'Daylight or obsidian · the desktop palette on your phone'),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Expanded(child: _ThemeOption(label: 'Paper', sub: 'Daylight', dark: false, selected: !isDark, onTap: () => controller.setTheme('light'))),
                          const SizedBox(width: 8),
                          Expanded(child: _ThemeOption(label: 'Ink', sub: 'Obsidian', dark: true, selected: isDark, onTap: () => controller.setTheme('dark'))),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const SectionHeader('Currency & features'),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.payments_outlined,
                        title: 'Display currency',
                        subtitle: '${c.code} · ${c.name} · labels only, no conversion',
                        trailing: Text(c.symbol.trim().isEmpty ? c.code : '${c.symbol.trim()} ${c.code}', style: context.mono(size: 12.5, weight: FontWeight.w800, color: p.accent)),
                        onTap: () => _pickCurrency(context),
                      ),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.star_outline_rounded,
                        title: 'Watchlist',
                        subtitle: controller.settings.watchlist ? 'Fifth tab with stock reminders' : 'Hidden. Turn on to restore stocks and reminders.',
                        trailing: VaultSwitch(value: controller.settings.watchlist, label: 'Watchlist feature', onChanged: controller.setWatchlistEnabled),
                      ),
                      const SizedBox(height: 14),
                      const SectionHeader('Sync & reminders'),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.sync_rounded,
                        title: 'Sync with another device',
                        subtitle: 'LAN or QR pairing · end-to-end encrypted',
                        trailing: syncActive
                            ? Pill(label: 'Active', fg: p.accent, bg: p.accentSoft, fontSize: 10, height: 24, padding: 8)
                            : null,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SyncScreen(controller: controller))),
                      ),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.notifications_active_outlined,
                        title: 'Phone reminders',
                        subtitle: controller.mode == 'preview'
                            ? 'Preview shows in-app alerts only'
                            : 'Allow notifications and test the channel',
                        trailing: controller.mode == 'preview' ? null : Icon(Icons.chevron_right_rounded, color: p.muted, size: 20),
                        onTap: controller.testReminder,
                      ),
                      const SizedBox(height: 14),
                      const SectionHeader('Backup & PDF reports', subtitle: 'Backups hold the whole vault, not only the journal'),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.archive_outlined,
                        title: controller.exporting ? 'Exporting vault…' : 'Export full vault',
                        subtitle: 'ZIP · manifest, 4 files and all screenshots',
                        trailing: controller.exporting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                        onTap: controller.exporting ? null : controller.exportVault,
                      ),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.unarchive_outlined,
                        title: controller.importing ? 'Importing backup…' : 'Import & merge backup',
                        subtitle: 'Restores missing data. Rows already here win.',
                        trailing: controller.importing ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                        onTap: controller.importing ? null : controller.importVault,
                      ),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.picture_as_pdf_outlined,
                        title: 'Share watchlist as PDF',
                        subtitle: 'The full radar in a printable sheet',
                        onTap: controller.pdfBusy ? null : () => controller.shareWatchlistPdf(),
                      ),
                      const SizedBox(height: 14),
                      const SectionHeader('Your vault'),
                      const SizedBox(height: 7),
                      VaultCard(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: MiniStat(label: 'Trades', value: '${controller.trades.length}')),
                                Expanded(child: MiniStat(label: 'Strategies', value: '${controller.strategies.length}')),
                                Expanded(child: MiniStat(label: 'Stocks', value: '${controller.watchlist.length}')),
                                Expanded(child: MiniStat(label: 'Currency', value: controller.currency, alignEnd: true)),
                              ],
                            ),
                            const SizedBox(height: 12),
                            VaultDivider(opacity: 0.65),
                            const SizedBox(height: 10),
                            _FactRow(label: 'Storage', value: controller.mode == 'preview' ? 'Browser preview storage' : 'On-device vault'),
                            _FactRow(label: 'Device', value: '${controller.device.name} · ${controller.device.platform}'),
                            _FactRow(label: 'Folder', value: controller.dataDir.isEmpty ? '—' : controller.dataDir),
                            _FactRow(label: 'Files', value: 'journal.json · strategies.json · watchlist.json · settings.json · screenshots/'),
                            _FactRow(label: 'Last journal write', value: relativeTime(controller.updatedAt)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const SectionHeader('About'),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.workspace_premium_outlined,
                        title: 'Licence & notices',
                        subtitle: 'GPL-3.0-only · AS Works · bundled font licences',
                        onTap: () => _openLicence(context),
                      ),
                      const SizedBox(height: 7),
                      VaultListTile(
                        icon: Icons.info_outline_rounded,
                        title: 'App version',
                        subtitle: 'Vault Trade Journal for mobile',
                        trailing: Text('v${controller.appVersion}', style: context.mono(size: 12, weight: FontWeight.w700, color: p.muted)),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Column(
                          children: [
                            const AppLogo(size: 26, showWordmark: true),
                            const SizedBox(height: 8),
                            Text('$kMakerMark · GPL-3.0-only', style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted)),
                            const SizedBox(height: 2),
                            Text('Local-first. No account. No cloud.', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.faint)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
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
    final preview = VaultPalette.of(dark);
    return Pressable(
      onTap: onTap,
      semanticLabel: '$label theme, $sub${selected ? ', selected' : ''}',
      selected: selected,
      excludeSemantics: true,
      pressedScale: 0.98,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? p.accent : p.border, width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: preview.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: preview.border)),
              padding: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: preview.accent, borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 3),
                      Expanded(child: Container(height: 3, decoration: BoxDecoration(color: preview.muted.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(99)))),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(width: 8, height: 12, decoration: BoxDecoration(color: preview.green, borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 3),
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: preview.red, borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 3),
                      Expanded(child: Container(height: 3, decoration: BoxDecoration(color: preview.muted.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(99)))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.sans(size: 12.5, weight: FontWeight.w800, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 9.8, weight: FontWeight.w600, color: p.muted)),
                ],
              ),
            ),
            if (selected) Icon(Icons.check_circle_rounded, size: 17, color: p.accent),
          ],
        ),
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(value, style: context.sans(size: 11.8, weight: FontWeight.w700, color: p.ink, height: 1.35))),
          const SizedBox(width: 10),
          SizedBox(width: 96, child: Text(label, textAlign: TextAlign.right, style: context.sans(size: 11.3, weight: FontWeight.w600, color: p.muted, height: 1.35))),
        ],
      ),
    );
  }
}
