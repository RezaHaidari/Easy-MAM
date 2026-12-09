import 'package:flutter/material.dart';

import '../../app/theme.dart';

export '../../app/theme/mam_metrics.dart' show Breakpoint, MamLayout;

/// The web's window classes (`lib/device.ts`), under the names the pages already use:
/// [compact] is the web's phone layout, [medium] its tablet layout, [expanded] its desktop.
enum WindowSize {
  /// Under 768 px: the phone layout (bottom tab bar, full-screen dialogs, sheets).
  compact,

  /// 768–1279 px: the tablet layout (nav rail; library tree and filters in sheets).
  medium,

  /// 1280 px and wider: the desktop layout (docked tree, filters and preview).
  expanded;

  static WindowSize ofWidth(double width) => switch (Breakpoint.ofWidth(width)) {
    Breakpoint.phone => compact,
    Breakpoint.tablet => medium,
    Breakpoint.desktop => expanded,
  };

  static WindowSize of(BuildContext context) => ofWidth(MediaQuery.sizeOf(context).width);

  bool get isCompact => this == compact;
}

extension BreakpointContext on BuildContext {
  /// The web's layout class of this window.
  Breakpoint get breakpoint => Breakpoint.ofWidth(MediaQuery.sizeOf(this).width);
}

/// Windows narrower than this are a phone held upright: the compact rows, smaller switches and
/// short titles of the phone layout.
const narrowPhoneMax = 600.0;

/// Whether the window is phone-narrow (under [narrowPhoneMax] wide).
bool isNarrowPhone(BuildContext context) => MediaQuery.sizeOf(context).width < narrowPhoneMax;

/// Whether the main input is touch (phones, tablets) rather than a mouse: bigger targets,
/// long-press instead of right-click and hover.
bool isTouchPlatform(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.android => true,
  _ => false,
};

/// The web's `isTouchOnly()` (`(hover: none)`): no hover previews or hover-only controls.
bool isTouchOnly(BuildContext context) => isTouchPlatform(context);

extension PageGutter on BuildContext {
  /// Horizontal page padding: 12 px on phones, 16 px from 768 px up (the web's `px-3 md:px-4`).
  double get gutter => WindowSize.of(this).isCompact ? Gap.md : Gap.lg;
}
