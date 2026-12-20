// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'ui.dart';

/// One quiet metric for a hairline stat strip.
class StatItem {
  const StatItem(this.label, this.value, {this.tone, this.sub});
  final String label;
  final String value;
  final Color? tone;
  final String? sub;
}

/// Quiet 4-column stat strip from the reference pages: a single top hairline,
/// Title Case labels and mono values with no vertical rules.
class StatStrip extends StatelessWidget {
  const StatStrip({super.key, required this.items, this.dividerTop = true, this.dividerBottom = false, this.padding = const EdgeInsets.only(top: 14, bottom: 10)});

  final List<StatItem> items;
  final bool dividerTop;
  final bool dividerBottom;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: dividerTop ? BorderSide(color: p.border) : BorderSide.none,
          bottom: dividerBottom ? BorderSide(color: p.border) : BorderSide.none,
        ),
      ),
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      items[i].label,
                      maxLines: 1,
                      style: context.sans(size: 11, weight: FontWeight.w500, color: p.muted, height: 1.25),
                    ),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      items[i].value,
                      maxLines: 1,
                      style: context.mono(size: 15, weight: FontWeight.w700, color: items[i].tone ?? p.ink, letterSpacing: -0.3, height: 1.15),
                    ),
                  ),
                  if (items[i].sub != null) ...[
                    const SizedBox(height: 2),
                    Text(items[i].sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10, weight: FontWeight.w500, color: p.faint)),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One cell for [FactGrid].
class FactItem {
  const FactItem(this.label, this.value, {this.tone, this.sub});
  final String label;
  final String value;
  final Color? tone;
  final String? sub;
}

/// Rounded fact card (2 columns by default) from the reference pages: a 1px
/// hairline grid inside a bordered surface, Title Case labels.
class FactGrid extends StatelessWidget {
  const FactGrid({super.key, required this.items, this.columns = 2});

  final List<FactItem> items;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final rows = <List<FactItem>>[];
    for (var i = 0; i < items.length; i += columns) {
      rows.add(items.sublist(i, i + columns > items.length ? items.length : i + columns));
    }
    // The outer border is painted by the decoration, not by a clipped 1px
    // background ring, so the side and top lines stay visible after clipping.
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: [
          for (var r = 0; r < rows.length; r++)
            Container(
              decoration: r == 0 ? null : BoxDecoration(border: Border(top: BorderSide(color: p.border))),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < rows[r].length; c++) ...[
                      if (c > 0) Container(width: 1, color: p.border),
                      Expanded(child: _FactCell(item: rows[r][c])),
                    ],
                    for (var fill = rows[r].length; fill < columns; fill++) ...[
                      Container(width: 1, color: p.border),
                      Expanded(child: const SizedBox.shrink()),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FactCell extends StatelessWidget {
  const _FactCell({required this.item});
  final FactItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.sans(size: 10.5, weight: FontWeight.w500, color: p.muted, height: 1.25),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(item.value, style: context.mono(size: 15, weight: FontWeight.w700, color: item.tone ?? p.ink, letterSpacing: -0.3, height: 1.2)),
          ),
          if (item.sub != null) ...[
            const SizedBox(height: 3),
            Text(item.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: 10, weight: FontWeight.w500, color: p.faint)),
          ],
        ],
      ),
    );
  }
}

/// Centered empty or prompt state with a soft glyph tile.
class EmptyBlock extends StatelessWidget {
  const EmptyBlock({super.key, required this.icon, required this.title, required this.body, this.actions = const [], this.topPadding = 34});

  final IconData icon;
  final String title;
  final String body;
  final List<Widget> actions;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, topPadding, 18, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.border)),
            alignment: Alignment.center,
            child: Icon(icon, size: 23, color: p.accent),
          ),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: context.sans(size: 16, weight: FontWeight.w800, letterSpacing: -0.2)),
          const SizedBox(height: 6),
          Text(body, textAlign: TextAlign.center, style: context.sans(size: 12.5, weight: FontWeight.w500, color: p.muted, height: 1.5)),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}

