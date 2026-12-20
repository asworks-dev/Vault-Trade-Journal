// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/ledger.dart';
import '../widgets/shot_image.dart';
import '../widgets/top_bar.dart';
import '../widgets/ui.dart';

/// The seven rulebook groups with their design labels and short hints.
const List<({String key, String label, String hint})> _ruleSections = [
  (key: 'entry', label: 'Entry rules', hint: 'What confirms the setup'),
  (key: 'exit', label: 'Exit rules', hint: 'Profit targets & stops'),
  (key: 'risk', label: 'Risk rules', hint: 'Sizing & daily limits'),
  (key: 'manage', label: 'Trade management', hint: 'After you are filled'),
  (key: 'nogo', label: 'No-go rules', hint: 'When to skip the trade'),
  (key: 'mind', label: 'Mindset rules', hint: 'Stay steady in the trade'),
  (key: 'review', label: 'Review after every trade', hint: 'Post-trade questions'),
];

int _ruleCount(Strategy s) => kStrategyRuleKeys.fold<int>(0, (sum, key) => sum + s.ruleList(key).where((r) => r.trim().isNotEmpty).length);
int _checkCount(Strategy s) => s.checklist.where((c) => c.trim().isNotEmpty).length;
int _chartCount(Strategy s) => s.screenshots.where((s) => s.url.isNotEmpty).length;

/// Playbook (page 4): the strategy sheet with thesis, readiness, profile,
/// interactive checklist, color-coded rulebook and reference charts; a numbered
/// strategy ledger; and the full-screen editor.
class PlaybookScreen extends StatefulWidget {
  const PlaybookScreen({super.key, required this.controller});
  final VaultController controller;

  @override
  State<PlaybookScreen> createState() => _PlaybookScreenState();
}

class _PlaybookScreenState extends State<PlaybookScreen> {
  String _view = 'sheet';
  int _index = 0;
  final Set<String> _openRules = {'entry', 'exit'};
  final Map<String, Set<int>> _ticks = {};

  VaultController get controller => widget.controller;

  Set<int> _ticksFor(String id) => _ticks.putIfAbsent(id, () => <int>{});

  void _toggleTick(String id, int index) {
    setState(() {
      final set = _ticksFor(id);
      if (!set.add(index)) set.remove(index);
    });
  }

  void _resetTicks(String id) => setState(() => _ticksFor(id).clear());

