// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../theme/tokens.dart';

/// Tactile tap target: scales to 0.97 and eases back in 120 ms. Falls back to
/// an instant state when the system asks for reduced motion.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.semanticHint,
    this.button = true,
    this.pressedScale = 0.97,
    this.excludeSemantics = false,
    this.selected,
    this.haptic = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final String? semanticHint;
  final bool button;
  final double pressedScale;
  final bool excludeSemantics;
  final bool? selected;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value && mounted) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final reduce = context.reduceMotion;
    Widget child = AnimatedScale(
      scale: _down && !reduce ? widget.pressedScale : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
      child: widget.child,
    );
    child = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      child: child,
    );
    if (widget.semanticLabel != null) {
      return Semantics(
        container: true,
        button: widget.button && enabled,
        enabled: enabled,
        selected: widget.selected,
        label: widget.semanticLabel,
        hint: widget.semanticHint,
        onTap: enabled ? widget.onTap : null,
        onLongPress: enabled ? widget.onLongPress : null,
        // The label describes the control, so the visual children stay quiet.
        child: ExcludeSemantics(child: child),
      );
    }
    if (widget.excludeSemantics) return ExcludeSemantics(child: child);
    if (!widget.button) return child;
    return Semantics(button: true, enabled: enabled, container: true, child: child);
  }
}

enum VaultButtonVariant { primary, secondary, ghost, danger }

enum VaultButtonSize { md, sm, xs }

class VaultButton extends StatelessWidget {
  const VaultButton({
    super.key,
    required this.label,
    this.onTap,
    this.variant = VaultButtonVariant.secondary,
    this.size = VaultButtonSize.md,
    this.icon,
    this.busy = false,
    this.expand = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onTap;
  final VaultButtonVariant variant;
  final VaultButtonSize size;
  final IconData? icon;
  final bool busy;
  final bool expand;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final height = switch (size) { VaultButtonSize.md => 46.0, VaultButtonSize.sm => 38.0, VaultButtonSize.xs => 32.0 };
    final hPad = switch (size) { VaultButtonSize.md => 18.0, VaultButtonSize.sm => 13.0, VaultButtonSize.xs => 10.0 };
    final fontSize = switch (size) { VaultButtonSize.md => 13.5, VaultButtonSize.sm => 12.5, VaultButtonSize.xs => 11.5 };
    final iconSize = switch (size) { VaultButtonSize.md => 17.0, VaultButtonSize.sm => 15.0, VaultButtonSize.xs => 13.0 };
    final radius = height / 2;

    Color bg;
    Color fg;
    Color border;
    switch (variant) {
      case VaultButtonVariant.primary:
        bg = p.accent;
        fg = p.onAccent;
        border = p.accent;
      case VaultButtonVariant.secondary:
        bg = p.surface;
        fg = p.ink;
        border = p.borderStrong;
      case VaultButtonVariant.ghost:
        bg = Colors.transparent;
        fg = p.inkDim;
        border = Colors.transparent;
      case VaultButtonVariant.danger:
        bg = p.isDark ? p.red.withValues(alpha: 0.12) : p.redSoft;
        fg = p.red;
        border = p.red.withValues(alpha: p.isDark ? 0.45 : 0.3);
    }

    final enabled = onTap != null && !busy;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox(width: iconSize, height: iconSize, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
        else if (icon != null)
          Icon(icon, size: iconSize, color: fg),
        if (busy || icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.sans(size: fontSize, weight: FontWeight.w700, color: fg, letterSpacing: 0),
          ),
        ),
      ],
    );

    final box = AnimatedOpacity(
      opacity: onTap == null ? 0.45 : 1,
      duration: const Duration(milliseconds: 140),
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: hPad),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: border, width: 1),
        ),
        child: Center(widthFactor: 1, child: content),
      ),
    );

    return Pressable(
      onTap: enabled ? onTap : null,
      semanticLabel: semanticLabel ?? label,
      excludeSemantics: true,
      button: true,
      child: expand ? SizedBox(width: double.infinity, child: box) : box,
    );
  }
}

class IconBtn extends StatelessWidget {
  const IconBtn({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onTap,
    this.filled = false,
    this.active = false,
    this.tone,
    this.size = 44,
    this.iconSize = 20,
    this.badge,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final bool filled;
  final bool active;
  final Color? tone;
  final double size;
  final double iconSize;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final fg = tone ?? (active ? p.accent : p.inkDim);
    final bg = active ? p.accentSoft : (filled ? p.surface : Colors.transparent);
    final border = active ? p.accent.withValues(alpha: 0.32) : (filled ? p.border : Colors.transparent);
    final visual = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: border)),
      alignment: Alignment.center,
      child: badge == null
          ? Icon(icon, size: iconSize, color: fg)
          : Badge(
              label: Text(badge!, style: context.mono(size: 8, color: p.onAccent, weight: FontWeight.w700)),
              backgroundColor: p.accent,
              smallSize: 8,
              child: Icon(icon, size: iconSize, color: fg),
            ),
    );
    return Pressable(onTap: onTap, semanticLabel: semanticLabel, excludeSemantics: true, haptic: true, child: visual);
  }
}