/// Rounded checkbox glyph shared by the Playbook checklist and watch triggers.
class CheckGlyph extends StatelessWidget {
  const CheckGlyph({super.key, required this.done, this.size = 20});
  final bool done;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: done ? p.green : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: done ? p.green : p.borderStrong, width: 1.5),
      ),
      alignment: Alignment.center,
      child: done ? Icon(Icons.check_rounded, size: size * 0.68, color: p.isDark ? const Color(0xFF04121A) : Colors.white) : null,
    );
  }
}

/// Tiny colored tag used by analysis edge notes.
class ToneTag extends StatelessWidget {
  const ToneTag({super.key, required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6), border: Border.all(color: color.withValues(alpha: 0.3))),
      child: Text(label.toUpperCase(), style: context.sans(size: 8.6, weight: FontWeight.w800, color: color, letterSpacing: 0.7, height: 1.1)),
    );
  }
}

/// Dashed outline for empty slots, future days and add-chart placeholders.
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child, this.radius = 12, this.color, this.dash = 5, this.gap = 4, this.strokeWidth = 1.2, this.onTap, this.semanticLabel});

  final Widget child;
  final double radius;
  final Color? color;
  final double dash;
  final double gap;
  final double strokeWidth;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final borderColor = color ?? p.borderStrong;
    final box = CustomPaint(
      foregroundPainter: _DashedRRectPainter(radius: radius, color: borderColor, dash: dash, gap: gap, strokeWidth: strokeWidth),
      child: child,
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap, semanticLabel: semanticLabel, excludeSemantics: semanticLabel != null, pressedScale: 0.98, child: box);
  }
}

class _DashedRRectPainter extends CustomPainter {
  _DashedRRectPainter({required this.radius, required this.color, required this.dash, required this.gap, required this.strokeWidth});
  final double radius, dash, gap, strokeWidth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter old) =>
      old.radius != radius || old.color != color || old.dash != dash || old.gap != gap || old.strokeWidth != strokeWidth;
}

/// Small accent text action used inside headers ("Reset", "Expand all", "Add chart").
class TextAction extends StatelessWidget {
  const TextAction({super.key, required this.label, this.onTap, this.icon, this.enabled = true});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final color = enabled ? p.accent : p.faint;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 4)],
          Text(label, style: context.sans(size: 11.5, weight: FontWeight.w700, color: color, height: 1.1)),
        ],
      ),
    );
    return Pressable(onTap: enabled ? onTap : null, semanticLabel: label, excludeSemantics: true, pressedScale: 0.96, child: row);
  }
}

/// Rounded pill button used on heroes ("Report", "+ Log", "Done").
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, this.onTap, this.icon, this.primary = false, this.soft = false, this.height = 38, this.fontSize = 12.5, this.padding = 13});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool primary;
  final bool soft;
  final double height;
  final double fontSize;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final bg = primary ? p.accent : (soft ? p.surfaceAlt.withValues(alpha: p.isDark ? 0.85 : 1) : p.surface);
    final fg = primary ? p.onAccent : p.ink;
    final border = primary ? p.accent : (soft ? Colors.transparent : p.borderStrong);
    final box = Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: padding),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(height / 2), border: Border.all(color: border)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: fontSize + 2.5, color: fg), const SizedBox(width: 5)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.sans(size: fontSize, weight: FontWeight.w700, color: fg, height: 1.1))),
        ],
      ),
    );
    return Pressable(onTap: onTap, semanticLabel: label, excludeSemantics: true, pressedScale: 0.96, child: box);
  }
}

/// Card with the reference hairline surface (radius 16).
class LedgerCard extends StatelessWidget {
  const LedgerCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.radius = 16, this.color});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    final box = Container(
      decoration: BoxDecoration(color: color ?? p.surface, borderRadius: BorderRadius.circular(radius), border: Border.all(color: p.border)),
      padding: padding,
      child: child,
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap, pressedScale: 0.985, child: box);
  }
}
