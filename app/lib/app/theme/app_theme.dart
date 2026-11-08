import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'mam_colors.dart';
import 'mam_metrics.dart';
import 'mam_type.dart';

/// The app's Material theme, built from the v4 Apple tokens so stock widgets already
/// look like the web app (and like macOS / iOS controls).
abstract final class AppTheme {
  static ThemeData light() => build(MamColors.light);
  static ThemeData dark() => build(MamColors.dark);

  static ThemeData build(MamColors c) {
    final desktop = isDesktopPlatform;
    final brightness = c.brightness;
    final scheme = ColorScheme.fromSeed(seedColor: c.accent, brightness: brightness).copyWith(
      primary: c.accent,
      onPrimary: c.primaryFg,
      primaryContainer: c.surfaceSel,
      onPrimaryContainer: c.fg,
      secondary: c.accent,
      onSecondary: c.primaryFg,
      secondaryContainer: c.surfaceSel,
      onSecondaryContainer: c.fg,
      tertiary: c.typeImage,
      error: c.danger,
      onError: Colors.white,
      errorContainer: c.onairBg,
      onErrorContainer: c.danger,
      surface: c.surface1,
      onSurface: c.fg,
      onSurfaceVariant: c.fgMuted,
      surfaceContainerLowest: c.surface0,
      surfaceContainerLow: c.surface0,
      surfaceContainer: c.surface2,
      surfaceContainerHigh: c.surface4,
      surfaceContainerHighest: c.surface3,
      surfaceTint: Colors.transparent,
      outline: c.lineStrong,
      outlineVariant: c.line,
      inverseSurface: c.fg,
      onInverseSurface: c.surface1,
      shadow: Colors.black,
      scrim: Colors.black,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      // San Francisco on Apple systems, Inter elsewhere.
      fontFamily: MamType.family,
      visualDensity: desktop ? VisualDensity.compact : VisualDensity.standard,
      materialTapTargetSize: desktop ? MaterialTapTargetSize.shrinkWrap : MaterialTapTargetSize.padded,
      splashFactory: desktop ? NoSplash.splashFactory : InkSparkle.splashFactory,
    );
    final text = MamType.textTheme(base.textTheme, c);
    final buttonText = text.labelLarge?.copyWith(fontSize: desktop ? 12 : MamType.base, fontWeight: FontWeight.w500);
    final buttonRadius = RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamRadius.button));
    final buttonHeight = MamSize.buttonMd;
    final buttonPadding = EdgeInsets.symmetric(horizontal: desktop ? 12 : 16);
    final fieldRadius = BorderRadius.circular(MamRadius.field);
    WidgetStateProperty<Color?> overlay(Color hover) => WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.pressed)
          ? hover.withValues(alpha: 0.9)
          : s.contains(WidgetState.hovered)
          ? hover
          : null,
    );

    return base.copyWith(
      scaffoldBackgroundColor: c.surface0,
      canvasColor: c.surface1,
      cardColor: c.cardBg,
      dividerColor: c.line,
      hoverColor: c.surface4,
      focusColor: c.accent.withValues(alpha: 0.38),
      highlightColor: Colors.transparent,
      splashColor: desktop ? Colors.transparent : c.fg.withValues(alpha: 0.06),
      textTheme: text,
      primaryTextTheme: MamType.textTheme(base.primaryTextTheme, c),
      iconTheme: IconThemeData(color: c.fgMuted, size: desktop ? 16 : 22),
      extensions: [c],
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: c.accent,
        scaffoldBackgroundColor: c.surface0,
        barBackgroundColor: c.material,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.accent.withValues(alpha: 0.45),
        selectionHandleColor: c.accent,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.toolbar,
        foregroundColor: c.fg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: !desktop,
        toolbarHeight: desktop ? MamSize.toolbar : kToolbarHeight,
        titleTextStyle: text.titleSmall?.copyWith(fontSize: desktop ? MamType.md : 17),
        iconTheme: IconThemeData(color: desktop ? c.fgMuted : c.accent, size: desktop ? 16 : 22),
        actionsIconTheme: IconThemeData(color: desktop ? c.fgMuted : c.accent, size: desktop ? 16 : 22),
        shape: Border(bottom: BorderSide(color: c.hairline)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface2,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: c.isDark ? 0.6 : 0.25),
        menuPadding: EdgeInsets.all(desktop ? 5 : 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MamRadius.menu),
          side: BorderSide(color: c.hairline, width: 0.5),
        ),
        textStyle: text.bodyMedium?.copyWith(fontSize: desktop ? 13 : 15),
        labelTextStyle: WidgetStatePropertyAll(text.bodyMedium?.copyWith(fontSize: desktop ? 13 : 15)),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(c.surface2),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(12),
          padding: WidgetStatePropertyAll(EdgeInsets.all(desktop ? 5 : 6)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MamRadius.menu),
              side: BorderSide(color: c.hairline, width: 0.5),
            ),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      cardTheme: CardThemeData(
        color: c.cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MamRadius.card),
          side: BorderSide(color: c.isDark ? c.line : c.lineStrong.withValues(alpha: 0.6)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface1,
        surfaceTintColor: Colors.transparent,
        elevation: 24,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MamRadius.dialog),
          side: BorderSide(color: c.hairline, width: 0.5),
        ),
        titleTextStyle: text.titleSmall?.copyWith(fontSize: desktop ? MamType.md : 17),
        contentTextStyle: text.bodyMedium?.copyWith(color: c.fgMuted),
        barrierColor: Colors.black.withValues(alpha: 0.55),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface1,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: c.surface1,
        showDragHandle: !desktop,
        dragHandleColor: c.fgFaint.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(MamRadius.dialog))),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.field,
        hoverColor: Colors.transparent,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: desktop ? 10 : 12, vertical: desktop ? 9 : 11),
        border: OutlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: c.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: c.danger),
        ),
        hintStyle: text.bodyMedium?.copyWith(color: c.fgFaint),
        labelStyle: text.bodyMedium?.copyWith(color: c.fgMuted),
        prefixIconColor: c.fgFaint,
        suffixIconColor: c.fgFaint,
      ),
      // Primary: the accent push button.
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? c.primary.withValues(alpha: 0.4) : c.primary,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? c.primaryFg.withValues(alpha: 0.7) : c.primaryFg,
          ),
          overlayColor: overlay(Colors.white.withValues(alpha: 0.1)),
          elevation: const WidgetStatePropertyAll(0),
          minimumSize: WidgetStatePropertyAll(Size(0, buttonHeight)),
          padding: WidgetStatePropertyAll(buttonPadding),
          shape: WidgetStatePropertyAll(buttonRadius),
          textStyle: WidgetStatePropertyAll(buttonText),
          iconSize: WidgetStatePropertyAll(MamSize.iconInButton),
        ),
      ),
      // Default: the grey push button (a hairline edge instead of a border).
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.hovered) ? c.controlHover : c.controlBg,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? c.controlFg.withValues(alpha: 0.4) : c.controlFg,
          ),
          iconColor: WidgetStatePropertyAll(c.fgMuted),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStatePropertyAll(BorderSide(color: c.isDark ? Colors.black45 : c.lineStrong, width: 0.5)),
          elevation: const WidgetStatePropertyAll(0),
          minimumSize: WidgetStatePropertyAll(Size(0, buttonHeight)),
          padding: WidgetStatePropertyAll(buttonPadding),
          shape: WidgetStatePropertyAll(buttonRadius),
          textStyle: WidgetStatePropertyAll(buttonText),
          iconSize: WidgetStatePropertyAll(MamSize.iconInButton),
        ),
      ),
      // Plain: tinted text, like iOS bar buttons and macOS link buttons.
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? c.fgFaint : c.accent,
          ),
          overlayColor: overlay(c.surface4),
          minimumSize: WidgetStatePropertyAll(Size(0, buttonHeight)),
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: desktop ? 8 : 12)),
          shape: WidgetStatePropertyAll(buttonRadius),
          textStyle: WidgetStatePropertyAll(buttonText),
          iconSize: WidgetStatePropertyAll(MamSize.iconInButton),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled)
                ? c.fgFaint.withValues(alpha: 0.5)
                : s.contains(WidgetState.selected)
                ? c.accent
                : desktop
                ? c.fgMuted
                : c.accent,
          ),
          overlayColor: overlay(c.surface4),
          iconSize: WidgetStatePropertyAll(desktop ? 16 : 22),
          minimumSize: WidgetStatePropertyAll(Size.square(desktop ? 28 : 44)),
          padding: WidgetStatePropertyAll(EdgeInsets.all(desktop ? 6 : 8)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamRadius.button))),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.segOn : c.seg),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.fg : c.fgMuted),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStatePropertyAll(BorderSide(color: c.seg, width: 2)),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(MamRadius.segment))),
          ),
          minimumSize: WidgetStatePropertyAll(Size(0, desktop ? 26 : 34)),
          visualDensity: VisualDensity.compact,
          textStyle: WidgetStatePropertyAll(buttonText),
          iconSize: WidgetStatePropertyAll(MamSize.iconInButton),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.fg.withValues(alpha: 0.07),
        selectedColor: c.accent,
        disabledColor: c.fg.withValues(alpha: 0.04),
        checkmarkColor: c.primaryFg,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: text.labelMedium?.copyWith(color: c.fg),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: c.primaryFg),
        padding: EdgeInsets.symmetric(horizontal: desktop ? 4 : 6),
        labelPadding: EdgeInsets.symmetric(horizontal: desktop ? 4 : 6),
        showCheckmark: false,
        iconTheme: IconThemeData(size: desktop ? 14 : 16, color: c.fgMuted),
        color: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? c.accent
              : s.contains(WidgetState.hovered)
              ? c.fg.withValues(alpha: 0.12)
              : c.fg.withValues(alpha: 0.07),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: c.sidebar,
        indicatorColor: c.fg.withValues(alpha: 0.11),
        indicatorShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(MamRadius.navIcon)),
        ),
        selectedIconTheme: IconThemeData(color: c.accent, size: 18),
        unselectedIconTheme: IconThemeData(color: c.fgFaint, size: 18),
        selectedLabelTextStyle: text.labelSmall?.copyWith(color: c.fg, fontSize: 10),
        unselectedLabelTextStyle: text.labelSmall?.copyWith(color: c.fgFaint, fontSize: 10),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.material,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 56,
        indicatorColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? c.accent : c.fgFaint),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) =>
              text.labelSmall?.copyWith(fontSize: 10, color: s.contains(WidgetState.selected) ? c.accent : c.fgFaint),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.fg,
        unselectedLabelColor: c.fgMuted,
        indicatorColor: c.accent,
        dividerColor: c.line,
        labelStyle: text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        unselectedLabelStyle: text.labelMedium,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.surface2,
          borderRadius: BorderRadius.circular(MamRadius.tooltip),
          border: Border.all(color: c.hairline, width: 0.5),
          boxShadow: c.shadowPop,
        ),
        textStyle: text.labelSmall?.copyWith(color: c.fg, fontSize: 11, fontWeight: FontWeight.w400),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        waitDuration: MamMotion.tooltip,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        // Every toast can be closed by hand (and still goes by itself: see [AppSnack]).
        showCloseIcon: true,
        backgroundColor: c.surface2,
        closeIconColor: c.fgMuted,
        actionTextColor: c.accent,
        contentTextStyle: text.bodyMedium?.copyWith(fontSize: desktop ? 12 : 14),
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MamRadius.popover),
          side: BorderSide(color: c.lineStrong, width: 0.5),
        ),
        width: desktop ? 360 : null,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.fg.withValues(alpha: 0.1),
        circularTrackColor: Colors.transparent,
        linearMinHeight: 4,
        borderRadius: const BorderRadius.all(Radius.circular(MamRadius.capsule)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.fg.withValues(alpha: 0.15),
        thumbColor: Colors.white,
        overlayColor: c.accent.withValues(alpha: 0.12),
        trackHeight: 4,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? (desktop ? c.accent : const Color(0xFF34C759))
              : c.fg.withValues(alpha: 0.18),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbIcon: const WidgetStatePropertyAll(null),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : null),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        side: BorderSide(color: c.lineStrong, width: 1),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(MamRadius.checkbox))),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.lineStrong),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamRadius.button)),
        dense: desktop,
        iconColor: c.fgMuted,
        textColor: c.fg,
        selectedColor: c.fg,
        selectedTileColor: c.surfaceSel,
        titleTextStyle: text.bodyMedium,
        subtitleTextStyle: text.bodySmall,
        minVerticalPadding: desktop ? 4 : 8,
      ),
      expansionTileTheme: ExpansionTileThemeData(iconColor: c.fgMuted, collapsedIconColor: c.fgFaint),
      badgeTheme: BadgeThemeData(
        backgroundColor: c.accent,
        textColor: Colors.white,
        textStyle: MamType.mono(size: 10, weight: FontWeight.w600),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStatePropertyAll(desktop ? 7 : 4),
        radius: const Radius.circular(MamRadius.capsule),
        thumbColor: WidgetStatePropertyAll(c.fg.withValues(alpha: 0.26)),
        crossAxisMargin: 2,
      ),
      drawerTheme: DrawerThemeData(backgroundColor: c.sidebar, surfaceTintColor: Colors.transparent),
    );
  }
}
