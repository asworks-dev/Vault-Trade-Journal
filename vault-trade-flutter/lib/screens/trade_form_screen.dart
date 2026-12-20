// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/vault_controller.dart';
import '../logic/defaults.dart';
import '../logic/format.dart';
import '../logic/rr.dart';
import '../models/models.dart';
import '../theme/tokens.dart';
import '../widgets/shot_image.dart';
import '../widgets/ui.dart';
import 'trade_detail_screen.dart';

class _TargetCtl {
  _TargetCtl(String text) : ctl = TextEditingController(text: text);
  final TextEditingController ctl;
  void dispose() => ctl.dispose();
}

/// Full long-only trade ticket. Live maths derive exit, move, P&L and R:R.
/// Closing a dirty ticket keeps a valid draft instead of losing work.
class TradeFormScreen extends StatefulWidget {
  const TradeFormScreen({super.key, required this.controller, this.trade, this.initialDate});

  final VaultController controller;
  final Trade? trade;
  final String? initialDate;

  @override
  State<TradeFormScreen> createState() => _TradeFormScreenState();
}

class _TradeFormScreenState extends State<TradeFormScreen> {
  late final TextEditingController _symbol;
  late final TextEditingController _entry;
  late final TextEditingController _exitPrice;
  late final TextEditingController _stop;
  late final TextEditingController _shares;
  late final TextEditingController _percent;
  late final TextEditingController _rr;
  late final TextEditingController _result;
  late final TextEditingController _notes;
  final List<_TargetCtl> _targets = [];
  final Set<int> _filled = {};

  late String _date;
  String? _entryTime;
  String? _exitTime;
  late String _resultType;
  bool _resultTouched = false;
  bool _rrTouched = false;
  bool _dirty = false;
  bool _saving = false;
  bool _closing = false;
  late List<String> _screenshots;
  bool _initialized = false;

  bool get _isEdit => widget.trade != null;

  @override
  void initState() {
    super.initState();
    final t = widget.trade;
    _symbol = TextEditingController(text: t?.symbol ?? '');
    _entry = TextEditingController(text: t == null ? '' : _numText(t.entryPrice));
    _exitPrice = TextEditingController(text: t != null && (t.takeProfits ?? const []).isEmpty ? _numText(t.exitPrice) : '');
    _stop = TextEditingController(text: t?.stopLoss == null ? '' : _numText(t!.stopLoss!));
    _shares = TextEditingController(text: t?.shares?.toString() ?? '');
    _percent = TextEditingController(text: t?.percentage == null ? '' : _numText(t!.percentage!));
    _rr = TextEditingController(text: t?.rr ?? '');
    _result = TextEditingController();
    _notes = TextEditingController(text: t?.notes ?? '');
    _date = t?.date ?? widget.initialDate ?? todayKey();
    _entryTime = t?.entryTime;
    _exitTime = t?.exitTime;
    _screenshots = [...?t?.screenshots];
    _resultType = t == null ? 'win' : (t.result > 0.004 ? 'win' : (t.result < -0.004 ? 'loss' : 'breakeven'));
    _resultTouched = t != null;
    if (t != null && t.result.abs() > 0.004) {
      _result.text = _numText(t.result.abs());
    }
    for (final p in t?.takeProfits ?? const <double>[]) {
      _targets.add(_TargetCtl(_numText(p)));
    }
    for (final f in t?.filledTargets ?? const <int>[]) {
      _filled.add(f);
    }
    if (t != null && _targets.isNotEmpty) {
      _rrTouched = (t.rr ?? '').isNotEmpty;
    }
    for (final c in [_symbol, _entry, _exitPrice, _stop, _shares, _percent, _result, _notes]) {
      c.addListener(_onFieldChanged);
    }
    _entry.addListener(_syncDerived);
    _shares.addListener(_syncDerived);
    _exitPrice.addListener(_syncDerived);
    for (final t in _targets) {
      t.ctl.addListener(_syncDerived);
    }
    _initialized = true;
  }

  @override
  void dispose() {
    for (final c in [_symbol, _entry, _exitPrice, _stop, _shares, _percent, _rr, _result, _notes]) {
      c.dispose();
    }
    for (final t in _targets) {
      t.dispose();
    }
    super.dispose();
  }

