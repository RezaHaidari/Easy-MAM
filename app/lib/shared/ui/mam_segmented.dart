import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../layout/breakpoints.dart';
import 'lucide_icons.dart';
import 'mam_menu.dart';

/// One choice of a [MamSegmented]: a [label], an [icon], or both.
class MamSegment<T> {
  const MamSegment({
    required this.value,
    this.label,
    this.icon,
    this.tooltip,
    this.enabled = true,
    this.iconWidget,
    this.count,
  }) : assert(label != null || icon != null || iconWidget != null);

  final T value;
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final bool enabled;

  /// Drawn instead of [icon] (in the icon theme's colour and size).
  final Widget? iconWidget;

  /// A count after the label, in faint figures ("Failed 3").
  final int? count;
}

/// The macOS / iOS segmented control: a grey track with the chosen segment raised. In
/// phone-narrow windows the segments are smaller, and when their titles still do not fit
/// whole the control becomes a compact menu of them (titles are never cut short).
class MamSegmented<T> extends StatelessWidget {
  const MamSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.expand = false,
    this.dense = false,
  });

  final List<MamSegment<T>> segments;
  final T selected;
  final ValueChanged<T>? onChanged;

  /// Segments share the available width equally.
  final bool expand;

  /// Smaller segments (inside toolbars).
  final bool dense;

  /// The title style of a segment.
  TextStyle? _textStyle(BuildContext context, {required bool on, required bool desktop, required bool narrow}) =>
      Theme.of(context).textTheme.labelMedium?.copyWith(
        color: on ? context.mam.fg : context.mam.fgMuted,
        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
        fontSize: desktop ? 12 : (narrow ? 12 : 13),
      );

  /// Side padding of a segment.
  static double _padding({required bool label, required bool desktop, required bool narrow}) =>
      desktop ? (label ? 10 : 8) : (narrow ? (label ? 8 : 10) : 12);

  /// The width the segments need to show every title whole.
  double _needed(BuildContext context, {required bool desktop, required bool narrow}) {
    final scaler = MediaQuery.textScalerOf(context);
    final iconSize = desktop ? 14.0 : 17.0;
    var widest = 0.0;
    var total = 0.0;
    for (final s in segments) {
      var w = _padding(label: s.label != null, desktop: desktop, narrow: narrow) * 2;
      if (s.icon != null || s.iconWidget != null) w += iconSize;
      if (s.icon != null && s.label != null) w += 5;
      for (final text in [?s.label, if (s.count != null) '${s.count}']) {
        final painter = TextPainter(
          // The chosen segment's bolder weight: the widest either way.
          text: TextSpan(text: text, style: _textStyle(context, on: true, desktop: desktop, narrow: narrow)),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        w += painter.width + (text == s.label ? 0 : 4);
        painter.dispose();
      }
      widest = w > widest ? w : widest;
      total += w;
    }
    final gaps = 2.0 * (segments.length - 1) + 4;
    return (expand ? widest * segments.length : total) + gaps + 1;
  }

  @override
  Widget build(BuildContext context) {
    final desktop = usesDesktopSizes;
    final narrow = !desktop && isNarrowPhone(context);
    if (!narrow) return _segments(context, desktop: desktop, narrow: false);
    return LayoutBuilder(
      builder: (context, box) {
        final fits = !box.hasBoundedWidth || _needed(context, desktop: desktop, narrow: true) <= box.maxWidth;
        return fits ? _segments(context, desktop: desktop, narrow: true) : _picker(context);
      },
    );
  }

  /// Too narrow for the titles: the chosen one, and a menu of all of them.
  Widget _picker(BuildContext context) {
    final c = context.mam;
    final current = segments.where((s) => s.value == selected).firstOrNull;
    final label = current?.label ?? current?.tooltip ?? '';
    return Semantics(
      button: true,
      value: label,
      child: Builder(
        builder: (anchor) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onChanged == null
              ? null
              : () => unawaited(
                  showMamMenuAt(
                    anchor,
                    entries: [
                      for (final s in segments)
                        MamMenuItem(
                          label: s.label ?? s.tooltip ?? '',
                          icon: s.icon,
                          checked: s.value == selected,
                          disabled: !s.enabled,
                          onSelect: () => onChanged!(s.value),
                        ),
                    ],
                  ),
                ),
          child: Container(
            height: dense ? 30 : 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: c.seg, borderRadius: BorderRadius.circular(MamRadius.segment)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (current?.icon != null) ...[Icon(current!.icon, size: 15, color: c.fg), const SizedBox(width: 5)],
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(label, maxLines: 1, style: _textStyle(context, on: true, desktop: false, narrow: true)),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(LucideIcons.chevronsUpDown, size: 13, color: c.fgMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _segments(BuildContext context, {required bool desktop, required bool narrow}) {
    final c = context.mam;
    final height = desktop ? (dense ? 22.0 : 26.0) : (narrow || dense ? 30.0 : 34.0);
    Widget segment(MamSegment<T> s, {required bool bounded}) {
      final on = s.value == selected;
      final text = _textStyle(context, on: on, desktop: desktop, narrow: narrow);
      Widget child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null || on || !s.enabled ? null : () => onChanged!(s.value),
        child: AnimatedContainer(
          duration: MamMotion.of(context, MamMotion.fast),
          height: height - 4,
          padding: EdgeInsets.symmetric(horizontal: _padding(label: s.label != null, desktop: desktop, narrow: narrow)),
          decoration: BoxDecoration(
            color: on ? c.segOn : Colors.transparent,
            borderRadius: BorderRadius.circular(MamRadius.segmentInner),
            boxShadow: on
                ? const [
                    BoxShadow(color: Color(0x14000000), spreadRadius: 0.5),
                    BoxShadow(color: Color(0x2E000000), offset: Offset(0, 1), blurRadius: 2.5),
                  ]
                : const [],
          ),
          // Sized to its content (centred when the segments share the width).
          child: Center(
            widthFactor: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.iconWidget != null)
                  IconTheme(
                    data: IconThemeData(size: desktop ? 14 : 17, color: on ? c.fg : c.fgMuted),
                    child: s.iconWidget!,
                  )
                else if (s.icon != null)
                  Icon(s.icon, size: desktop ? 14 : 17, color: on ? c.fg : c.fgMuted),
                if (s.icon != null && s.label != null) const SizedBox(width: 5),
                if (s.label != null)
                  Flexible(
                    // Phones: measured to fit whole (or shown as a menu), never cut short.
                    child: Text(s.label!, style: text, maxLines: 1, overflow: narrow ? null : TextOverflow.ellipsis),
                  ),
                if (s.count != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    '${s.count}',
                    style: MamType.mono(size: desktop ? 11 : 12, color: c.fgFaint),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
      if (!s.enabled) child = Opacity(opacity: 0.4, child: child);
      child = Semantics(button: true, selected: on, enabled: s.enabled, label: s.label ?? s.tooltip, child: child);
      if (s.tooltip != null) child = Tooltip(message: s.tooltip!, child: child);
      // In a bounded space the segments shrink (labels ellipsize) instead of overflowing.
      return expand ? Expanded(child: child) : (bounded ? Flexible(child: child) : child);
    }

    return Container(
      height: height,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: c.seg, borderRadius: BorderRadius.circular(MamRadius.segment)),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            for (final (i, s) in segments.indexed) ...[
              if (i > 0) const SizedBox(width: 2),
              segment(s, bounded: box.hasBoundedWidth),
            ],
          ],
        ),
      ),
    );
  }
}
