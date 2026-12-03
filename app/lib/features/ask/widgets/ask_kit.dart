import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../shared/ui/ui.dart';

/// A Tailwind length of the web, given in its 16 px-rem pixels: the web's root font size is the
/// body text size (13 px, 15 px on phones), so every rem-based class (`p-2`, `h-6`, `size-4`,
/// `rounded-lg`, `max-w-3xl`) is that much smaller. Arbitrary pixel values (`max-w-[920px]`) and
/// the skin's pixel variables (text sizes, `rounded-xs`/`rounded-sm`) are not scaled.
double tw(double px) => px * MamType.base / 16;

/// Text in the web's type scale with Tailwind's line heights (text-xs 16/12, text-sm 20/14,
/// text-base 24/16 of the size; the custom 2xs and md sizes inherit 1.5).
TextStyle askText(
  double size, {
  Color? color,
  FontWeight? weight,
  double? height,
  TextDecoration? decoration,
  FontStyle? style,
}) => TextStyle(
  fontSize: size,
  color: color,
  fontWeight: weight,
  height: height ?? _leading(size),
  decoration: decoration,
  decorationColor: color,
  fontStyle: style,
);

double _leading(double size) {
  if (size == MamType.xs) return 4 / 3;
  if (size == MamType.sm) return 1.25 / 0.875;
  if (size == MamType.base) return 1.5;
  if (size == MamType.lg) return 1.75 / 1.125;
  return 1.5;
}

/// Timecodes: monospaced, tabular figures (the web's `tc` class).
TextStyle askMono(double size, {Color? color, FontWeight? weight}) =>
    MamType.mono(size: size, color: color, weight: weight).copyWith(height: _leading(size));

/// The web's `Button` variants (`components/ui/button.tsx`, Apple skin).
enum AskVariant { standard, primary, ghost, toolbar, solidDanger }

/// A button with the web's exact size for one place (`h-7 rounded-full px-2.5 text-xs`, a 36 px
/// round send button…), where the kit's fixed sizes do not fit.
class AskButton extends StatefulWidget {
  const AskButton({
    super.key,
    this.label,
    this.icon,
    this.iconWidget,
    required this.onPressed,
    this.variant = AskVariant.standard,
    this.height,
    this.width,
    this.padding,
    this.radius,
    this.fontSize,
    this.iconSize,
    this.gap,
    this.tooltip,
    this.semanticLabel,
    this.active = false,
    this.foreground,
    this.hoverForeground,
    this.expand = false,
    this.alignStart = false,
  });

  final String? label;
  final IconData? icon;
  final Widget? iconWidget;
  final VoidCallback? onPressed;
  final AskVariant variant;
  final double? height;
  final double? width;
  final EdgeInsets? padding;
  final double? radius;
  final double? fontSize;
  final double? iconSize;
  final double? gap;
  final String? tooltip;
  final String? semanticLabel;
  final bool active;

  /// A text colour instead of the variant's (an accent link-like button).
  final Color? foreground;
  final Color? hoverForeground;
  final bool expand;
  final bool alignStart;

  @override
  State<AskButton> createState() => _AskButtonState();
}

class _AskButtonState extends State<AskButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final enabled = widget.onPressed != null;
    final hover = enabled && _hover;
    Color bg;
    Color fg;
    var shadow = const <BoxShadow>[];
    Gradient? gloss;
    switch (widget.variant) {
      case AskVariant.standard:
        bg = hover ? c.controlHover : c.controlBg;
        fg = c.controlFg;
        shadow = c.controlEdge;
      case AskVariant.primary:
        bg = hover ? Color.lerp(c.primary, Colors.white, 0.1)! : c.primary;
        fg = c.primaryFg;
        shadow = c.controlEdge;
        gloss = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0)],
        );
      case AskVariant.solidDanger:
        bg = hover ? Color.lerp(c.danger, Colors.white, 0.1)! : c.danger;
        fg = Colors.white;
        shadow = c.controlEdge;
      case AskVariant.ghost:
        bg = hover || widget.active ? c.surface4 : Colors.transparent;
        fg = hover || widget.active ? c.fg : c.fgMuted;
      case AskVariant.toolbar:
        bg = hover || widget.active ? c.surface4 : Colors.transparent;
        fg = hover || widget.active ? c.fg : c.fgMuted;
    }
    if (widget.foreground != null) fg = hover ? (widget.hoverForeground ?? widget.foreground!) : widget.foreground!;
    final radius = BorderRadius.circular(widget.radius ?? MamRadius.button);
    final size = widget.fontSize ?? MamType.sm;
    final iconOnly = widget.label == null;
    final icon =
        widget.iconWidget ??
        (widget.icon == null ? null : Icon(widget.icon, size: widget.iconSize ?? tw(14), color: fg));
    Widget content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: widget.alignStart ? MainAxisAlignment.start : MainAxisAlignment.center,
      children: [
        ?icon,
        if (icon != null && widget.label != null) SizedBox(width: widget.gap ?? tw(6)),
        if (widget.label != null)
          Flexible(
            child: Text(
              widget.label!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: askText(size, color: fg, weight: FontWeight.w500, height: 1.2),
            ),
          ),
      ],
    );
    content = Container(
      height: widget.height ?? tw(28),
      width: widget.width ?? (iconOnly ? widget.height ?? tw(28) : null),
      padding: iconOnly ? EdgeInsets.zero : (widget.padding ?? EdgeInsets.symmetric(horizontal: tw(12))),
      decoration: BoxDecoration(color: bg, borderRadius: radius, boxShadow: enabled ? shadow : const []),
      foregroundDecoration: gloss == null ? null : BoxDecoration(gradient: gloss, borderRadius: radius),
      child: content,
    );
    Widget button = Semantics(
      button: true,
      enabled: enabled,
      selected: widget.active,
      label: widget.semanticLabel ?? widget.label ?? widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Opacity(opacity: enabled ? 1 : 0.4, child: content),
        ),
      ),
    );
    if (widget.tooltip != null) button = Tooltip(message: widget.tooltip!, child: button);
    return button;
  }
}

