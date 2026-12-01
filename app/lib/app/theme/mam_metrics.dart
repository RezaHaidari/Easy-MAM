import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Whether the app is drawn for a mouse and keyboard (macOS, Windows, Linux) rather than
/// touch (iOS, Android): desktop density and sizes, or 44-pt touch targets.
bool get isDesktopPlatform => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

/// Whether the system font is San Francisco (Apple platforms).
bool get isApplePlatform => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => true,
  _ => false,
};

/// The web's layout classes by window width (`lib/device.ts`): phone under 768 px, tablet
/// 768–1279 px, desktop from 1280 px.
enum Breakpoint {
  phone,
  tablet,
  desktop;

  static const phoneMax = 768.0;
  static const tabletMax = 1280.0;

  static Breakpoint ofWidth(double width) => width < phoneMax
      ? phone
      : width < tabletMax
      ? tablet
      : desktop;

  bool get isPhone => this == phone;
}

/// The window's layout class, kept by the app root as the window resizes.
abstract final class MamLayout {
  /// Whether the window is drawn with the web's phone rules (under 768 px wide): the iOS type
  /// scale, touch-sized controls, full-screen dialogs and the bottom tab bar.
  static bool phone = !isDesktopPlatform;

  /// The phone rules for [width] (set before the theme is built).
  static void updateFor(double width) => phone = Breakpoint.ofWidth(width).isPhone;
}

/// Desktop sizes (the web's rules from 768 px up) rather than the phone sizes.
bool get usesDesktopSizes => !MamLayout.phone;

/// Corner radii of the v4 Apple design (desktop, then phone).
abstract final class MamRadius {
  static double get button => usesDesktopSizes ? 6 : 10;
  static double get control => usesDesktopSizes ? 6 : 10;
  static double get field => usesDesktopSizes ? 8 : 10;
  static const double segment = 8;
  static const double segmentInner = 6;
  static const double tab = 6;
  static double get menu => usesDesktopSizes ? 8 : 13;
  static const double menuItem = 4;
  static const double popover = 10;
  static const double tooltip = 6;
  static double get dialog => usesDesktopSizes ? 12 : 14;
  static const double card = 10;
  static const double mediaChip = 5;
  static const double checkbox = 4;
  static const double navIcon = 7;
  static const double capsule = 999;
}

/// Heights of controls (desktop, then phone).
abstract final class MamSize {
  static double get buttonXs => usesDesktopSizes ? 22 : 30;
  static double get buttonSm => usesDesktopSizes ? 24 : 32;
  static double get buttonMd => usesDesktopSizes ? 28 : 36;
  static double get buttonLg => usesDesktopSizes ? 36 : 44;
  static double get control => usesDesktopSizes ? 24 : 36;
  static double get menuItem => usesDesktopSizes ? 24 : 40;
  static double get listRow => usesDesktopSizes ? 28 : 44;
  static const double toolbar = 52;

  /// The web's shell (`app/globals.css`): nav rail, top bar and phone tab bar.
  static const double rail = 64;
  static const double topbar = 52;
  static const double tabbar = 56;
  static const double statusStrip = 24;
  static const double paneHeader = 28;
  static const double tabStrip = 28;
  static double get iconInButton => usesDesktopSizes ? 14 : 18;
}

/// Durations of the v4 motion (all skipped when the system asks for reduced motion).
abstract final class MamMotion {
  static const fast = Duration(milliseconds: 120);
  static const card = Duration(milliseconds: 150);
  static const fade = Duration(milliseconds: 140);
  static const slide = Duration(milliseconds: 160);
  static const toggle = Duration(milliseconds: 180);
  static const meter = Duration(milliseconds: 300);
  static const hoverPreview = Duration(milliseconds: 350);
  static const tooltip = Duration(milliseconds: 450);
  static const toggleCurve = Cubic(0.3, 0.7, 0.4, 1);

  /// [d], or zero when animations are turned off in the system's accessibility settings.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false ? Duration.zero : d;
}
