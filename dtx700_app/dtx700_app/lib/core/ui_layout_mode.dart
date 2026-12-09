// Persistent UI Layout Mode for Phones, Small/Large Tablets, and Desktops.
//
// Modes:
//   - `UiLayoutMode.auto`       : Automatically selects Compact on phones /
//                                 small tablets (`shortestSide < 600` or narrow
//                                 windows) and Studio Wide on large tablets
//                                 (10–13") & desktop displays.
//   - `UiLayoutMode.compact`    : Forces ultra-compact layout (3-row mixer grid,
//                                 merged single-row headers, Hold-to-Drag EQ).
//   - `UiLayoutMode.studioWide` : Forces spacious Studio Wide layout for large
//                                 tablets (10–13") and desktop monitors.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum UiLayoutMode {
  auto('auto'),
  compact('compact'),
  studioWide('studioWide');

  const UiLayoutMode(this.storageKey);
  final String storageKey;

  static UiLayoutMode fromStorageKey(String? raw) {
    return switch (raw) {
      'compact' => UiLayoutMode.compact,
      'studioWide' => UiLayoutMode.studioWide,
      _ => UiLayoutMode.auto,
    };
  }
}

class UiLayoutConfig {
  UiLayoutConfig._();

  static const String prefsKey = 'dtx700_ui_layout_mode';

  static final ValueNotifier<UiLayoutMode> mode =
      ValueNotifier<UiLayoutMode>(UiLayoutMode.auto);

  /// Loads the persisted [UiLayoutMode] from `SharedPreferences` without
  /// throwing if platform channels are unavailable (e.g., headless tests).
  static Future<UiLayoutMode> loadFromPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = UiLayoutMode.fromStorageKey(prefs.getString(prefsKey));
      if (mode.value != saved) {
        mode.value = saved;
      }
      return saved;
    } catch (_) {
      return mode.value;
    }
  }

  /// Updates the active [UiLayoutMode] immediately and persists it to
  /// `SharedPreferences`.
  static Future<void> setMode(UiLayoutMode next, {bool persist = true}) async {
    if (mode.value != next) {
      mode.value = next;
    }
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, next.storageKey);
    } catch (_) {
      // Ignore persistence errors in sandboxed/test environments.
    }
  }

  /// Returns `true` when the ultra-compact layout (merged headers, 3-row
  /// portrait mixer, compact touch pads) should be active.
  static bool isCompactLayout(BuildContext context, {Size? sizeOverride}) {
    switch (mode.value) {
      case UiLayoutMode.compact:
        return true;
      case UiLayoutMode.studioWide:
        return false;
      case UiLayoutMode.auto:
        final sz = sizeOverride ?? MediaQuery.sizeOf(context);
        final isSmallAndroid =
            !kIsWeb && Platform.isAndroid && sz.shortestSide < 600;
        return isSmallAndroid || sz.width < 960 || sz.height < 560;
    }
  }

  /// Returns `true` when the spacious Studio Wide layout should be active.
  static bool isStudioWide(BuildContext context, {Size? sizeOverride}) =>
      !isCompactLayout(context, sizeOverride: sizeOverride);

  /// Compact Portrait mode (e.g., phone portrait or forced Compact in portrait).
  static bool isCompactPortrait(BuildContext context, {Size? sizeOverride}) {
    final sz = sizeOverride ?? MediaQuery.sizeOf(context);
    return isCompactLayout(context, sizeOverride: sz) && sz.height >= sz.width;
  }

  /// Compact Landscape mode (e.g., phone landscape or forced Compact in landscape).
  static bool isCompactLandscape(BuildContext context, {Size? sizeOverride}) {
    final sz = sizeOverride ?? MediaQuery.sizeOf(context);
    return isCompactLayout(context, sizeOverride: sz) && sz.width > sz.height;
  }

  /// Whether the 5-Band Master/Phones EQ graph should require Tap & Hold
  /// (Hold-to-Drag) before dragging frequency/gain nodes.
  static bool useTouchHoldEq(BuildContext context) {
    switch (mode.value) {
      case UiLayoutMode.compact:
        return true;
      case UiLayoutMode.studioWide:
        return false;
      case UiLayoutMode.auto:
        return !kIsWeb && Platform.isAndroid;
    }
  }
}
