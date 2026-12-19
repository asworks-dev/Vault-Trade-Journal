// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/shot_image.dart';
import '../widgets/ui.dart';

/// Playbook library: every strategy as a numbered ledger chapter with its
/// thesis, rule counts and reference shots. Tapping opens the full editor.
class PlaybookScreen extends StatelessWidget {
  const PlaybookScreen({super.key, required this.controller});
  final VaultController controller;

  void _create(BuildContext context) {
    final strategy = blankStrategy('Untitled strategy');
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StrategyEditorScreen(controller: controller, strategy: strategy, isNew: true)));
  }

  void _open(BuildContext context, Strategy strategy) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StrategyEditorScreen(controller: controller, strategy: strategy)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final list = controller.strategies;
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 118),
          children: [
            _PlaybookIntro(count: list.length, onCreate: () => _create(context)),
            const SizedBox(height: 12),
            if (list.isEmpty)
              _EmptyPlaybook(onCreate: () => _create(context))
            else ...[
              SectionHeader('Strategies', subtitle: '${list.length} in your playbook · tap to open and edit the full rules'),
              const SizedBox(height: 10),
              for (var i = 0; i < list.length; i++) ...[
                _StrategyCard(index: i + 1, strategy: list[i], onTap: () => _open(context, list[i])),
                const SizedBox(height: 10),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _PlaybookIntro extends StatelessWidget {
  const _PlaybookIntro({required this.count, required this.onCreate});
  final int count;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('STRATEGY & DISCIPLINE', style: context.eyebrow(size: 8.6, color: p.muted)),
                    const SizedBox(height: 3),
                    Text('Playbook & Rules', style: context.sans(size: 17, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1)),
                  ],
                ),
              ),
              VaultButton(
                label: 'New strategy',
                icon: Icons.add_rounded,
                size: VaultButtonSize.sm,
                variant: VaultButtonVariant.primary,
                onTap: onCreate,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            count == 0
                ? 'Write the setup, the rules and the risk. Trade only what you can repeat.'
                : '$count strateg${count == 1 ? 'y' : 'ies'} · every rule, checklist and screenshot stays in one place and prints with your PDF.',
            style: context.sans(size: 11.8, weight: FontWeight.w500, color: p.muted, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _EmptyPlaybook extends StatelessWidget {
  const _EmptyPlaybook({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      shadow: false,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(9)),
            alignment: Alignment.center,
            child: Icon(Icons.collections_bookmark_outlined, size: 19, color: p.accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No strategies yet', style: context.sans(size: 13.5, weight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  'Start with the setup you trade best: thesis, profile, checklist, rules and screenshots.',
                  style: context.sans(size: 11.5, color: p.muted, weight: FontWeight.w500, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StrategyCard extends StatelessWidget {
  const _StrategyCard({required this.index, required this.strategy, required this.onTap});
  final int index;
  final Strategy strategy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final ruleCount = [strategy.entry, strategy.exit, strategy.risk, strategy.manage, strategy.nogo, strategy.mind, strategy.review].fold<int>(0, (sum, l) => sum + l.where((s) => s.trim().isNotEmpty).length);
    final checks = strategy.checklist.where((s) => s.trim().isNotEmpty).length;
    final shots = strategy.screenshots.where((s) => s.url.isNotEmpty).length;
    final thesis = strategy.thesis.trim();
    return VaultCard(
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
      onTap: onTap,
      semanticLabel: 'Strategy ${strategy.displayName}, $ruleCount rules, $checks checklist items, $shots screenshots',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(index.toString().padLeft(2, '0'), style: context.display(size: 30, color: p.accent, height: 1)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strategy.displayName, style: context.display(size: 24, height: 1.05), maxLines: 2, overflow: TextOverflow.ellipsis),
                if (thesis.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(thesis, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.45)),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Pill(label: '$ruleCount rules', mono: true, fontSize: 9.5, height: 22, fg: p.inkDim),
                    Pill(label: '$checks checks', mono: true, fontSize: 9.5, height: 22, fg: p.inkDim),
                    Pill(label: '$shots shots', mono: true, fontSize: 9.5, height: 22, fg: shots > 0 ? p.accent : p.muted, bg: shots > 0 ? p.accentSoft : null),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Icon(Icons.chevron_right_rounded, color: p.faint, size: 22),
          ),
        ],
      ),
    );
  }
}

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

/// Full playbook editor: identity, profile rows, checklist, seven rule
/// sections, reference screenshot slots, PDF share and delete.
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
  final bool _closing = false;

  static const _sections = [
    ('entry', 'Entry rules', 'What confirms the setup before you click buy'),
    ('exit', 'Exit rules', 'Where you take profit or accept you are wrong'),
    ('risk', 'Risk rules', 'Size, exposure and daily limits'),
    ('manage', 'Trade management', 'What you do after the entry'),
    ('nogo', 'No-go rules', 'Conditions that cancel the trade'),
    ('mind', 'Mindset', 'How you stay steady in and out of the trade'),
    ('review', 'Review', 'Questions for the post-trade journal'),
  ];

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

  Future<void> _addShot() async {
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
    if (_closing) return;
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
      title: 'Delete this strategy?',
      message: '“${widget.strategy.displayName}” and its rules, checklist and screenshots will be removed from the playbook.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    _dirty = false;
    await widget.controller.deleteStrategy(widget.strategy.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _sharePdf() async {
    final saved = await widget.controller.saveStrategy(_build(), announce: false);
    if (saved == null || !mounted) return;
    _dirty = false;
    await widget.controller.sharePlaybookPdf(saved);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final existing = widget.controller.strategies.where((s) => s.id == widget.strategy.id).firstOrNull;
    final isNew = widget.isNew && existing == null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Container(
                height: 58,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border.withValues(alpha: 0.6)))),
                child: Row(
                  children: [
                    IconBtn(icon: Icons.close_rounded, semanticLabel: 'Close strategy editor', onTap: _close),
                    const SizedBox(width: 4),
                    Expanded(child: Text(isNew ? 'New strategy' : 'Strategy', style: context.display(size: 26, height: 1))),
                    IconBtn(icon: Icons.ios_share_rounded, semanticLabel: 'Share strategy as PDF', onTap: _saving ? null : _sharePdf),
                    const SizedBox(width: 4),
                    VaultButton(label: _saving ? 'Saving…' : 'Save', icon: Icons.check_rounded, size: VaultButtonSize.sm, variant: VaultButtonVariant.primary, busy: _saving, onTap: _save),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 34 + MediaQuery.viewInsetsOf(context).bottom),
                  children: [
                    VaultCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          VaultField(
                            label: 'Strategy name',
                            controller: _name,
                            hint: 'Opening range breakout',
                            textCapitalization: TextCapitalization.words,
                            maxLength: 120,
                            style: context.display(size: 22, height: 1.2),
                          ),
                          const SizedBox(height: 12),
                          VaultField(
                            label: 'Thesis',
                            controller: _thesis,
                            hint: 'Why this setup has an edge and when it works best…',
                            maxLines: 3,
                            maxLength: 2000,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SectionHeader(
                      'Profile',
                      subtitle: 'The conditions this setup needs',
                      trailing: VaultButton(
                        label: 'Add row',
                        icon: Icons.add_rounded,
                        size: VaultButtonSize.xs,
                        onTap: () => setState(() {
                          if (_profile.length < 12) _profile.add(_PairCtl('', ''));
                          _dirty = true;
                        }),
                      ),
                    ),
                    const SizedBox(height: 8),
                    VaultCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          for (var i = 0; i < _profile.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 6,
                                    child: TextField(
                                      controller: _profile[i].key,
                                      onChanged: (_) => _touch(),
                                      maxLength: 80,
                                      style: context.sans(size: 13, weight: FontWeight.w700),
                                      decoration: _miniDecoration(p, 'Label'),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    flex: 6,
                                    child: TextField(
                                      controller: _profile[i].value,
                                      onChanged: (_) => _touch(),
                                      maxLength: 160,
                                      style: context.sans(size: 13, weight: FontWeight.w600),
                                      decoration: _miniDecoration(p, 'Value'),
                                    ),
                                  ),
                                  IconBtn(icon: Icons.close_rounded, semanticLabel: 'Remove profile row ${i + 1}', size: 34, iconSize: 16, onTap: () => setState(() {
                                        _profile.removeAt(i).dispose();
                                        _dirty = true;
                                      })),
                                ],
                              ),
                            ),
                          if (_profile.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text('No profile rows yet.', style: context.sans(size: 12, color: p.muted, weight: FontWeight.w500)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SectionHeader(
                      'Pre-trade checklist',
                      subtitle: 'Tick every box before risking capital',
                      trailing: VaultButton(
                        label: 'Add item',
                        icon: Icons.add_rounded,
                        size: VaultButtonSize.xs,
                        onTap: () => setState(() {
                          if (_checklist.length < kStrategyListLimit) _checklist.add(_RuleCtl(''));
                          _dirty = true;
                        }),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _RuleListCard(
                      items: _checklist,
                      numbered: false,
                      hint: 'Checklist item',
                      emptyText: 'Add the checks you run before every entry.',
                      onChanged: _touch,
                      onRemove: (i) => setState(() {
                        _checklist.removeAt(i).dispose();
                        _dirty = true;
                      }),
                    ),
                    const SizedBox(height: 18),
                    for (final section in _sections) ...[
                      SectionHeader(
                        section.$2,
                        subtitle: section.$3,
                        trailing: VaultButton(
                          label: 'Add rule',
                          icon: Icons.add_rounded,
                          size: VaultButtonSize.xs,
                          onTap: () => setState(() {
                            final list = _rules[section.$1]!;
                            if (list.length < kStrategyListLimit) list.add(_RuleCtl(''));
                            _dirty = true;
                          }),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _RuleListCard(
                        items: _rules[section.$1]!,
                        numbered: true,
                        hint: 'Rule ${section.$1}',
                        emptyText: 'No ${section.$2.toLowerCase()} yet.',
                        onChanged: _touch,
                        onRemove: (i) => setState(() {
                          _rules[section.$1]!.removeAt(i).dispose();
                          _dirty = true;
                        }),
                      ),
                      const SizedBox(height: 16),
                    ],
                    SectionHeader(
                      'Reference screenshots',
                      subtitle: '${_shots.where((s) => s.url.isNotEmpty).length} attached · up to $kStrategyShotLimit',
                      trailing: VaultButton(label: 'Add slot', icon: Icons.add_rounded, size: VaultButtonSize.xs, onTap: _addShot),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _shots.length; i++) ...[
                      VaultCard(
                        padding: const EdgeInsets.all(12),
                        shadow: false,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 92,
                              height: 92,
                              child: _shots[i].url.isEmpty
                                  ? Pressable(
                                      onTap: () => _pickShot(i),
                                      semanticLabel: 'Add reference screenshot ${i + 1}',
                                      excludeSemantics: true,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: p.surfaceAlt.withValues(alpha: 0.5),
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: p.border),
                                        ),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(Icons.add_photo_alternate_outlined, size: 22, color: p.muted),
                                            const SizedBox(height: 4),
                                            Text('Add image', style: context.sans(size: 10, weight: FontWeight.w700, color: p.muted)),
                                          ],
                                        ),
                                      ),
                                    )
                                  : Stack(
                                      children: [
                                        VaultImage(
                                          controller: widget.controller,
                                          url: _shots[i].url,
                                          width: 92,
                                          height: 92,
                                          radius: 14,
                                          onTap: () => openShotViewer(context, widget.controller, [for (final s in _shots) if (s.url.isNotEmpty) s.url], [for (final s in _shots) if (s.url.isNotEmpty) s.url].indexOf(_shots[i].url)),
                                        ),
                                        Positioned(
                                          right: 3,
                                          top: 3,
                                          child: Pressable(
                                            onTap: () => setState(() {
                                              _shots[i].url = '';
                                              _dirty = true;
                                            }),
                                            semanticLabel: 'Remove screenshot ${i + 1}',
                                            excludeSemantics: true,
                                            child: Container(
                                              width: 22,
                                              height: 22,
                                              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                              alignment: Alignment.center,
                                              child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextField(
                                    controller: _shots[i].caption,
                                    onChanged: (_) => _touch(),
                                    maxLength: 100,
                                    style: context.sans(size: 13, weight: FontWeight.w700),
                                    decoration: _miniDecoration(p, 'Caption (e.g. A+ setup)'),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      if (_shots[i].url.isNotEmpty)
                                        VaultButton(label: 'Change', size: VaultButtonSize.xs, onTap: () => _pickShot(i)),
                                      const Spacer(),
                                      if (_shots.length > 1)
                                        Pressable(
                                          onTap: () => setState(() {
                                            _shots.removeAt(i).dispose();
                                            _dirty = true;
                                          }),
                                          semanticLabel: 'Remove screenshot slot ${i + 1}',
                                          excludeSemantics: true,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                            child: Text('Remove slot', style: context.sans(size: 11, weight: FontWeight.w700, color: p.red)),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 10),
                    VaultButton(
                      label: _saving ? 'Saving…' : 'Save strategy',
                      icon: Icons.check_rounded,
                      variant: VaultButtonVariant.primary,
                      expand: true,
                      busy: _saving,
                      onTap: _save,
                    ),
                    if (!isNew) ...[
                      const SizedBox(height: 10),
                      VaultButton(
                        label: 'Share strategy as PDF',
                        icon: Icons.picture_as_pdf_outlined,
                        variant: VaultButtonVariant.secondary,
                        expand: true,
                        onTap: _saving ? null : _sharePdf,
                      ),
                      const SizedBox(height: 10),
                      VaultButton(label: 'Delete strategy', icon: Icons.delete_outline_rounded, variant: VaultButtonVariant.danger, expand: true, onTap: _delete),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

InputDecoration _miniDecoration(VaultPalette p, String hint) => InputDecoration(
      hintText: hint,
      counterText: '',
      hintStyle: TextStyle(color: p.faint, fontFamily: 'Manrope', fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
      filled: true,
      fillColor: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.accent, width: 1.5)),
    );

class _RuleListCard extends StatelessWidget {
  const _RuleListCard({
    required this.items,
    required this.numbered,
    required this.hint,
    required this.emptyText,
    required this.onChanged,
    required this.onRemove,
  });

  final List<_RuleCtl> items;
  final bool numbered;
  final String hint;
  final String emptyText;
  final VoidCallback onChanged;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return VaultCard(
      padding: const EdgeInsets.all(12),
      shadow: false,
      child: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Text(emptyText, style: context.sans(size: 12, color: p.muted, weight: FontWeight.w500)),
            )
          : Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: SizedBox(
                            width: 26,
                            child: numbered
                                ? Text((i + 1).toString().padLeft(2, '0'), style: context.mono(size: 10.5, weight: FontWeight.w800, color: p.accent))
                                : Icon(Icons.check_box_outline_blank_rounded, size: 17, color: p.accent),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: items[i].ctl,
                            onChanged: (_) => onChanged(),
                            maxLength: 300,
                            maxLines: null,
                            minLines: 1,
                            style: context.sans(size: 13.5, weight: FontWeight.w600, height: 1.4),
                            decoration: _miniDecoration(p, hint),
                          ),
                        ),
                        IconBtn(icon: Icons.close_rounded, semanticLabel: 'Remove item ${i + 1}', size: 34, iconSize: 16, onTap: () => onRemove(i)),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