class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    this.fg,
    this.bg,
    this.border,
    this.mono = false,
    this.icon,
    this.fontSize = 10.5,
    this.height = 24,
    this.radius = 999,
    this.padding = 9,
  });

  final String label;
  final Color? fg;
  final Color? bg;
  final Color? border;
  final bool mono;
  final IconData? icon;
  final double fontSize;
  final double height;
  final double radius;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final color = fg ?? p.inkDim;
    final style = mono
        ? context.mono(size: fontSize, weight: FontWeight.w700, color: color, letterSpacing: 0)
        : context.sans(size: fontSize, weight: FontWeight.w700, color: color, letterSpacing: 0, height: 1.1);
    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: padding),
      decoration: BoxDecoration(
        color: bg ?? p.surfaceAlt.withValues(alpha: p.isDark ? 0.7 : 0.65),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border ?? Colors.transparent),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: fontSize + 2, color: color), const SizedBox(width: 4)],
          Text(label, style: style, maxLines: 1),
        ],
      ),
    );
  }
}

class SegmentOption {
  const SegmentOption(this.label, this.value);
  final String label;
  final String value;
}

class SegmentedControl extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.height = 44,
  });

  final List<SegmentOption> options;
  final String value;
  final ValueChanged<String> onChanged;
  final String? semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final row = Container(
      height: height - 2,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.isDark ? p.surfaceAlt.withValues(alpha: 0.85) : p.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: Pressable(
                onTap: () => onChanged(option.value),
                semanticLabel: option.label,
                excludeSemantics: true,
                pressedScale: 0.98,
                selected: option.value == value,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: option.value == value ? p.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: option.value == value
                        ? [BoxShadow(color: p.isDark ? const Color(0x66000000) : p.shadow, blurRadius: 4, offset: const Offset(0, 1))]
                        : null,
                  ),
                  child: Text(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.sans(
                      size: 12.5,
                      weight: option.value == value ? FontWeight.w700 : FontWeight.w600,
                      color: option.value == value ? p.ink : p.muted,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (semanticLabel == null) return row;
    return Semantics(label: semanticLabel, container: true, child: row);
  }
}

class VaultCard extends StatelessWidget {
  const VaultCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 16,
    this.color,
    this.borderColor,
    this.onTap,
    this.clip = false,
    this.shadow = true,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final bool clip;
  final bool shadow;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final decoration = BoxDecoration(
      color: color ?? p.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? p.border, width: 1),
      boxShadow: shadow && !p.isDark
          ? [BoxShadow(color: p.shadow, blurRadius: 12, offset: const Offset(0, 2))]
          : null,
    );
    final box = Container(
      decoration: decoration,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      padding: clip ? EdgeInsets.zero : padding,
      child: child,
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap, semanticLabel: semanticLabel, pressedScale: 0.985, child: box);
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.subtitle, this.padding = EdgeInsets.zero});

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title.toUpperCase(), style: context.eyebrow(color: p.muted, size: 9.5)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: context.sans(size: 11.5, color: p.muted, weight: FontWeight.w500)),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// The real desktop VT monogram with an optional VAULT TRADE / JOURNAL lockup.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.showWordmark = false, this.size = 30});

  final bool showWordmark;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final mark = Image.asset(
      p.isDark ? 'assets/monogram_dark.png' : 'assets/monogram_light.png',
      width: size * 1.28,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      semanticLabel: 'Vault Trade Journal logo',
    );
    if (!showWordmark) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('VAULT TRADE', style: context.sans(size: 13, weight: FontWeight.w800, letterSpacing: 1.2, height: 1.05)),
            const SizedBox(height: 2),
            Text('JOURNAL', style: context.eyebrow(size: 7.5, color: p.muted).copyWith(letterSpacing: 1.6)),
          ],
        ),
      ],
    );
  }
}

/// Quiet brand signature for page footers and wide empty areas: the monogram,
/// the app name and the maker mark on one small line.
class AppSignature extends StatelessWidget {
  const AppSignature({super.key, this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 10)});
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Padding(
      padding: padding,
      child: Semantics(
        label: '$kAppName, $kMakerMark',
        excludeSemantics: true,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 14),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                kAppName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.sans(size: 10.5, weight: FontWeight.w600, color: p.faint, letterSpacing: 0.1, height: 1.2),
              ),
            ),
            const SizedBox(width: 6),
            Text('· $kMakerMark', style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.faint, height: 1.2)),
          ],
        ),
      ),
    );
  }
}

