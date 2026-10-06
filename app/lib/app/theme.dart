import 'package:flutter/material.dart';

import '../shared/widgets/native_menu.dart';

/// Spacing scale used across the UI.
abstract final class Gap {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Colours given to search labels, in order of creation.
abstract final class LabelPalette {
  static const colors = <Color>[
    Color(0xFF6366F1), // indigo
    Color(0xFF10B981), // emerald
    Color(0xFFF59E0B), // amber
    Color(0xFFF43F5E), // rose
    Color(0xFF0EA5E9), // sky
    Color(0xFF8B5CF6), // violet
    Color(0xFF84CC16), // lime
    Color(0xFFF97316), // orange
  ];

  static Color of(int index) => colors[index % colors.length];
}

/// Colours of the script's annotation kinds (timeline lanes, badges, legends).
/// Colours of process and log states (Activity page, badges).
abstract final class StatusPalette {
  static const success = Color(0xFF10B981);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFEF4444);
}

abstract final class AnnotationPalette {
  static const scene = Color(0xFF6366F1);
  static const speech = Color(0xFF0EA5E9);
  static const tag = Color(0xFF10B981);
  static const safety = Color(0xFFF43F5E);

  static Color of(String kind) => switch (kind) {
    'scene' => scene,
    'speech' => speech,
    'tag' => tag,
    'safety' => safety,
    _ => const Color(0xFF8B5CF6), // visual
  };

  /// Index into [LabelPalette] with the same colour (for timeline lanes).
  static int paletteIndex(String kind) => switch (kind) {
    'scene' => 0,
    'speech' => 4,
    'tag' => 1,
    'safety' => 3,
    _ => 5,
  };
}

/// Minimal, neutral theme with a single accent colour.
abstract final class AppTheme {
  static const _accentLight = Color(0xFF4F46E5);
  static const _accentDark = Color(0xFF818CF8);

  static ThemeData light() => _build(
    brightness: Brightness.light,
    accent: _accentLight,
    background: const Color(0xFFF7F7F8),
    surface: Colors.white,
    surfaceHigh: const Color(0xFFF1F1F3),
    outline: const Color(0xFFE4E4E7),
    text: const Color(0xFF18181B),
    muted: const Color(0xFF71717A),
  );

  static ThemeData dark() => _build(
    brightness: Brightness.dark,
    accent: _accentDark,
    background: const Color(0xFF0E0F11),
    surface: const Color(0xFF16171A),
    surfaceHigh: const Color(0xFF1E1F23),
    outline: const Color(0xFF2A2B30),
    text: const Color(0xFFF4F4F5),
    muted: const Color(0xFFA1A1AA),
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color accent,
    required Color background,
    required Color surface,
    required Color surfaceHigh,
    required Color outline,
    required Color text,
    required Color muted,
  }) {
    final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
      primary: accent,
      surface: surface,
      surfaceContainerLowest: background,
      surfaceContainerLow: background,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHigh,
      onSurface: text,
      onSurfaceVariant: muted,
      outline: outline,
      outlineVariant: outline,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Inter', brightness: brightness);
    final textTheme = base.textTheme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: text,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: text),
          titleSmall: base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600, color: text),
          labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w500),
        );
    final radius = BorderRadius.circular(10);
    return base.copyWith(
      scaffoldBackgroundColor: background,
      textTheme: textTheme,
      popupMenuTheme: NativeMenu.theme(scheme, textTheme),
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: outline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        hintStyle: TextStyle(color: muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontFamily: 'Inter'),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
          side: BorderSide(color: outline),
          foregroundColor: text,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: radius)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: radius)),
          side: WidgetStatePropertyAll(BorderSide(color: outline)),
          visualDensity: VisualDensity.compact,
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: accent.withValues(alpha: 0.12),
        selectedIconTheme: IconThemeData(color: accent),
        unselectedIconTheme: IconThemeData(color: muted),
        selectedLabelTextStyle: TextStyle(
          color: accent,
          fontWeight: FontWeight.w600,
          fontSize: 12,
          fontFamily: 'Inter',
        ),
        unselectedLabelTextStyle: TextStyle(color: muted, fontSize: 12, fontFamily: 'Inter'),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: text.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(6)),
        textStyle: TextStyle(color: background, fontSize: 12, fontFamily: 'Inter'),
        waitDuration: const Duration(milliseconds: 400),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        // Every toast can be closed by hand (and still goes by itself: see [AppSnack]).
        showCloseIcon: true,
        shape: RoundedRectangleBorder(borderRadius: radius),
        width: 420,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent, linearTrackColor: outline),
      listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: radius), dense: true),
      scrollbarTheme: const ScrollbarThemeData(thickness: WidgetStatePropertyAll(6), radius: Radius.circular(3)),
    );
  }
}