/// Builds its child with whether the pointer is over it (Tailwind's `hover:`), and taps.
class Hover extends StatefulWidget {
  const Hover({super.key, required this.builder, this.onTap, this.onDoubleTap, this.onSecondaryTap, this.cursor});

  final Widget Function(BuildContext context, bool hover) builder;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onSecondaryTap;
  final MouseCursor? cursor;

  @override
  State<Hover> createState() => _HoverState();
}

class _HoverState extends State<Hover> {
  var _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.cursor ?? MouseCursor.defer,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onDoubleTap: widget.onDoubleTap,
      onSecondaryTap: widget.onSecondaryTap,
      child: widget.builder(context, _hover),
    ),
  );
}

/// A capsule button (`h-6 rounded-full border px-2.5 text-xs`): suggestions, examples, chips.
class AskPill extends StatelessWidget {
  const AskPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.iconColor,
    this.height,
    this.dashed = false,
    this.on = false,
    this.padding,
    this.semanticLabel,
    this.strike = false,
    this.trailing,
    this.maxWidth,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? iconColor;
  final double? height;
  final bool dashed;

  /// Chosen: accent border and tint.
  final bool on;
  final double? padding;
  final String? semanticLabel;
  final bool strike;
  final Widget? trailing;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      child: Hover(
        onTap: onTap,
        builder: (context, hover) {
          final border = on ? c.accent.withValues(alpha: 0.5) : (hover ? c.accent : (dashed ? c.lineStrong : c.line));
          final fg = on || hover ? c.fg : (strike ? c.fgFaint : c.fgMuted);
          Widget box = Container(
            height: height ?? tw(24),
            constraints: maxWidth == null ? null : BoxConstraints(maxWidth: maxWidth!),
            padding: EdgeInsets.symmetric(horizontal: padding ?? tw(10)),
            decoration: BoxDecoration(
              color: on ? c.accent.withValues(alpha: 0.1) : null,
              borderRadius: BorderRadius.circular(MamRadius.capsule),
              border: dashed ? null : Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: tw(12), color: iconColor ?? c.accent), SizedBox(width: tw(4))],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: askText(
                      MamType.xs,
                      color: fg,
                      height: 1.2,
                      decoration: strike ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          );
          if (dashed) box = CustomPaint(foregroundPainter: DashedCapsule(border), child: box);
          return box;
        },
      ),
    );
  }
}

/// A dashed rounded outline (Tailwind's `border-dashed`).
class DashedCapsule extends CustomPainter {
  DashedCapsule(this.color, {this.radius, this.dash = 3, this.gap = 3});

  final Color color;
  final double? radius;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final r = radius ?? size.height / 2;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r)).deflate(0.5));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedCapsule old) => old.color != color || old.radius != radius;
}

/// "▶ 1:20": plays from a moment (`tc inline-flex h-5 rounded-xs border px-1 text-2xs text-accent`).
class PlayChip extends StatelessWidget {
  const PlayChip({
    super.key,
    required this.label,
    required this.onTap,
    this.semanticLabel,
    this.height = 20,
    this.big = false,
  });

  final String label;
  final VoidCallback onTap;
  final String? semanticLabel;
  final double height;

  /// The details panel's larger chip (`px-1.5 text-xs`, a 12 px icon).
  final bool big;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      child: Hover(
        onTap: onTap,
        builder: (context, hover) => Container(
          height: big ? null : tw(height),
          padding: EdgeInsets.symmetric(horizontal: tw(big ? 6 : 4)),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: hover ? c.accent : c.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.play, size: tw(big ? 12 : 10), color: c.accent),
              SizedBox(width: tw(big ? 4 : 2)),
              Text(label, style: askMono(big ? MamType.xs : MamType.xs2, color: c.accent)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A spinning Loader2 (`animate-spin`).
class Spin extends StatefulWidget {
  const Spin({super.key, this.size, this.color});

  final double? size;
  final Color? color;

  @override
  State<Spin> createState() => _SpinState();
}

class _SpinState extends State<Spin> with SingleTickerProviderStateMixin {
  late final _turns = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Still under reduced motion (and in tests that settle): no endless animation.
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still || !TickerMode.valuesOf(context).enabled) {
      _turns.stop();
    } else if (!_turns.isAnimating) {
      _turns.repeat();
    }
  }

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turns,
    child: Icon(LucideIcons.loader2, size: widget.size ?? tw(14), color: widget.color ?? context.mam.fgFaint),
  );
}

/// A one-line status: a spinner and words (`flex items-center gap-2 text-xs text-faint`).
class SpinLine extends StatelessWidget {
  const SpinLine(this.text, {super.key, this.size, this.color, this.iconSize, this.gap});

  final String text;
  final double? size;
  final Color? color;
  final double? iconSize;
  final double? gap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Spin(size: iconSize ?? tw(14), color: color),
          SizedBox(width: gap ?? tw(8)),
          Flexible(
            child: Text(text, style: askText(size ?? MamType.xs, color: c.fgFaint)),
          ),
        ],
      ),
    );
  }
}

/// The web's `bg-x/15`-style tint of a colour over the surface.
Color tint(Color color, double alpha) => color.withValues(alpha: alpha);