class VaultSheet extends StatelessWidget {
  const VaultSheet({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.scrollable = true,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 20),
  });

  final String title;
  final Widget child;
  final Widget? trailing;
  final bool scrollable;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final media = MediaQuery.of(context);
    final body = Padding(padding: padding, child: child);
    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: p.borderStrong)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(width: 38, height: 4, decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(99))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
              child: Row(
                children: [
                  Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 18, weight: FontWeight.w800, letterSpacing: -0.3))),
                  ?trailing,
                  IconBtn(icon: Icons.close_rounded, semanticLabel: 'Close', onTap: () => Navigator.of(context).maybePop(), size: 38, iconSize: 19),
                ],
              ),
            ),
            Flexible(
              child: scrollable
                  ? SingleChildScrollView(padding: EdgeInsets.zero, child: body)
                  : body,
            ),
          ],
        ),
      ),
    );
  }
}

Future<T?> showVaultSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: builder(ctx),
    ),
  );
}

Future<bool> showConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final result = await showVaultSheet<bool>(
    context: context,
    builder: (ctx) => _ConfirmSheet(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return result ?? false;
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({required this.title, required this.message, required this.confirmLabel, required this.cancelLabel, required this.destructive});
  final String title, message, confirmLabel, cancelLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Semantics(
      namesRoute: true,
      container: true,
      label: '$title. $message',
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: p.borderStrong)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(99)))),
                const SizedBox(height: 18),
                Text(title, style: context.sans(size: 18, weight: FontWeight.w800, letterSpacing: -0.25, height: 1.2)),
                const SizedBox(height: 8),
                Text(message, style: context.sans(size: 13, color: p.muted, height: 1.5, weight: FontWeight.w500)),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: VaultButton(
                        label: cancelLabel,
                        variant: VaultButtonVariant.secondary,
                        expand: true,
                        onTap: () => Navigator.of(context).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: destructive
                          ? _DangerButton(label: confirmLabel, onTap: () => Navigator.of(context).pop(true))
                          : VaultButton(
                              label: confirmLabel,
                              variant: VaultButtonVariant.primary,
                              expand: true,
                              onTap: () => Navigator.of(context).pop(true),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Solid red destructive action (radius 12, height 46).
class _DangerButton extends StatelessWidget {
  const _DangerButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      excludeSemantics: true,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.red, borderRadius: BorderRadius.circular(23)),
        child: Text(label, style: context.sans(size: 13.5, weight: FontWeight.w700, color: Colors.white, height: 1.1)),
      ),
    );
  }
}

class VaultField extends StatelessWidget {
  const VaultField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.prefixText,
    this.suffixText,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.textCapitalization = TextCapitalization.none,
    this.autofocus = false,
    this.enabled = true,
    this.inputFormatters,
    this.textInputAction,
    this.onSubmitted,
    this.helper,
    this.errorText,
    this.obscure = false,
    this.style,
    this.textAlign = TextAlign.start,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final String? prefixText;
  final String? suffixText;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final TextCapitalization textCapitalization;
  final bool autofocus;
  final bool enabled;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final String? helper;
  final String? errorText;
  final bool obscure;
  final TextStyle? style;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final field = TextField(
      controller: controller,
      keyboardType: maxLines > 1 ? TextInputType.multiline : keyboardType,
      textCapitalization: textCapitalization,
      autofocus: autofocus,
      enabled: enabled,
      maxLines: maxLines,
      maxLength: maxLength,
      onChanged: onChanged,
      inputFormatters: inputFormatters,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      obscureText: obscure,
      textAlign: textAlign,
      cursorColor: p.accent,
      style: style ?? context.sans(size: 14, weight: FontWeight.w600, color: p.ink, height: 1.35),
      decoration: InputDecoration(
        hintText: hint,
        prefixText: prefixText,
        suffixText: suffixText,
        prefixStyle: context.mono(size: 13, color: p.muted),
        suffixStyle: context.sans(size: 12, weight: FontWeight.w600, color: p.muted),
        helperText: helper,
        helperMaxLines: 3,
        helperStyle: context.sans(size: 11.5, color: p.muted, weight: FontWeight.w500),
        errorText: errorText,
        errorStyle: context.sans(size: 11.5, color: p.red, weight: FontWeight.w600),
        counterText: '',
        hintStyle: context.sans(size: 14, color: p.faint, weight: FontWeight.w500),
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: maxLines > 1 ? 12 : 13),
        filled: true,
        fillColor: enabled ? p.surface : p.surfaceAlt.withValues(alpha: 0.5),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.borderStrong.withValues(alpha: p.isDark ? 0.85 : 1))),
        disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.accent, width: 1.5)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.red)),
        focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.red, width: 1.5)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label.toUpperCase(), style: context.eyebrow(size: 10.5)),
        const SizedBox(height: 6),
        field,
      ],
    );
  }
}