  void _openEditor(Strategy strategy, {bool isNew = false}) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StrategyEditorScreen(controller: controller, strategy: strategy, isNew: isNew)));
  }

  void _create() {
    final strategy = blankStrategy('Untitled strategy');
    _openEditor(strategy, isNew: true);
  }

  Future<void> _addChart(Strategy strategy) async {
    if (_chartCount(strategy) >= kStrategyShotLimit) {
      controller.showToast('Up to $kStrategyShotLimit reference screenshots.', tone: 'info');
      return;
    }
    final picked = await controller.pickScreenshots(limit: 1);
    if (picked == null || picked.isEmpty || !mounted) return;
    final next = [...strategy.screenshots];
    final emptyIdx = next.indexWhere((s) => s.url.isEmpty);
    if (emptyIdx >= 0) {
      final caption = next[emptyIdx].caption.trim().isEmpty ? 'Chart ${_chartCount(strategy) + 1}' : next[emptyIdx].caption;
      next[emptyIdx] = StrategyScreenshot(url: picked.first, caption: caption);
    } else {
      next.add(StrategyScreenshot(url: picked.first, caption: 'Chart ${_chartCount(strategy) + 1}'));
    }
    await controller.saveStrategy(strategy.copyWith(screenshots: next), announce: false);
  }

  Future<void> _openPicker(List<Strategy> list, int currentIndex) {
    return showVaultSheet<void>(
      context: context,
      builder: (sheetCtx) => VaultSheet(
        title: 'Strategies',
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${list.length} saved · pick the strategy to show on the sheet', style: contextWidgetSans(sheetCtx, 11.5)),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: sheetCtx.vp.border))),
              child: Column(
                children: [
                  for (var i = 0; i < list.length; i++)
                    Pressable(
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        setState(() {
                          _index = i;
                          _view = 'sheet';
                        });
                      },
                      semanticLabel: '${list[i].displayName}${i == currentIndex ? ', selected' : ''}',
                      excludeSemantics: true,
                      button: false,
                      pressedScale: 0.99,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: sheetCtx.vp.border))),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text((i + 1).toString().padLeft(2, '0'), style: sheetCtx.mono(size: 12, weight: FontWeight.w800, color: i == currentIndex ? sheetCtx.vp.accent : sheetCtx.vp.faint)),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(list[i].displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetCtx.sans(size: 14.5, weight: FontWeight.w800, letterSpacing: -0.2)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_ruleCount(list[i])} rules · ${_checkCount(list[i])} checks · ${_chartCount(list[i])} charts',
                                    style: sheetCtx.sans(size: 11.5, weight: FontWeight.w500, color: sheetCtx.vp.muted),
                                  ),
                                ],
                              ),
                            ),
                            if (i == currentIndex)
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(color: sheetCtx.vp.accentSoft, shape: BoxShape.circle),
                                alignment: Alignment.center,
                                child: Icon(Icons.check_rounded, size: 14, color: sheetCtx.vp.accent),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            VaultButton(
              label: 'New strategy',
              icon: Icons.add_rounded,
              variant: VaultButtonVariant.secondary,
              expand: true,
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _create();
              },
            ),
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
        final list = controller.strategies;
        if (list.isEmpty) {
          return Column(
            children: [
              PageTopBar(controller: controller, title: 'Playbook'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 12, bottom: 132),
                  children: [
                    EmptyBlock(
                      icon: Icons.menu_book_rounded,
                      title: 'No strategies yet',
                      body: 'Write the setup you trade best: thesis, profile, checklist, rules and reference charts.',
                      topPadding: 48,
                      actions: [
                        PillButton(label: 'New strategy', icon: Icons.add_rounded, primary: true, height: 40, padding: 16, onTap: _create),
                        PillButton(label: controller.importing ? 'Loading sample…' : 'Load sample vault', icon: Icons.auto_awesome_outlined, height: 40, padding: 16, onTap: controller.importing ? null : controller.loadDemoData),
                      ],
                    ),
                    const AppSignature(padding: EdgeInsets.fromLTRB(20, 8, 20, 4)),
                  ],
                ),
              ),
            ],
          );
        }
        final idx = _index.clamp(0, list.length - 1);
        final active = list[idx];
        final library = _view == 'library';
        final actions = library
            ? <Widget>[
                IconBtn(icon: Icons.library_books_rounded, semanticLabel: 'Back to strategy sheet', size: 40, iconSize: 19, active: true, onTap: () => setState(() => _view = 'sheet')),
                IconBtn(icon: Icons.add_rounded, semanticLabel: 'New strategy', size: 40, iconSize: 21, onTap: _create),
              ]
            : <Widget>[
                IconBtn(icon: Icons.library_books_outlined, semanticLabel: 'All strategies', size: 40, iconSize: 19, onTap: () => setState(() => _view = 'library')),
                IconBtn(
                  icon: Icons.file_download_outlined,
                  semanticLabel: 'Share playbook as PDF',
                  size: 40,
                  iconSize: 19,
                  onTap: controller.pdfBusy ? null : () => controller.sharePlaybookPdf(active),
                ),
                IconBtn(icon: Icons.edit_outlined, semanticLabel: 'Edit strategy', size: 40, iconSize: 19, onTap: () => _openEditor(active)),
              ];
        return Column(
          children: [
            PageTopBar(controller: controller, title: 'Playbook', actions: actions),
            Expanded(
              child: library ? _buildLibrary(context, list, idx) : _buildSheet(context, list, active, idx),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLibrary(BuildContext context, List<Strategy> list, int current) {
    final p = context.vp;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 132),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Strategy ledger', style: context.sans(size: 18, weight: FontWeight.w800, letterSpacing: -0.3, height: 1.15)),
                  const SizedBox(height: 4),
                  Text('${list.length} strateg${list.length == 1 ? 'y' : 'ies'} · tap to open the sheet', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted)),
                ],
              ),
            ),
            PillButton(label: 'New', icon: Icons.add_rounded, primary: true, height: 36, padding: 12, onTap: _create),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
          child: Column(
            children: [
              for (var i = 0; i < list.length; i++)
                Pressable(
                  onTap: () => setState(() {
                    _index = i;
                    _view = 'sheet';
                  }),
                  semanticLabel: '${list[i].displayName}, ${_ruleCount(list[i])} rules, ${_checkCount(list[i])} checks, ${_chartCount(list[i])} charts',
                  excludeSemantics: true,
                  button: false,
                  pressedScale: 0.99,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: SizedBox(
                            width: 28,
                            child: Text(
                              (i + 1).toString().padLeft(2, '0'),
                              style: context.mono(size: 13, weight: FontWeight.w800, color: i == current ? p.accent : p.faint),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Flexible(
                                    child: Text(list[i].displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 15, weight: FontWeight.w800, letterSpacing: -0.25)),
                                  ),
                                  if (i == current) ...[
                                    const SizedBox(width: 8),
                                    Text('ACTIVE', style: context.sans(size: 9.5, weight: FontWeight.w800, letterSpacing: 0.7, color: p.accent)),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                list[i].thesis.trim().isEmpty ? 'No thesis written yet.' : list[i].thesis.trim(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: list[i].thesis.trim().isEmpty
                                    ? context.sans(size: 12.2, weight: FontWeight.w500, color: p.faint, height: 1.45).copyWith(fontStyle: FontStyle.italic)
                                    : context.sans(size: 12.2, weight: FontWeight.w500, color: p.muted, height: 1.45),
                              ),
                              const SizedBox(height: 7),
                              Text(
                                '${_ruleCount(list[i])} rules · ${_checkCount(list[i])} checks · ${_chartCount(list[i])} charts',
                                style: context.sans(size: 11, weight: FontWeight.w500, color: p.faint),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Icon(Icons.chevron_right_rounded, size: 18, color: p.faint),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const AppSignature(padding: EdgeInsets.only(top: 2, bottom: 0)),
      ],
    );
  }

  Widget _buildSheet(BuildContext context, List<Strategy> list, Strategy strategy, int idx) {
    final p = context.vp;
    final ticks = _ticksFor(strategy.id);
    final checklist = strategy.checklist.where((c) => c.trim().isNotEmpty).toList();
    final done = ticks.where((i) => i < checklist.length).length;
    final profileRows = strategy.profile.where((r) => r.k.trim().isNotEmpty || r.v.trim().isNotEmpty).toList();
    final totalRules = _ruleCount(strategy);
    final shotShots = strategy.screenshots.where((s) => s.url.isNotEmpty).toList();
    final canAddChart = shotShots.length < kStrategyShotLimit;
    final allOpen = _ruleSections.where((s) => strategy.ruleList(s.key).isNotEmpty).every((s) => _openRules.contains(s.key));

    return ListView(
      padding: const EdgeInsets.only(top: 12, bottom: 132),
      children: [
        // Strategy switcher row.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              children: [
                Expanded(
                  child: Pressable(
                    onTap: () => _openPicker(list, idx),
                    semanticLabel: 'Switch strategy. Showing ${strategy.displayName}, ${idx + 1} of ${list.length}',
                    excludeSemantics: true,
                    pressedScale: 0.985,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 56),
                      padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
                      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderStrong)),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('STRATEGY', style: context.eyebrow(size: 9.5)),
                                const SizedBox(height: 3),
                                Text(strategy.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 14.5, weight: FontWeight.w800, letterSpacing: -0.25, height: 1.15)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('${idx + 1} / ${list.length}', style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.muted)),
                          const SizedBox(width: 3),
                          Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: p.muted),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: 'New strategy',
                  onTap: _create,
                  child: Pressable(
                    onTap: _create,
                    excludeSemantics: true,
                    pressedScale: 0.94,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.accent.withValues(alpha: 0.3)),
                      ),
                      alignment: Alignment.center,
                      child: Icon(Icons.add_rounded, size: 23, color: p.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Thesis card with readiness.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LedgerCard(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('THESIS', style: context.eyebrow(size: 10.5, color: p.accent)),
                const SizedBox(height: 10),
                Text(strategy.displayName, style: context.sans(size: 22, weight: FontWeight.w800, letterSpacing: -0.6, height: 1.18)),
                const SizedBox(height: 10),
                Text(
                  strategy.thesis.trim().isEmpty ? 'No thesis written yet.' : strategy.thesis.trim(),
                  style: strategy.thesis.trim().isEmpty
                      ? context.sans(size: 13.5, weight: FontWeight.w500, color: p.muted, height: 1.6).copyWith(fontStyle: FontStyle.italic)
                      : context.sans(size: 13.5, weight: FontWeight.w500, color: p.inkDim, height: 1.6),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.only(top: 14),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Pre-trade readiness',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.muted),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('$done of ${checklist.length} checked', maxLines: 1, style: context.sans(size: 11.5, weight: FontWeight.w800, color: p.ink)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: checklist.isEmpty ? 0 : (done / checklist.length).clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: p.surfaceAlt,
                          color: checklist.isNotEmpty && done == checklist.length ? p.green : p.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Strategy profile card.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LedgerCard(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('STRATEGY PROFILE', style: context.eyebrow(size: 9.5)),
                const SizedBox(height: 8),
                if (profileRows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10, top: 2),
                    child: Text('No profile rows yet. Add markets, session or risk limits in the editor.', style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.5)),
                  )
                else
                  for (var i = 0; i < profileRows.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.border))),
                      child: LayoutBuilder(
                        builder: (context, box) => Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.42),
                              child: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(profileRows[i].k, maxLines: 1, style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                profileRows[i].v.trim().isEmpty ? '—' : profileRows[i].v.trim(),
                                textAlign: TextAlign.right,
                                style: profileRows[i].v.trim().isEmpty
                                    ? context.sans(size: 13, weight: FontWeight.w500, color: p.faint)
                                    : context.sans(size: 13, weight: FontWeight.w700, color: p.ink, height: 1.38),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Pre-trade checklist card.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LedgerCard(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('Pre-trade checklist', maxLines: 1, style: context.sans(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.2)),
                      ),
                    ),
                    if (done > 0) ...[
                      const SizedBox(width: 8),
                      TextAction(label: 'Reset', icon: Icons.refresh_rounded, onTap: () => _resetTicks(strategy.id)),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                if (checklist.isEmpty)
                  Text('No checklist yet. Add the checks you run before every entry in the editor.', style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.5))
                else
                  for (var i = 0; i < checklist.length; i++)
                    Container(
                      decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: p.border))),
                      child: Pressable(
                        onTap: () => _toggleTick(strategy.id, i),
                        semanticLabel: '${checklist[i]}, ${ticks.contains(i) ? 'checked' : 'not checked'}',
                        excludeSemantics: true,
                        button: false,
                        pressedScale: 0.99,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 46),
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                          child: Row(
                            children: [
                              CheckGlyph(done: ticks.contains(i)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  checklist[i],
                                  style: ticks.contains(i)
                                      ? context.sans(size: 13, weight: FontWeight.w500, color: p.muted, height: 1.4).copyWith(decoration: TextDecoration.lineThrough, decorationColor: p.faint)
                                      : context.sans(size: 13, weight: FontWeight.w500, color: p.inkDim, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Rulebook card.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LedgerCard(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Rulebook', style: context.sans(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.2)),
                    const Spacer(),
                    if (totalRules > 0)
                      TextAction(
                        label: allOpen ? 'Collapse all' : 'Expand all',
                        onTap: () => setState(() {
                          if (allOpen) {
                            _openRules.clear();
                          } else {
                            _openRules.addAll([for (final s in _ruleSections) if (strategy.ruleList(s.key).isNotEmpty) s.key]);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                if (totalRules == 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10, top: 4),
                    child: Text('No rules yet. Write entry, exit and risk rules in the editor.', style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.5)),
                  )
                else
                  for (final section in _ruleSections)
                    Builder(builder: (context) {
                      final items = strategy.ruleList(section.key).where((r) => r.trim().isNotEmpty).toList();
                      if (items.isEmpty) return const SizedBox.shrink();
                      final tone = playbookRuleTone(p, section.key);
                      final open = _openRules.contains(section.key);
                      return Container(
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              button: true,
                              expanded: open,
                              label: '${section.label}, ${items.length} rule${items.length == 1 ? '' : 's'}',
                              onTap: () => setState(() {
                                if (!_openRules.add(section.key)) _openRules.remove(section.key);
                              }),
                              child: Pressable(
                                onTap: () => setState(() {
                                  if (!_openRules.add(section.key)) _openRules.remove(section.key);
                                }),
                                excludeSemantics: true,
                                button: false,
                                pressedScale: 0.99,
                                child: Container(
                                  constraints: const BoxConstraints(minHeight: 52),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(section.label.toUpperCase(), style: context.sans(size: 11, weight: FontWeight.w800, letterSpacing: 1.0, color: tone, height: 1.2)),
                                            const SizedBox(height: 2),
                                            Text(section.hint, style: context.sans(size: 11.5, weight: FontWeight.w500, color: p.muted, height: 1.2)),
                                          ],
                                        ),
                                      ),
                                      Text('${items.length}', style: context.sans(size: 11.5, weight: FontWeight.w700, color: p.muted)),
                                      const SizedBox(width: 8),
                                      AnimatedRotation(
                                        turns: open ? 0.5 : 0,
                                        duration: const Duration(milliseconds: 160),
                                        curve: Curves.easeOutCubic,
                                        child: Icon(Icons.expand_more_rounded, size: 19, color: open ? p.inkDim : p.faint),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (open)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12, top: 2),
                                child: Column(
                                  children: [
                                    for (var i = 0; i < items.length; i++)
                                      Padding(
                                        padding: EdgeInsets.only(bottom: i == items.length - 1 ? 0 : 8),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.baseline,
                                          textBaseline: TextBaseline.alphabetic,
                                          children: [
                                            SizedBox(width: 22, child: Text('${i + 1}', style: context.sans(size: 11, weight: FontWeight.w800, color: tone, height: 1.3))),
                                            Expanded(child: Text(items[i], style: context.sans(size: 12.8, weight: FontWeight.w500, color: p.inkDim, height: 1.48))),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                if (totalRules > 0) const SizedBox(height: 0),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Reference charts card.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LedgerCard(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('Reference charts', maxLines: 1, style: context.sans(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.2)),
                      ),
                    ),
                    if (canAddChart) ...[
                      const SizedBox(width: 8),
                      TextAction(label: 'Add chart', icon: Icons.add_rounded, onTap: () => _addChart(strategy)),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                if (shotShots.isEmpty && !canAddChart)
                  Text('No reference charts yet.', style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted))
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final tileWidth = (constraints.maxWidth - 12) / 2;
                      final urls = [for (final s in shotShots) s.url];
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final shot in shotShots)
                            SizedBox(
                              width: tileWidth,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Pressable(
                                    onTap: () => openShotViewer(context, controller, urls, urls.indexOf(shot.url)),
                                    semanticLabel: 'Open reference chart ${shot.caption}',
                                    excludeSemantics: true,
                                    button: false,
                                    pressedScale: 0.98,
                                    child: AspectRatio(
                                      aspectRatio: 16 / 10,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: VaultImage(controller: controller, url: shot.url, radius: 10),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    shot.caption.trim().isEmpty ? 'Reference chart' : shot.caption.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.sans(size: 11.5, weight: FontWeight.w600, color: p.inkDim),
                                  ),
                                ],
                              ),
                            ),
                          if (canAddChart)
                            SizedBox(
                              width: tileWidth,
                              child: AspectRatio(
                                aspectRatio: 16 / 10,
                                child: DashedBox(
                                  radius: 10,
                                  onTap: () => _addChart(strategy),
                                  semanticLabel: 'Add reference chart',
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.add_rounded, size: 18, color: p.muted),
                                      const SizedBox(height: 4),
                                      Text('Add chart', style: context.sans(size: 11, weight: FontWeight.w600, color: p.muted)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Footer actions.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: VaultButton(
                  label: controller.pdfBusy ? 'Preparing…' : 'Share as PDF',
                  icon: Icons.file_download_outlined,
                  variant: VaultButtonVariant.secondary,
                  expand: true,
                  busy: controller.pdfBusy,
                  onTap: controller.pdfBusy ? null : () => controller.sharePlaybookPdf(strategy),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: VaultButton(
                  label: 'Edit strategy',
                  icon: Icons.edit_outlined,
                  variant: VaultButtonVariant.primary,
                  expand: true,
                  onTap: () => _openEditor(strategy),
                ),
              ),
            ],
          ),
        ),
        const AppSignature(padding: EdgeInsets.fromLTRB(20, 18, 20, 4)),
      ],
    );
  }
}

TextStyle contextWidgetSans(BuildContext context, double size) => context.sans(size: size, weight: FontWeight.w500, color: context.vp.muted);

// ------------------------------------------------------------------- editor

class _PairCtl {
  _PairCtl(String k, String v)
      : key = TextEditingController(text: k),
        value = TextEditingController(text: v);
  final TextEditingController key;
  final TextEditingController value;
  void dispose() {
    key.dispose();
    value.dispose();
  }
}

class _RuleCtl {
  _RuleCtl(String text) : ctl = TextEditingController(text: text);
  final TextEditingController ctl;
  void dispose() => ctl.dispose();
}

class _ShotCtl {
  _ShotCtl(String caption, this.url) : caption = TextEditingController(text: caption);
  final TextEditingController caption;
  String url;
  void dispose() => caption.dispose();
}

/// Full-screen strategy editor matching the Playbook design: "Sheet" back and
/// accent "Done" in the top bar, hairline sections, colored rule groups, shot
/// cards, danger zone and a bottom delete confirmation sheet.
class StrategyEditorScreen extends StatefulWidget {
  const StrategyEditorScreen({super.key, required this.controller, required this.strategy, this.isNew = false});

  final VaultController controller;
  final Strategy strategy;
  final bool isNew;

  @override
  State<StrategyEditorScreen> createState() => _StrategyEditorScreenState();
}

class _StrategyEditorScreenState extends State<StrategyEditorScreen> {
  late final TextEditingController _name;
  late final TextEditingController _thesis;
  late final List<_PairCtl> _profile;
  late final List<_RuleCtl> _checklist;
  late final Map<String, List<_RuleCtl>> _rules;
  late final List<_ShotCtl> _shots;
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.strategy;
    _name = TextEditingController(text: s.name);
    _thesis = TextEditingController(text: s.thesis);
    _profile = [for (final r in s.profile) _PairCtl(r.k, r.v)];
    _checklist = [for (final c in s.checklist) _RuleCtl(c)];
    _rules = {for (final key in kStrategyRuleKeys) key: [for (final r in s.ruleList(key)) _RuleCtl(r)]};
    _shots = [for (final shot in s.screenshots) _ShotCtl(shot.caption, shot.url)];
    if (_shots.isEmpty) {
      for (final caption in kStrategyShotSlots) {
        _shots.add(_ShotCtl(caption, ''));
      }
    }
    for (final c in [_name, _thesis]) {
      c.addListener(_touch);
    }
  }

  void _touch() {
    if (!_dirty) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _name.dispose();
    _thesis.dispose();
    for (final p in _profile) {
      p.dispose();
    }
    for (final c in _checklist) {
      c.dispose();
    }
    for (final list in _rules.values) {
      for (final r in list) {
        r.dispose();
      }
    }
    for (final s in _shots) {
      s.dispose();
    }
    super.dispose();
  }

  Strategy _build() {
    List<String> clean(List<_RuleCtl> list) => [for (final r in list) if (r.ctl.text.trim().isNotEmpty) r.ctl.text.trim()];
    return Strategy(
      id: widget.strategy.id,
      name: _name.text.trim().isEmpty ? 'Untitled strategy' : _name.text.trim(),
      thesis: _thesis.text.trim(),
      profile: [for (final p in _profile) if (p.key.text.trim().isNotEmpty || p.value.text.trim().isNotEmpty) StrategyProfileRow(k: p.key.text.trim(), v: p.value.text.trim())],
      checklist: clean(_checklist),
      entry: clean(_rules['entry']!),
      exit: clean(_rules['exit']!),
      risk: clean(_rules['risk']!),
      manage: clean(_rules['manage']!),
      nogo: clean(_rules['nogo']!),
      mind: clean(_rules['mind']!),
      review: clean(_rules['review']!),
      screenshots: [for (final s in _shots) StrategyScreenshot(url: s.url, caption: s.caption.text.trim())],
    );
  }

  void _addShot() {
    if (_shots.length >= kStrategyShotLimit) {
      widget.controller.showToast('Up to $kStrategyShotLimit reference screenshots.', tone: 'info');
      return;
    }
    setState(() {
      _shots.add(_ShotCtl('', ''));
      _dirty = true;
    });
  }

  Future<void> _pickShot(int index) async {
    final picked = await widget.controller.pickScreenshots(limit: 1);
    if (picked == null || picked.isEmpty || !mounted) return;
    setState(() {
      _shots[index].url = picked.first;
      _dirty = true;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      widget.controller.showToast('Give the strategy a name first.', tone: 'error');
      return;
    }
    if (_checklist.length > kStrategyListLimit || _rules.values.any((l) => l.length > kStrategyListLimit)) {
      widget.controller.showToast('Each rule list allows up to $kStrategyListLimit items.', tone: 'error');
      return;
    }
    final name = _name.text.trim().isEmpty ? 'Untitled strategy' : _name.text.trim();
    if (_name.text.trim().isEmpty) _name.text = name;
    setState(() => _saving = true);
    final saved = await widget.controller.saveStrategy(_build(), announce: true);
    if (!mounted) return;
    if (saved == null) {
      setState(() => _saving = false);
      return;
    }
    _dirty = false;
    Navigator.of(context).pop();
  }

  Future<void> _close() async {
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showConfirmDialog(
      context: context,
      title: 'Discard changes?',
      message: 'Your edits to this strategy are not saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(
      context: context,
      title: 'Delete strategy?',
      message: '“${widget.strategy.displayName}” will be removed from the playbook. Removes its rules, checklist, and charts.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    _dirty = false;
    await widget.controller.deleteStrategy(widget.strategy.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final existing = widget.controller.strategies.where((s) => s.id == widget.strategy.id).firstOrNull;
    final isNew = widget.isNew && existing == null;
    final topInset = MediaQuery.paddingOf(context).top;
    final shotCount = _shots.where((s) => s.url.isNotEmpty).length;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: p.bg,
        body: Column(
          children: [
            Container(
              padding: EdgeInsets.only(top: topInset),
              decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border))),
              child: SizedBox(
                height: 52,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 10, 0),
                  child: Row(
                    children: [
                      IconBtn(icon: Icons.arrow_back_ios_new_rounded, semanticLabel: 'Close strategy editor', size: 38, iconSize: 16, onTap: _close),
                      Pressable(
                        onTap: _close,
                        semanticLabel: 'Back to sheet',
                        excludeSemantics: true,
                        pressedScale: 0.96,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                          child: Text('Sheet', style: context.sans(size: 13.5, weight: FontWeight.w700, color: p.inkDim)),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(isNew ? 'New strategy' : 'Edit Strategy', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 15, weight: FontWeight.w800, letterSpacing: -0.2)),
                        ),
                      ),
                      IconBtn(icon: Icons.file_download_outlined, semanticLabel: 'Share strategy as PDF', size: 38, iconSize: 18, onTap: _saving ? null : _sharePdf),
                      const SizedBox(width: 4),
                      Semantics(
                        button: true,
                        label: _saving ? 'Saving' : 'Done',
                        onTap: _saving ? null : _save,
                        child: Pressable(
                          onTap: _saving ? null : _save,
                          excludeSemantics: true,
                          pressedScale: 0.95,
                          child: Container(
                            height: 36,
                            constraints: const BoxConstraints(minWidth: 64),
                            padding: const EdgeInsets.symmetric(horizontal: 15),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(18)),
                            child: _saving
                                ? SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent))
                                : Text('Done', style: context.sans(size: 13, weight: FontWeight.w800, color: p.onAccent, height: 1.1)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.only(bottom: 34 + MediaQuery.viewInsetsOf(context).bottom),
                children: [
                  _EdSection(
                    title: 'Strategy sheet',
                    child: Column(
                      children: [
                        VaultField(
                          label: 'Name',
                          controller: _name,
                          hint: 'Opening Range Breakout',
                          textCapitalization: TextCapitalization.words,
                          maxLength: 120,
                          style: context.sans(size: 15, weight: FontWeight.w700, letterSpacing: -0.2),
                        ),
                        const SizedBox(height: 12),
                        VaultField(
                          label: 'Thesis',
                          controller: _thesis,
                          hint: 'What edge does this setup have, and why does it repeat?',
                          maxLines: 3,
                          maxLength: 2000,
                        ),
                      ],
                    ),
                  ),
                  _EdSection(
                    title: 'Strategy profile',
                    trailing: TextAction(
                      label: 'Add profile row',
                      icon: Icons.add_rounded,
                      onTap: () => setState(() {
                        if (_profile.length < 12) _profile.add(_PairCtl('', ''));
                        _dirty = true;
                      }),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < _profile.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(flex: 10, child: _miniField(context, _profile[i].key, 'Label', onChanged: _touch, maxLength: 80, weight: FontWeight.w700)),
                                const SizedBox(width: 6),
                                Expanded(flex: 12, child: _miniField(context, _profile[i].value, 'Value', onChanged: _touch, maxLength: 160)),
                                const SizedBox(width: 2),
                                _DelMini(semanticLabel: 'Remove profile row ${i + 1}', onTap: () => setState(() {
                                      _profile.removeAt(i).dispose();
                                      _dirty = true;
                                    })),
                              ],
                            ),
                          ),
                        if (_profile.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Align(alignment: Alignment.centerLeft, child: Text('No profile rows yet.', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted))),
                          ),
                      ],
                    ),
                  ),
                  _EdSection(
                    title: 'Pre-trade checklist',
                    trailing: TextAction(
                      label: 'Add check',
                      icon: Icons.add_rounded,
                      onTap: () => setState(() {
                        if (_checklist.length < kStrategyListLimit) _checklist.add(_RuleCtl(''));
                        _dirty = true;
                      }),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < _checklist.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                const Padding(padding: EdgeInsets.only(top: 2), child: CheckGlyph(done: false, size: 15)),
                                const SizedBox(width: 8),
                                Expanded(child: _miniField(context, _checklist[i].ctl, 'e.g. Higher-timeframe trend is clear', onChanged: _touch, maxLength: 300, maxLines: null)),
                                const SizedBox(width: 2),
                                _DelMini(semanticLabel: 'Remove checklist item ${i + 1}', onTap: () => setState(() {
                                      _checklist.removeAt(i).dispose();
                                      _dirty = true;
                                    })),
                              ],
                            ),
                          ),
                        if (_checklist.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Align(alignment: Alignment.centerLeft, child: Text('Add the checks you run before every entry.', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted))),
                          ),
                      ],
                    ),
                  ),
                  for (final section in _ruleSections)
                    Builder(builder: (context) {
                      final tone = playbookRuleTone(p, section.key);
                      final list = _rules[section.key]!;
                      return _EdSection(
                        title: section.label.toUpperCase(),
                        titleColor: tone,
                        subtitle: section.hint,
                        trailing: TextAction(
                          label: 'Add rule',
                          icon: Icons.add_rounded,
                          onTap: () => setState(() {
                            if (list.length < kStrategyListLimit) list.add(_RuleCtl(''));
                            _dirty = true;
                          }),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < list.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: SizedBox(width: 22, child: Text('${i + 1}', style: context.sans(size: 11, weight: FontWeight.w800, color: tone))),
                                    ),
                                    Expanded(child: _miniField(context, list[i].ctl, section.hint, onChanged: _touch, maxLength: 300, maxLines: null)),
                                    const SizedBox(width: 2),
                                    _DelMini(semanticLabel: 'Remove rule ${i + 1} from ${section.label}', onTap: () => setState(() {
                                          list.removeAt(i).dispose();
                                          _dirty = true;
                                        })),
                                  ],
                                ),
                              ),
                            if (list.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Align(alignment: Alignment.centerLeft, child: Text('No ${section.label.toLowerCase()} yet.', style: context.sans(size: 12, weight: FontWeight.w500, color: p.muted))),
                              ),
                          ],
                        ),
                      );
                    }),
                  _EdSection(
                    title: 'Reference screenshots',
                    subtitle: '$shotCount attached · up to $kStrategyShotLimit',
                    trailing: TextAction(label: 'Add screenshot slot', icon: Icons.add_rounded, onTap: _addShot),
                    child: Column(
                      children: [
                        for (var i = 0; i < _shots.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 82,
                                    height: 54,
                                    child: _shots[i].url.isEmpty
                                        ? DashedBox(
                                            radius: 8,
                                            onTap: () => _pickShot(i),
                                            semanticLabel: 'Add reference screenshot ${i + 1}',
                                            child: Icon(Icons.add_photo_alternate_outlined, size: 19, color: p.muted),
                                          )
                                        : VaultImage(
                                            controller: widget.controller,
                                            url: _shots[i].url,
                                            width: 82,
                                            height: 54,
                                            radius: 8,
                                            onTap: () {
                                              final urls = [for (final s in _shots) if (s.url.isNotEmpty) s.url];
                                              openShotViewer(context, widget.controller, urls, urls.indexOf(_shots[i].url));
                                            },
                                          ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _miniField(context, _shots[i].caption, 'Caption (e.g. A+ setup)', onChanged: _touch, maxLength: 100, weight: FontWeight.w700),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            _miniLink(context, _shots[i].url.isEmpty ? 'Upload' : 'Replace', () => _pickShot(i)),
                                            if (_shots[i].url.isNotEmpty) ...[
                                              const SizedBox(width: 12),
                                              _miniLink(context, 'Clear', () => setState(() {
                                                    _shots[i].url = '';
                                                    _dirty = true;
                                                  })),
                                            ],
                                            const Spacer(),
                                            if (_shots.length > 1) _miniLink(context, 'Remove', () => setState(() {
                                                  _shots.removeAt(i).dispose();
                                                  _dirty = true;
                                                }), danger: true),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!isNew)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                        decoration: BoxDecoration(
                          color: p.red.withValues(alpha: p.isDark ? 0.08 : 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.red.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Delete strategy', style: context.sans(size: 12.5, weight: FontWeight.w800)),
                                  const SizedBox(height: 2),
                                  Text('Removes its rules, checklist, and charts.', style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Pressable(
                              onTap: _delete,
                              semanticLabel: 'Delete strategy',
                              excludeSemantics: true,
                              pressedScale: 0.96,
                              child: Container(
                                height: 36,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: p.red.withValues(alpha: 0.45))),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.delete_outline_rounded, size: 14, color: p.red),
                                    const SizedBox(width: 5),
                                    Text('Delete', style: context.sans(size: 12, weight: FontWeight.w800, color: p.red)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                    child: VaultButton(
                      label: _saving ? 'Saving…' : 'Save strategy',
                      icon: Icons.check_rounded,
                      variant: VaultButtonVariant.primary,
                      expand: true,
                      busy: _saving,
                      onTap: _save,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sharePdf() async {
    final saved = await widget.controller.saveStrategy(_build(), announce: false);
    if (saved == null || !mounted) return;
    _dirty = false;
    await widget.controller.sharePlaybookPdf(saved);
  }
}

class _EdSection extends StatelessWidget {
  const _EdSection({required this.title, this.subtitle, this.trailing, required this.child, this.titleColor});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: titleColor != null
                          ? context.sans(size: 11, weight: FontWeight.w800, letterSpacing: 1.0, color: titleColor, height: 1.2)
                          : context.eyebrow(size: 11, color: p.muted),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: context.sans(size: 11, weight: FontWeight.w500, color: p.faint)),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

InputDecoration _miniDecoration(VaultPalette p, String hint) => InputDecoration(
      hintText: hint,
      counterText: '',
      hintStyle: TextStyle(color: p.faint, fontFamily: 'Manrope', fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      filled: true,
      fillColor: p.surface,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.borderStrong.withValues(alpha: p.isDark ? 0.85 : 1))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.accent, width: 1.5)),
    );

Widget _miniField(BuildContext context, TextEditingController controller, String hint, {required VoidCallback onChanged, int? maxLength, int? maxLines, FontWeight weight = FontWeight.w500}) {
  final p = context.vp;
  return TextField(
    controller: controller,
    onChanged: (_) => onChanged(),
    maxLength: maxLength,
    maxLines: maxLines ?? 1,
    minLines: 1,
    style: context.sans(size: 12, weight: weight, color: p.ink, height: 1.45).copyWith(letterSpacing: -0.1),
    decoration: _miniDecoration(p, hint),
  );
}

Widget _miniLink(BuildContext context, String label, VoidCallback onTap, {bool danger = false}) {
  final p = context.vp;
  return Pressable(
    onTap: onTap,
    semanticLabel: label,
    excludeSemantics: true,
    pressedScale: 0.95,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(label, style: context.sans(size: 11, weight: FontWeight.w800, color: danger ? p.red : p.accent, height: 1.1)),
    ),
  );
}

class _DelMini extends StatelessWidget {
  const _DelMini({required this.semanticLabel, required this.onTap});
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Pressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      excludeSemantics: true,
      pressedScale: 0.92,
      child: Container(
        width: 32,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(9)),
        child: Icon(Icons.close_rounded, size: 16, color: p.faint),
      ),
    );
  }
}
