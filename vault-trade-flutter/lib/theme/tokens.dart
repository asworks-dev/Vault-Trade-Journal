// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';

@immutable
class HeatColors {
  const HeatColors({
    required this.empty,
    required this.win,
    required this.loss,
    required this.even,
  });

  final Color empty;
  final List<Color> win;
  final List<Color> loss;
  final List<Color> even;

  Color winAt(int level) => win[level.clamp(0, win.length - 1)];
  Color lossAt(int level) => loss[level.clamp(0, loss.length - 1)];
  Color evenAt(int level) => even[level.clamp(0, even.length - 1)];
}

/// Obsidian dark and daylight light: neutral near-black glass in dark with the
/// brand cyan accent, clean white with cobalt blue in light. Light values
/// mirror the desktop app's CSS variables so both apps read as one product.
@immutable
class VaultPalette extends ThemeExtension<VaultPalette> {
  const VaultPalette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.ink,
    required this.inkDim,
    required this.muted,
    required this.faint,
    required this.border,
    required this.borderStrong,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.gold,
    required this.goldSoft,
    required this.green,
    required this.greenSoft,
    required this.red,
    required this.redSoft,
    required this.heat,
    required this.shadow,
  });

  final Brightness brightness;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color ink;
  final Color inkDim;
  final Color muted;
  final Color faint;
  final Color border;
  final Color borderStrong;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color gold;
  final Color goldSoft;
  final Color green;
  final Color greenSoft;
  final Color red;
  final Color redSoft;
  final HeatColors heat;
  final Color shadow;

  bool get isDark => brightness == Brightness.dark;

  static const VaultPalette light = VaultPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF8FAFC),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF1F5F9),
    ink: Color(0xFF0F172A),
    inkDim: Color(0xFF334155),
    muted: Color(0xFF5A697E),
    faint: Color(0xFF607084),
    border: Color(0xFFE2E8F0),
    borderStrong: Color(0xFFCBD5E1),
    accent: Color(0xFF1D4ED8),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0x1F1D4ED8),
    gold: Color(0xFFB45309),
    goldSoft: Color(0x1FB45309),
    green: Color(0xFF047857),
    greenSoft: Color(0x17059669),
    red: Color(0xFFDC2626),
    redSoft: Color(0x14DC2626),
    shadow: Color(0x1415172A),
    heat: HeatColors(
      empty: Color(0xFFE6ECF4),
      win: [Color(0xFFD1FAE5), Color(0xFFA7F3D0), Color(0xFF34D399), Color(0xFF047857)],
      loss: [Color(0xFFFEE2E2), Color(0xFFFCA5A5), Color(0xFFF87171), Color(0xFFDC2626)],
      even: [Color(0xFFFEF3C7), Color(0xFFFCD34D), Color(0xFFF59E0B), Color(0xFFB45309)],
    ),
  );

  /// Neutral obsidian: glass-black background, charcoal panels, bone-white ink
  /// and the brand cyan accent. No blue-slate tint in the surfaces.
  static const VaultPalette dark = VaultPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF09090B),
    surface: Color(0xFF121215),
    surfaceAlt: Color(0xFF1C1C21),
    ink: Color(0xFFFAFAFA),
    inkDim: Color(0xFFD4D4D8),
    muted: Color(0xFF9B9BA6),
    faint: Color(0xFF676773),
    border: Color(0x14FFFFFF),
    borderStrong: Color(0x29FFFFFF),
    accent: Color(0xFF00F0FF),
    onAccent: Color(0xFF04121A),
    accentSoft: Color(0x1F00F0FF),
    gold: Color(0xFFF59E0B),
    goldSoft: Color(0x1FF59E0B),
    green: Color(0xFF10B981),
    greenSoft: Color(0x2410B981),
    red: Color(0xFFF05252),
    redSoft: Color(0x1FF05252),
    shadow: Color(0xB3000000),
    heat: HeatColors(
      empty: Color(0xFF1E1E25),
      win: [Color(0xFF0D3326), Color(0xFF0F543D), Color(0xFF0E835C), Color(0xFF10B981)],
      loss: [Color(0xFF3B1A1D), Color(0xFF642428), Color(0xFFA63235), Color(0xFFF05252)],
      even: [Color(0xFF3A2A12), Color(0xFF634517), Color(0xFF9F6D1B), Color(0xFFF59E0B)],
    ),
  );

  static VaultPalette of(bool dark) => dark ? VaultPalette.dark : VaultPalette.light;

  @override
  VaultPalette copyWith({Brightness? brightness}) => this;

  @override
  VaultPalette lerp(ThemeExtension<VaultPalette>? other, double t) {
    if (other is! VaultPalette) return this;
    return t < 0.5 ? this : other;
  }
}

