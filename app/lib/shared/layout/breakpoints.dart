import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Window size classes (Material 3): the same layout rules on phones, tablets and desktops.
enum WindowSize {
  /// Under 600 dp: phones in portrait.
  compact,

  /// 600–1023 dp: phones in landscape, tablets in portrait, Split View.
  medium,

  /// 1024 dp and wider: tablets in landscape and desktops.
  expanded;

  static WindowSize ofWidth(double width) => width < 600
      ? compact
      : width < 1024
      ? medium
      : expanded;

  static WindowSize of(BuildContext context) => ofWidth(MediaQuery.sizeOf(context).width);

  bool get isCompact => this == compact;
}

/// Whether the main input is touch (phones, tablets) rather than a mouse: bigger targets,
/// long-press instead of right-click and hover.
bool isTouchPlatform(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.android => true,
  _ => false,
};

extension PageGutter on BuildContext {
  /// Horizontal page padding: tighter on phones, where every point of width counts.
  double get gutter => WindowSize.of(this).isCompact ? Gap.lg : Gap.xl;
}