  String _numText(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  double? _parse(String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll(RegExp(r'[$€£¥₹₩₽₺₪₫₴₦₱฿₵₡₲₵]'), '').replaceAll(' ', '');
    if (cleaned.isEmpty) return null;
    final value = double.tryParse(cleaned);
    return value != null && value.isFinite ? value : null;
  }

  void _onFieldChanged() {
    if (_initialized && !_dirty) {
      _dirty = true;
      setState(() {});
    }
  }

  List<double> _validTargets() {
    final out = <double>[];
    final entry = _parse(_entry.text);
    for (final t in _targets) {
      final v = _parse(t.ctl.text);
      if (v != null && v > 0 && (entry == null || v > entry)) out.add(v);
    }
    return out;
  }

  double? get _exitValue {
    final targets = _validTargets();
    if (targets.isNotEmpty) return targets.reduce((a, b) => a > b ? a : b);
    return _parse(_exitPrice.text);
  }

  double? get _computedPnl {
    final entry = _parse(_entry.text);
    final exit = _exitValue;
    final shares = _parse(_shares.text)?.round();
    if (entry == null || exit == null || shares == null || shares <= 0) return null;
    return round2((exit - entry) * shares);
  }

  void _syncDerived() {
    if (!_initialized) return;
    final targets = _validTargets();
    final stop = _parse(_stop.text);
    final entry = _parse(_entry.text);
    if (!_rrTouched) {
      final next = (entry != null && stop != null) ? calculateRr(entry: entry, stop: stop, targets: targets) : null;
      if (next != null && _rr.text != next) {
        _rr.text = next;
      }
    }
    final pnl = _computedPnl;
    if (!_resultTouched && pnl != null) {
      setState(() {
        _resultType = pnl > 0.004 ? 'win' : (pnl < -0.004 ? 'loss' : 'breakeven');
        _result.text = pnl.abs() > 0.004 ? _numText(pnl.abs()) : '';
      });
    } else if (mounted) {
      setState(() {});
    }
    _dirty = true;
  }

  Trade? _buildTrade() {
    final symbol = _symbol.text.trim().toUpperCase();
    final entry = _parse(_entry.text);
    final exit = _exitValue;
    final stop = _parse(_stop.text);
    final shares = _parse(_shares.text)?.round();
    final pct = _parse(_percent.text);
    final amount = _resultType == 'breakeven' ? 0.0 : (_parse(_result.text) ?? 0);
    final result = round2(_resultType == 'win' ? amount : (_resultType == 'loss' ? -amount : 0));
    if (symbol.isEmpty || entry == null || entry <= 0 || exit == null || exit <= 0) return null;
    final targets = _validTargets();
    final rrParsed = parseRr(_rr.text);
    return Trade(
      id: widget.trade?.id ?? uid('trade'),
      date: _date,
      symbol: symbol.length > 12 ? symbol.substring(0, 12) : symbol,
      entryPrice: round2(entry),
      exitPrice: round2(targets.isNotEmpty ? targets.last : exit),
      stopLoss: stop != null && stop > 0 && stop < entry ? round2(stop) : null,
      takeProfits: targets.isEmpty ? null : targets,
      filledTargets: _filled.isEmpty ? null : (_filled.toList()..sort()),
      shares: shares != null && shares > 0 ? shares : null,
      entryTime: _entryTime,
      exitTime: _exitTime,
      result: result,
      percentage: pct == null ? null : round2(pct.clamp(0, 100)),
      rr: rrParsed.rr,
      notes: _notes.text.length > 500 ? _notes.text.substring(0, 500) : _notes.text,
      screenshots: _screenshots.isEmpty ? null : List<String>.unmodifiable(_screenshots),
    );
  }

  Future<void> _addTarget([String value = '']) async {
    if (_targets.length >= 10) {
      widget.controller.showToast('Up to 10 take-profit targets.', tone: 'info');
      return;
    }
    final ctl = _TargetCtl(value);
    ctl.ctl.addListener(_onFieldChanged);
    ctl.ctl.addListener(_syncDerived);
    setState(() {
      _targets.add(ctl);
      _dirty = true;
    });
  }

  void _removeTarget(int index) {
    setState(() {
      _targets.removeAt(index).dispose();
      _filled.removeWhere((f) => f > _targets.length);
      _dirty = true;
    });
    _syncDerived();
  }

  void _toggleFilled(int index) {
    setState(() {
      if (!_filled.remove(index)) _filled.add(index);
      _dirty = true;
    });
  }

  Future<void> _pickDate() async {
    final initial = dateFromKey(_date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Trade date',
    );
    if (picked == null || !mounted) return;
    final next = dateKey(picked);
    final offset = picked.difference(dateFromKey(todayKey())).inDays;
    if (offset > 0 || offset < -1) {
      final future = offset > 0;
      final ok = await showConfirmDialog(
        context: context,
        title: future ? 'Add a trade for a future day?' : 'Add a trade for a past day?',
        message: future
            ? "This day hasn't happened yet. Add this trade anyway? It will be filed on this future date."
            : 'This day has already passed. Add this trade for the record anyway? It will be filed on this past date.',
        confirmLabel: 'Use this date',
        cancelLabel: 'Cancel',
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _date = next;
      _dirty = true;
    });
  }

  Future<void> _pickTime({required bool entry}) async {
    final current = entry ? _entryTime : _exitTime;
    final parts = (current ?? '09:30').split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 9, minute: int.tryParse(parts.length > 1 ? parts[1] : '30') ?? 30),
      helpText: entry ? 'Entry time' : 'Exit time',
    );
    if (picked != null && mounted) {
      final text = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        if (entry) {
          _entryTime = text;
        } else {
          _exitTime = text;
        }
        _dirty = true;
      });
    }
  }

  Future<void> _addScreenshots() async {
    final left = 12 - _screenshots.length;
    if (left <= 0) {
      widget.controller.showToast('Up to 12 screenshots per trade.', tone: 'info');
      return;
    }
    final urls = await widget.controller.pickScreenshots(limit: left);
    if (urls == null || urls.isEmpty || !mounted) return;
    setState(() {
      _screenshots.addAll(urls.take(left));
      _dirty = true;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final trade = _buildTrade();
    if (trade == null) {
      widget.controller.showToast('Add a symbol, entry price and exit or target.', tone: 'error');
      return;
    }
    if (_stop.text.trim().isNotEmpty && (trade.stopLoss == null)) {
      widget.controller.showToast('Stop loss must be above zero and below the entry.', tone: 'error');
      return;
    }
    if (_resultType != 'breakeven' && (_parse(_result.text) == null || (_parse(_result.text) ?? 0) < 0)) {
      widget.controller.showToast('Add the result amount, or choose Breakeven.', tone: 'error');
      return;
    }
    setState(() => _saving = true);
    final ok = await widget.controller.saveTrade(trade, quiet: true);
    if (!mounted) return;
    if (!ok) {
      setState(() => _saving = false);
      return;
    }
    _dirty = false;
    if (_isEdit) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => TradeDetailScreen(controller: widget.controller, trade: trade)));
    }
  }

  Future<void> _handleClose() async {
    if (_closing) return;
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    final trade = _buildTrade();
    final canDraft = trade != null && (_stop.text.trim().isEmpty || trade.stopLoss != null);
    if (canDraft) {
      _closing = true;
      final ok = await widget.controller.saveTrade(trade, quiet: true);
      if (!mounted) return;
      if (ok) {
        widget.controller.showToast(_isEdit ? 'Changes saved.' : 'Draft saved.', tone: 'info');
        Navigator.of(context).pop();
        return;
      }
      _closing = false;
      return;
    }
    final discard = await showConfirmDialog(
      context: context,
      title: 'Discard this ticket?',
      message: 'It is missing a symbol, entry price or exit, so it cannot be kept as a draft yet.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final fmt = widget.controller.fmt;
    final entry = _parse(_entry.text);
    final exit = _exitValue;
    final stop = _parse(_stop.text);
    final pnl = _computedPnl;
    final move = (entry != null && entry > 0 && exit != null) ? (exit - entry) / entry * 100 : null;
    final rrPreview = (entry != null && stop != null) ? calculateRr(entry: entry, stop: stop, targets: _validTargets()) : null;
    final resultAmount = _parse(_result.text) ?? 0;
    final signed = _resultType == 'win' ? resultAmount : (_resultType == 'loss' ? -resultAmount : 0.0);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleClose();
      },
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _FormBar(
                title: _isEdit ? 'Edit ticket' : 'New ticket',
                onClose: _handleClose,
                onSave: _saving ? null : _save,
                saving: _saving,
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 30 + MediaQuery.viewInsetsOf(context).bottom),
                  children: [
                    _LiveTicket(
                      symbol: _symbol.text.trim().isEmpty ? 'TICKER' : _symbol.text.trim().toUpperCase(),
                      date: _date,
                      pnl: signed,
                      move: move,
                      rr: rrPreview ?? (_rr.text.trim().isEmpty ? null : _rr.text.trim()),
                      fmt: fmt,
                      resultType: _resultType,
                    ),
                    const SizedBox(height: 18),
                    const SectionHeader('The setup'),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          flex: 5,
                          child: VaultField(
                            label: 'Symbol',
                            controller: _symbol,
                            hint: 'NVDA',
                            textCapitalization: TextCapitalization.characters,
                            textInputAction: TextInputAction.next,
                            maxLength: 12,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('TRADE DATE', style: context.eyebrow(size: 10)),
                              const SizedBox(height: 6),
                              Pressable(
                                onTap: _pickDate,
                                semanticLabel: 'Trade date, ${dayTitle(_date)}',
                                excludeSemantics: true,
                                child: Container(
                                  height: 50,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  decoration: BoxDecoration(
                                    color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
                                    borderRadius: BorderRadius.circular(15),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.calendar_today_rounded, size: 15, color: p.muted),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          shortDate(_date),
                                          style: context.sans(size: 14, weight: FontWeight.w700),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const SectionHeader('Execution & levels', subtitle: 'Long only · the highest target is the exit'),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: VaultField(
                            label: 'Entry price',
                            controller: _entry,
                            hint: '0.00',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: VaultField(
                            label: 'Stop loss',
                            controller: _stop,
                            hint: 'Optional',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            textInputAction: TextInputAction.next,
                            helper: stop != null && entry != null && stop >= entry ? 'Must be below entry' : null,
                            errorText: stop != null && entry != null && stop >= entry ? ' ' : null,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: VaultField(
                            label: 'Shares',
                            controller: _shares,
                            hint: '0',
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: VaultField(
                            label: 'Filled %',
                            controller: _percent,
                            hint: '0–100',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            suffixText: '%',
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: Text('TAKE-PROFIT LADDER', style: context.eyebrow(size: 10))),
                        Pressable(
                          onTap: () => _addTarget(),
                          semanticLabel: 'Add take-profit target',
                          excludeSemantics: true,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(10)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add_rounded, size: 15, color: p.accent),
                                const SizedBox(width: 3),
                                Text('Add target', style: context.sans(size: 11.5, weight: FontWeight.w700, color: p.accent)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_targets.isEmpty)
                      VaultField(
                        label: 'Exit price',
                        controller: _exitPrice,
                        hint: '0.00',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textInputAction: TextInputAction.next,
                        helper: 'Add a target above, or set a single exit price.',
                        onChanged: (_) => setState(() {}),
                      )
                    else
                      for (var i = 0; i < _targets.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Pressable(
                                onTap: () => _toggleFilled(i),
                                semanticLabel: 'Target ${i + 1} ${_filled.contains(i + 1) ? 'filled' : 'not filled'}',
                                excludeSemantics: true,
                                child: Container(
                                  width: 42,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: _filled.contains(i + 1) ? p.greenSoft : p.surface,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: _filled.contains(i + 1) ? p.green : p.border),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text('T${i + 1}', style: context.mono(size: 11, weight: FontWeight.w800, color: _filled.contains(i + 1) ? p.green : p.inkDim)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _targets[i].ctl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textInputAction: TextInputAction.next,
                                  style: context.mono(size: 15, weight: FontWeight.w700),
                                  cursorColor: p.accent,
                                  decoration: InputDecoration(
                                    hintText: 'Target price',
                                    prefixText: '${fmt.symbol} ',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                                    filled: true,
                                    fillColor: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: p.border)),
                                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: p.accent, width: 1.6)),
                                  ),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconBtn(icon: Icons.close_rounded, semanticLabel: 'Remove target ${i + 1}', size: 40, iconSize: 18, onTap: () => _removeTarget(i)),
                            ],
                          ),
                        ),
                    if (entry != null && exit != null && exit > 0) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.flag_outlined, size: 14, color: p.muted),
                          const SizedBox(width: 5),
                          Text(
                            'Exit ${fmt.money(exit, signed: false)} · ${move == null ? '—' : '${move >= 0 ? '+' : ''}${move.toStringAsFixed(2)}% move'}',
                            style: context.mono(size: 11, weight: FontWeight.w600, color: p.muted),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    const SectionHeader('Result'),
                    const SizedBox(height: 10),
                    SegmentedControl(
                      semanticLabel: 'Trade outcome',
                      value: _resultType,
                      options: const [
                        SegmentOption('Win', 'win'),
                        SegmentOption('Loss', 'loss'),
                        SegmentOption('Breakeven', 'breakeven'),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _resultType = value;
                          _resultTouched = true;
                          _dirty = true;
                          if (value == 'breakeven') _result.text = '';
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: VaultField(
                            label: 'Result amount',
                            controller: _result,
                            hint: _resultType == 'breakeven' ? '0.00' : '0.00',
                            enabled: _resultType != 'breakeven',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            prefixText: '${fmt.symbol} ',
                            helper: pnl != null ? 'Auto from shares: ${fmt.money(pnl)}' : 'Add shares to calculate automatically',
                            onChanged: (_) {
                              _resultTouched = true;
                              setState(() {});
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: VaultField(
                            label: 'R:R',
                            controller: _rr,
                            hint: '1:2',
                            helper: rrPreview != null ? 'Auto from stop & targets: $rrPreview' : 'Auto when stop + target are set',
                            onChanged: (_) {
                              _rrTouched = _rr.text.trim().isNotEmpty;
                              setState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const SectionHeader('Timing'),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: _TimePill(label: 'Entry time', value: _entryTime, onTap: () => _pickTime(entry: true), onClear: _entryTime == null ? null : () => setState(() { _entryTime = null; _dirty = true; }))),
                        const SizedBox(width: 10),
                        Expanded(child: _TimePill(label: 'Exit time', value: _exitTime, onTap: () => _pickTime(entry: false), onClear: _exitTime == null ? null : () => setState(() { _exitTime = null; _dirty = true; }))),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const SectionHeader('Notes', subtitle: 'What set up, what you saw, what you would repeat'),
                    const SizedBox(height: 10),
                    VaultField(
                      label: 'Trade notes',
                      controller: _notes,
                      hint: 'Thesis, execution, mistakes, lessons…',
                      maxLines: 5,
                      maxLength: 500,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 18),
                    SectionHeader(
                      'Screenshots',
                      subtitle: '${_screenshots.length} of 12 attached',
                      trailing: VaultButton(label: 'Add', icon: Icons.add_photo_alternate_outlined, size: VaultButtonSize.sm, onTap: _addScreenshots),
                    ),
                    const SizedBox(height: 10),
                    if (_screenshots.isEmpty)
                      VaultCard(
                        padding: const EdgeInsets.all(18),
                        shadow: false,
                        child: Row(
                          children: [
                            Icon(Icons.image_outlined, color: p.muted, size: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Attach chart screenshots to keep the evidence next to the ticket.',
                                style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final url in _screenshots)
                            Stack(
                              children: [
                                VaultImage(controller: widget.controller, url: url, width: 96, height: 96, radius: 14, onTap: () => openShotViewer(context, widget.controller, _screenshots, _screenshots.indexOf(url))),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: Pressable(
                                    onTap: () => setState(() {
                                      _screenshots.remove(url);
                                      _dirty = true;
                                    }),
                                    semanticLabel: 'Remove screenshot',
                                    excludeSemantics: true,
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    const SizedBox(height: 24),
                    VaultButton(
                      label: _saving ? 'Saving…' : (_isEdit ? 'Save changes' : 'Save trade'),
                      icon: Icons.check_rounded,
                      variant: VaultButtonVariant.primary,
                      expand: true,
                      busy: _saving,
                      onTap: _save,
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: Text(
                        'Closing a valid ticket keeps it as a draft.',
                        style: context.sans(size: 11.5, color: p.muted, weight: FontWeight.w500),
                      ),
                    ),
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

class _FormBar extends StatelessWidget {
  const _FormBar({required this.title, required this.onClose, required this.onSave, required this.saving});
  final String title;
  final VoidCallback onClose;
  final VoidCallback? onSave;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      height: 52,
      padding: const EdgeInsets.fromLTRB(6, 0, 10, 0),
      decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border))),
      child: Row(
        children: [
          IconBtn(icon: Icons.arrow_back_ios_new_rounded, semanticLabel: 'Close ticket', size: 38, iconSize: 16, onTap: onClose),
          const SizedBox(width: 4),
          Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 16, weight: FontWeight.w800, letterSpacing: -0.2, height: 1.1))),
          Semantics(
            button: true,
            label: saving ? 'Saving' : 'Done',
            child: Pressable(
              onTap: onSave,
              excludeSemantics: true,
              pressedScale: 0.95,
              child: Container(
                height: 36,
                constraints: const BoxConstraints(minWidth: 64),
                padding: const EdgeInsets.symmetric(horizontal: 15),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: onSave == null ? p.accent.withValues(alpha: 0.5) : p.accent, borderRadius: BorderRadius.circular(10)),
                child: saving
                    ? SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent))
                    : Text('Done', style: context.sans(size: 13, weight: FontWeight.w800, color: p.onAccent, height: 1.1)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveTicket extends StatelessWidget {
  const _LiveTicket({required this.symbol, required this.date, required this.pnl, required this.move, required this.rr, required this.fmt, required this.resultType});
  final String symbol;
  final String date;
  final double pnl;
  final double? move;
  final String? rr;
  final Fmt fmt;
  final String resultType;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final tone = pnlColor(context, pnl);
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('LIVE TICKET', style: context.eyebrow(size: 8.4, color: p.muted)),
              ),
              Text('LONG', style: context.eyebrow(size: 8.2, color: p.accent)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(symbol, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono(size: 22, weight: FontWeight.w800, color: p.ink, height: 1.05, letterSpacing: -0.4)),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(fmt.money(pnl), style: context.mono(size: 17, weight: FontWeight.w800, color: tone)),
                  const SizedBox(height: 2),
                  Text(
                    '${resultType == 'breakeven' ? 'Breakeven' : (resultType == 'win' ? 'Win' : 'Loss')} · ${shortDate(date)}',
                    style: context.sans(size: 10.8, weight: FontWeight.w500, color: p.muted),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              _LiveChip(label: 'Move', value: move == null ? '—' : '${move! >= 0 ? '+' : ''}${move!.toStringAsFixed(2)}%'),
              const SizedBox(width: 7),
              _LiveChip(label: 'Planned R:R', value: rr ?? '—'),
            ],
          ),
        ],
      ),
    );
  }
}

class _LiveChip extends StatelessWidget {
  const _LiveChip({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(color: p.isDark ? p.surfaceAlt : const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(7), border: Border.all(color: p.border)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label  ', style: context.sans(size: 10, weight: FontWeight.w500, color: p.muted)),
          Text(value, style: context.mono(size: 10.8, weight: FontWeight.w700, color: p.ink)),
        ],
      ),
    );
  }
}

class _TimePill extends StatelessWidget {
  const _TimePill({required this.label, required this.value, required this.onTap, this.onClear});
  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: context.eyebrow(size: 10)),
        const SizedBox(height: 6),
        Pressable(
          onTap: onTap,
          semanticLabel: '$label ${value ?? 'not set'}',
          excludeSemantics: true,
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.65) : p.surface,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded, size: 16, color: p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    value ?? 'Add time',
                    style: value == null ? context.sans(size: 14, color: p.faint, weight: FontWeight.w500) : context.mono(size: 14, weight: FontWeight.w700),
                  ),
                ),
                if (onClear != null)
                  Pressable(
                    onTap: onClear,
                    semanticLabel: 'Clear $label',
                    excludeSemantics: true,
                    child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 16, color: p.muted)),
                  )
                else
                  Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