ThemeData buildVaultTheme(VaultPalette p) {
  final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: p.brightness).copyWith(
    primary: p.accent,
    onPrimary: p.onAccent,
    surface: p.surface,
    onSurface: p.ink,
    surfaceContainerHighest: p.surfaceAlt,
    error: p.red,
    outline: p.borderStrong,
    outlineVariant: p.border,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    dividerColor: p.border,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    extensions: [p],
    fontFamily: 'Manrope',
    textTheme: ThemeData(brightness: p.brightness).textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.28),
      selectionHandleColor: p.accent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      modalBackgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      hintStyle: TextStyle(color: p.faint, fontSize: 15),
      labelStyle: TextStyle(color: p.muted, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.borderStrong)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.borderStrong)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.accent, width: 1.5)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.red)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.red, width: 1.5)),
    ),
  );
}

extension VaultThemeX on BuildContext {
  VaultPalette get vp => Theme.of(this).extension<VaultPalette>() ?? VaultPalette.light;

  /// Tight, sharp sans heading that mirrors the desktop page titles.
  TextStyle display({
    double size = 34,
    Color? color,
    double? height = 1.1,
    double? letterSpacing,
  }) =>
      TextStyle(
        fontFamily: 'Manrope',
        fontSize: size * 0.86,
        color: color ?? vp.ink,
        height: height,
        letterSpacing: letterSpacing ?? -(size * 0.02),
        fontWeight: FontWeight.w700,
        decoration: TextDecoration.none,
      );

  TextStyle sans({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? letterSpacing,
    double? height = 1.35,
  }) =>
      TextStyle(
        fontFamily: 'Manrope',
        fontSize: size,
        fontWeight: weight,
        color: color ?? vp.ink,
        letterSpacing: letterSpacing,
        height: height,
        // Never inherit Flutter's fallback decoration (yellow double underline)
        // when a text sits above the Navigator without a Material ancestor.
        decoration: TextDecoration.none,
      );

  TextStyle mono({
    double size = 13,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double? letterSpacing = -0.1,
    double? height = 1.2,
  }) =>
      TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: size,
        fontWeight: weight,
        color: color ?? vp.ink,
        letterSpacing: letterSpacing,
        height: height,
        fontFeatures: const [FontFeature.tabularFigures()],
        decoration: TextDecoration.none,
      );

  /// Uppercase tracked micro-label.
  TextStyle eyebrow({Color? color, double size = 9.5}) => sans(
        size: size,
        weight: FontWeight.w700,
        color: color ?? vp.muted,
        letterSpacing: size * 0.12,
        height: 1.25,
      );

  bool get reduceMotion => MediaQuery.maybeOf(this)?.disableAnimations ?? false;
}

double moneyTone(double value) => value > 0.004 ? 1 : (value < -0.004 ? -1 : 0);

/// Color-coded rulebook tones from the Playbook design package.
Color playbookRuleTone(VaultPalette p, String key) {
  if (p.isDark) {
    return switch (key) {
      'entry' => const Color(0xFF10B981),
      'exit' => const Color(0xFF60A5FA),
      'risk' => const Color(0xFFF05252),
      'manage' => const Color(0xFFA78BFA),
      'nogo' => const Color(0xFFF59E0B),
      'mind' => const Color(0xFF2DD4BF),
      _ => const Color(0xFF94A3B8),
    };
  }
  return switch (key) {
    'entry' => const Color(0xFF047857),
    'exit' => const Color(0xFF1D4ED8),
    'risk' => const Color(0xFFDC2626),
    'manage' => const Color(0xFF7C3AED),
    'nogo' => const Color(0xFFB45309),
    'mind' => const Color(0xFF0F766E),
    _ => const Color(0xFF475569),
  };
}

Color toneColor(VaultPalette p, double value) {
  if (value > 0.004) return p.green;
  if (value < -0.004) return p.red;
  return p.muted;
}
