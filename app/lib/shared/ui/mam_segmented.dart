import 'package:flutter/material.dart';

import '../../app/theme.dart';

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

/// The macOS / iOS segmented control: a grey track with the chosen segment raised.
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

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final desktop = isDesktopPlatform;
    final height = desktop ? (dense ? 22.0 : 26.0) : (dense ? 30.0 : 34.0);
    Widget segment(MamSegment<T> s, {required bool bounded}) {
      final on = s.value == selected;
      final text = Theme.of(context).textTheme.labelMedium?.copyWith(
        color: on ? c.fg : c.fgMuted,
        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
        fontSize: desktop ? 12 : 13,
      );
      Widget child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null || on || !s.enabled ? null : () => onChanged!(s.value),
        child: AnimatedContainer(
          duration: MamMotion.of(context, MamMotion.fast),
          height: height - 4,
          padding: EdgeInsets.symmetric(horizontal: s.label == null ? (desktop ? 8 : 12) : (desktop ? 10 : 12)),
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
                    child: Text(s.label!, style: text, maxLines: 1, overflow: TextOverflow.ellipsis),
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
