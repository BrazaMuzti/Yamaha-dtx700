// Authentic Yamaha DTX Touch Dark Studio Theme & Dynamic Per-Tab Accent System.
//
// Palette:
//   - Main Background : #1E2025
//   - Surface / Card  : #2A2D34
//   - Control Track   : #3A3E47
//   - Primary Text    : #F2F4F8
//   - Secondary Text  : #9AA0AC
//
// Dynamic Accent per Bottom Tab:
//   0. Kit Edit     -> Cyan         (#00E5FF)
//   1. Trigger Edit -> Yellow/Amber (#FFB300)
//   2. Mixer        -> Purple       (#B388FF)
//   3. Details      -> Lime Green   (#9CE800)

import 'package:flutter/material.dart';

class DtxTouchColors {
  const DtxTouchColors._();

  static const Color bg = Color(0xFF1E2025);
  static const Color surface = Color(0xFF2A2D34);
  static const Color surfaceElevated = Color(0xFF32363F);
  static const Color track = Color(0xFF3A3E47);
  static const Color border = Color(0xFF454A56);
  static const Color textPrimary = Color(0xFFF2F4F8);
  static const Color textSecondary = Color(0xFF9AA0AC);

  // Per-tab dynamic accent colors
  static const Color accentKitEdit = Color(0xFF00E5FF);
  static const Color accentTriggerEdit = Color(0xFFFFB300);
  static const Color accentMixer = Color(0xFFB388FF);
  static const Color accentDetails = Color(0xFF9CE800);

  // 5-band Parametric EQ band colors (Low -> High)
  static const Color eqLow = Color(0xFFFFB300);      // Yellow
  static const Color eqLowMid = Color(0xFF9CE800);   // Lime Green
  static const Color eqMid = Color(0xFF00E5FF);      // Cyan
  static const Color eqHighMid = Color(0xFFB388FF);  // Purple
  static const Color eqHigh = Color(0xFFFF5C8D);     // Pink / Magenta

  static const Color connectedGreen = Color(0xFF22E58B);

  static Color accentForTab(int tabIndex) {
    return switch (tabIndex) {
      0 => accentKitEdit,
      1 => accentTriggerEdit,
      2 => accentMixer,
      _ => accentDetails,
    };
  }
}

/// Build a cohesive Yamaha DTX Touch Material 3 dark theme driven by [accent].
ThemeData buildDtxTouchTheme(Color accent) {
  final scheme = ColorScheme.dark(
    primary: accent,
    onPrimary: const Color(0xFF0B1014),
    primaryContainer: accent.withValues(alpha: 0.22),
    onPrimaryContainer: DtxTouchColors.textPrimary,
    secondary: accent,
    onSecondary: const Color(0xFF0B1014),
    secondaryContainer: accent.withValues(alpha: 0.18),
    onSecondaryContainer: DtxTouchColors.textPrimary,
    tertiary: DtxTouchColors.accentMixer,
    onTertiary: const Color(0xFF0B1014),
    tertiaryContainer: DtxTouchColors.surfaceElevated,
    onTertiaryContainer: DtxTouchColors.textPrimary,
    surface: DtxTouchColors.bg,
    onSurface: DtxTouchColors.textPrimary,
    onSurfaceVariant: DtxTouchColors.textSecondary,
    surfaceContainerLowest: const Color(0xFF17191D),
    surfaceContainerLow: const Color(0xFF23262C),
    surfaceContainer: DtxTouchColors.surface,
    surfaceContainerHigh: DtxTouchColors.surfaceElevated,
    surfaceContainerHighest: DtxTouchColors.track,
    outline: DtxTouchColors.border,
    outlineVariant: DtxTouchColors.border,
    error: const Color(0xFFFF5A5F),
    onError: Colors.white,
    errorContainer: const Color(0xFF541F24),
    onErrorContainer: const Color(0xFFFFDADA),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: DtxTouchColors.bg,
    cardColor: DtxTouchColors.surface,
    dividerColor: DtxTouchColors.border.withValues(alpha: 0.5),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF191B20),
      foregroundColor: DtxTouchColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: DtxTouchColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: DtxTouchColors.border.withValues(alpha: 0.55)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: DtxTouchColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: DtxTouchColors.border.withValues(alpha: 0.65)),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: DtxTouchColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent,
      inactiveTrackColor: DtxTouchColors.track,
      thumbColor: accent,
      overlayColor: accent.withValues(alpha: 0.16),
      trackHeight: 4,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return const Color(0xFF121418);
        return DtxTouchColors.textSecondary;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return accent;
        return DtxTouchColors.track;
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: DtxTouchColors.surfaceElevated,
      selectedColor: accent.withValues(alpha: 0.24),
      side: BorderSide(color: DtxTouchColors.border.withValues(alpha: 0.6)),
      labelStyle: const TextStyle(color: DtxTouchColors.textPrimary, fontSize: 12),
      secondaryLabelStyle: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return accent.withValues(alpha: 0.22);
          }
          return DtxTouchColors.surface;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return DtxTouchColors.textSecondary;
        }),
        side: WidgetStateProperty.all(
          BorderSide(color: DtxTouchColors.border.withValues(alpha: 0.7)),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: DtxTouchColors.bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: DtxTouchColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: DtxTouchColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: accent, width: 1.6),
      ),
      labelStyle: const TextStyle(color: DtxTouchColors.textSecondary),
    ),
    textTheme: ThemeData.dark().textTheme.apply(
          bodyColor: DtxTouchColors.textPrimary,
          displayColor: DtxTouchColors.textPrimary,
        ),
  );
}

/// Classify a Yamaha DTX700 Preset Kit (001–050) into DTX Touch Kit Selection categories.
String classifyPresetKitCategory(int kitNumber, String name) {
  final n = name.toLowerCase();
  if (n.contains('elec') ||
      n.contains('digi') ||
      n.contains('techno') ||
      n.contains('beat box') ||
      n.contains('hip hop') ||
      n.contains('retro') ||
      n.contains('legend rx') ||
      n.contains('mg kit') ||
      n.contains('r&b')) {
    return 'Electronic';
  }
  if (n.contains('perc') ||
      n.contains('cuban') ||
      n.contains('brazil') ||
      n.contains('africa') ||
      n.contains('arabic') ||
      n.contains('indian') ||
      n.contains('china') ||
      n.contains('japan') ||
      n.contains('orchestra') ||
      n.contains('drum corps')) {
    return 'Percussion';
  }
  if (n.contains('wah') ||
      n.contains('scratch') ||
      n.contains('flange') ||
      n.contains('gate') ||
      n.contains('vocal') ||
      n.contains('bass line') ||
      n.contains('lead') ||
      n.contains('zone') ||
      n.contains('hexagon')) {
    return 'Hybrid';
  }
  return 'Acoustic';
}
