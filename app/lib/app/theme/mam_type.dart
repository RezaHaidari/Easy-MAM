import 'package:flutter/material.dart';

import 'mam_colors.dart';
import 'mam_metrics.dart';

/// Type scale of the v4 Apple design: San Francisco on Apple platforms (Inter elsewhere),
/// 13-pt body text from 768 px up and the larger iOS sizes in phone layout (as the web).
abstract final class MamType {
  /// The bundled font used where the system font is not San Francisco.
  static const fallbackFamily = 'Inter';

  /// San Francisco (the engine maps this name to the system font on iOS and macOS), or Inter.
  static String get family => isApplePlatform ? 'CupertinoSystemText' : fallbackFamily;

  static const monoFamily = 'Menlo';
  static const monoFallback = ['SF Mono', 'JetBrains Mono', 'Consolas', 'DejaVu Sans Mono', 'monospace'];

  // Sizes: 2xs, xs, sm, base, md, lg, xl, 2xl.
  static double get xs2 => 10;
  static double get xs => usesDesktopSizes ? 11 : 12;
  static double get sm => usesDesktopSizes ? 12 : 14;
  static double get base => usesDesktopSizes ? 13 : 15;
  static double get md => usesDesktopSizes ? 13 : 16;
  static double get lg => usesDesktopSizes ? 15 : 17;
  static double get xl => usesDesktopSizes ? 20 : 22;
  static double get xxl => usesDesktopSizes ? 26 : 28;

  /// Timecodes, IDs, counts, sizes: monospaced with tabular figures.
  static TextStyle mono({double? size, Color? color, FontWeight? weight}) => TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: size ?? xs,
    color: color,
    fontWeight: weight,
    letterSpacing: -0.1,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// Section labels: the macOS sidebar heading style (11 pt, semibold, faint, title case).
  static TextStyle label(BuildContext context) =>
      TextStyle(fontSize: xs, fontWeight: FontWeight.w600, color: context.mam.fgFaint, letterSpacing: 0);

  /// The Material text theme rebuilt on this scale (keeping the platform's font family).
  static TextTheme textTheme(TextTheme src, MamColors c) {
    TextStyle? s(TextStyle? style, double size, FontWeight weight, {double height = 1.35, double spacing = 0}) =>
        style?.copyWith(fontSize: size, fontWeight: weight, height: height, letterSpacing: spacing, color: c.fg);
    return src.copyWith(
      headlineLarge: s(src.headlineLarge, xxl + 8, FontWeight.w700, height: 1.2, spacing: -0.4),
      headlineMedium: s(src.headlineMedium, xxl + 4, FontWeight.w700, height: 1.2, spacing: -0.3),
      headlineSmall: s(src.headlineSmall, xxl, FontWeight.w600, height: 1.25, spacing: -0.3),
      titleLarge: s(src.titleLarge, xl, FontWeight.w600, height: 1.3, spacing: -0.2),
      titleMedium: s(src.titleMedium, lg, FontWeight.w600),
      titleSmall: s(src.titleSmall, md, FontWeight.w600),
      bodyLarge: s(src.bodyLarge, lg, FontWeight.w400),
      bodyMedium: s(src.bodyMedium, base, FontWeight.w400),
      bodySmall: s(src.bodySmall, sm, FontWeight.w400)?.copyWith(color: c.fgMuted),
      labelLarge: s(src.labelLarge, base, FontWeight.w500),
      labelMedium: s(src.labelMedium, sm, FontWeight.w500),
      labelSmall: s(src.labelSmall, xs, FontWeight.w500),
    );
  }
}