class VaultDropdown<T> extends StatelessWidget {
  const VaultDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T?> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label.toUpperCase(), style: context.eyebrow(size: 10.5)),
        const SizedBox(height: 6),
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.borderStrong.withValues(alpha: p.isDark ? 0.85 : 1)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isExpanded: true,
              dropdownColor: p.surface,
              borderRadius: BorderRadius.circular(12),
              icon: Icon(Icons.keyboard_arrow_down_rounded, color: p.muted, size: 19),
              style: context.sans(size: 13.5, weight: FontWeight.w600, color: p.ink),
              items: [
                for (final item in items)
                  DropdownMenuItem<T>(
                    value: item,
                    child: Row(
                      children: [
                        if (icon != null) ...[Icon(icon, size: 16, color: p.muted), const SizedBox(width: 8)],
                        Flexible(child: Text(labelOf(item), overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

/// Small labeled metric, used inside hero cards and PDFs.
class MiniStat extends StatelessWidget {
  const MiniStat({super.key, required this.label, required this.value, this.color, this.alignEnd = false});

  final String label;
  final String value;
  final Color? color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted, height: 1.2)),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: context.mono(size: 13, weight: FontWeight.w700, color: color ?? p.ink))),
      ],
    );
  }
}

Color pnlColor(BuildContext context, double value) => toneColor(context.vp, value);

/// A compact cumulative line with a soft gradient fill.
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, this.color, this.height = 54, this.fill = true, this.strokeWidth = 2});

  final List<double> values;
  final Color? color;
  final double height;
  final bool fill;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final line = color ?? p.accent;
    if (values.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Container(height: 1.5, color: p.border),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SparkPainter(values: values, color: line, fill: fill, strokeWidth: strokeWidth)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.values, required this.color, required this.fill, required this.strokeWidth});
  final List<double> values;
  final Color color;
  final bool fill;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    var min = values.reduce(math.min);
    var max = values.reduce(math.max);
    if ((max - min).abs() < 1e-9) {
      max += 1;
      min -= 1;
    }
    final span = max - min;
    final dx = size.width / (values.length - 1);
    final path = Path();
    final fillPath = Path();
    for (var i = 0; i < values.length; i++) {
      final x = dx * i;
      final y = size.height - ((values[i] - min) / span) * (size.height - strokeWidth * 2) - strokeWidth;
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();
    if (fill) {
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0.0)],
        ).createShader(Offset.zero & size);
      canvas.drawPath(fillPath, paint);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) => old.values != values || old.color != color;
}

class VaultDivider extends StatelessWidget {
  const VaultDivider({super.key, this.height = 1, this.opacity = 1});
  final double height;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(height: height, color: context.vp.border.withValues(alpha: opacity));
  }
}

/// Small square logo used on splash and empty states.
class VaultSeal extends StatelessWidget {
  const VaultSeal({super.key, this.size = 84});
  final double size;

  @override
  Widget build(BuildContext context) {
    return AppLogo(size: size);
  }
}

/// Compact list tile used on settings and sync pages.
class VaultListTile extends StatelessWidget {
  const VaultListTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.radius = 14,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final fg = danger ? p.red : p.ink;
    final row = Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: danger ? p.redSoft : p.accentSoft, borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: Icon(icon, size: 17, color: danger ? p.red : p.accent),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.sans(size: 13.5, weight: FontWeight.w700, color: fg, height: 1.25)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: context.sans(size: 11.2, color: p.muted, weight: FontWeight.w500, height: 1.3)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!] else if (onTap != null) Icon(Icons.chevron_right_rounded, color: p.faint, size: 18),
        ],
      ),
    );
    if (onTap == null) return row;
    return Pressable(onTap: onTap, semanticLabel: title, semanticHint: subtitle, excludeSemantics: true, pressedScale: 0.985, child: row);
  }
}

/// Styled pill switch that matches the ledger theme.
class VaultSwitch extends StatelessWidget {
  const VaultSwitch({super.key, required this.value, required this.onChanged, this.label});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final toggle = Pressable(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      semanticLabel: label ?? 'Toggle',
      selected: value,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        width: 44,
        height: 26,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: value ? p.accent : p.surfaceAlt,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: value ? p.accent : p.borderStrong.withValues(alpha: 0.8)),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: value ? p.onAccent : p.surface,
              shape: BoxShape.circle,
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 3, offset: Offset(0, 1))],
            ),
          ),
        ),
      ),
    );
    return toggle;
  }
}
