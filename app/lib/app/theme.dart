import 'package:flutter/material.dart';

export 'theme/app_theme.dart';
export 'theme/mam_colors.dart';
export 'theme/mam_metrics.dart';
export 'theme/mam_type.dart';

/// Spacing scale used across the UI (the web's 4-pt grid).
abstract final class Gap {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Colours given to search labels, in order of creation: the Apple system colours, which
/// read on light and dark backgrounds alike.
abstract final class LabelPalette {
  static const colors = <Color>[
    Color(0xFF0A84FF), // blue
    Color(0xFF30D158), // green
    Color(0xFFFF9F0A), // orange
    Color(0xFFFF375F), // pink
    Color(0xFF40C8E0), // cyan
    Color(0xFFBF5AF2), // purple
    Color(0xFF66D4CF), // mint
    Color(0xFFD6A96B), // brown
  ];

  static Color of(int index) => colors[index % colors.length];
}

/// Colours of process and log states (Activity page, badges). Prefer the theme's
/// `context.mam.ready` / `warn` / `danger` where a [BuildContext] is at hand.
abstract final class StatusPalette {
  static const success = Color(0xFF30D158);
  static const warning = Color(0xFFFF9F0A);
  static const error = Color(0xFFFF453A);
}

/// Colours of the script's annotation kinds (timeline lanes, badges, legends).
abstract final class AnnotationPalette {
  static const scene = Color(0xFF0A84FF);
  static const speech = Color(0xFF40C8E0);
  static const tag = Color(0xFF30D158);
  static const safety = Color(0xFFFF375F);
  static const visual = Color(0xFFBF5AF2);

  static Color of(String kind) => switch (kind) {
    'scene' => scene,
    'speech' => speech,
    'tag' => tag,
    'safety' => safety,
    _ => visual,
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
