import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../app/theme.dart';
import '../ui/lucide_icons.dart';

/// The player's dark chrome (the web's `bg-[#0d0f12]` bars and `text-[#e3e7ed]`).
abstract final class PlayerChrome {
  static const bar = Color(0xFF0D0F12);
  static const text = Color(0xFFE3E7ED);

  /// `border-white/10`, `bg-white/10` (hover), `border-white/15`.
  static const white10 = Color(0x1AFFFFFF);
  static const white15 = Color(0x26FFFFFF);
}

/// The editing-style in / out glyph (the web's `MarkIcon`): a bracket with a cue pointing
/// into the range; mirrored for out.
class MarkGlyph extends StatelessWidget {
  const MarkGlyph({super.key, required this.out, this.size = 16, this.color});
  final bool out;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final glyph = CustomPaint(
      size: Size.square(size),
      painter: _MarkGlyphPainter(color ?? IconTheme.of(context).color ?? Colors.white),
    );
    return out ? Transform.flip(flipX: true, child: glyph) : glyph;
  }
}

class _MarkGlyphPainter extends CustomPainter {
  _MarkGlyphPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 16);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        Path()
          ..moveTo(5, 2.5)
          ..lineTo(5, 13.5)
          ..moveTo(5, 2.5)
          ..lineTo(8, 2.5)
          ..moveTo(5, 13.5)
          ..lineTo(8, 13.5),
        stroke,
      )
      ..drawPath(
        Path()
          ..moveTo(9.5, 5.5)
          ..lineTo(13, 8)
          ..lineTo(9.5, 10.5)
          ..close(),
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_MarkGlyphPainter old) => old.color != color;
}

/// Lucide's `audio-lines` (not in the bundled font): six bars of a level display.
class AudioLinesGlyph extends StatelessWidget {
  const AudioLinesGlyph({super.key, this.size = 16, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _AudioLinesPainter(color ?? IconTheme.of(context).color ?? Colors.white),
  );
}

class _AudioLinesPainter extends CustomPainter {
  _AudioLinesPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final (x, a, b) in [
      (2.0, 10.0, 13.0),
      (6.0, 6.0, 17.0),
      (10.0, 3.0, 21.0),
      (14.0, 8.0, 15.0),
      (18.0, 5.0, 18.0),
      (22.0, 10.0, 13.0),
    ]) {
      canvas.drawLine(Offset(x, a), Offset(x, b), p);
    }
  }

  @override
  bool shouldRepaint(_AudioLinesPainter old) => old.color != color;
}

/// A hover-aware press target: [builder] gets whether the pointer is over it.
class Hoverable extends StatefulWidget {
  const Hoverable({super.key, required this.builder, this.onTap, this.cursor = SystemMouseCursors.click});
  final Widget Function(BuildContext context, bool hover) builder;
  final VoidCallback? onTap;
  final MouseCursor cursor;

  @override
  State<Hoverable> createState() => _HoverableState();
}

class _HoverableState extends State<Hoverable> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.onTap == null ? MouseCursor.defer : widget.cursor,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: widget.builder(context, _hover && widget.onTap != null),
    ),
  );
}

/// The web's `Tip` over the player (side "top").
class PlayerTip extends StatelessWidget {
  const PlayerTip({super.key, required this.message, required this.child});
  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Tooltip(message: message, preferBelow: false, verticalOffset: 18, waitDuration: MamMotion.tooltip, child: child);
}

/// A 28 × 28 control-bar button (the web's `Ctl`): 16 px icon, white/10 on hover, the accent
/// when [active].
class PlayerCtl extends StatelessWidget {
  const PlayerCtl({super.key, required this.label, required this.onTap, required this.child, this.active = false});
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool active;

  @override
  Widget build(BuildContext context) => PlayerTip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      child: Hoverable(
        onTap: onTap,
        builder: (context, hover) => Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: hover ? PlayerChrome.white10 : null, borderRadius: BorderRadius.circular(6)),
          child: IconTheme.merge(
            data: IconThemeData(size: 16, color: active ? context.mam.accent : PlayerChrome.text),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// The web's thin `.scrub` range (the volume): a 6 px track, accent up to the value, and a
/// 4 × 12 thumb.
class ScrubRange extends StatelessWidget {
  const ScrubRange({
    super.key,
    required this.value,
    required this.onChanged,
    this.width = 64,
    this.step = 0.05,
    this.label,
  });
  final double value;
  final ValueChanged<double> onChanged;
  final double width;
  final double step;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    void set(Offset p) => onChanged(((p.dx / width).clamp(0.0, 1.0) / step).round() * step);
    return Semantics(
      slider: true,
      label: label,
      value: '${(value * 100).round()}%',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => set(d.localPosition),
          onHorizontalDragUpdate: (d) => set(d.localPosition),
          child: CustomPaint(
            size: Size(width, 10),
            painter: _RangePainter(value.clamp(0, 1).toDouble(), c.accent, c.surface4, c.fg),
          ),
        ),
      ),
    );
  }
}

class _RangePainter extends CustomPainter {
  _RangePainter(this.value, this.on, this.off, this.thumb);
  final double value;
  final Color on, off, thumb;

  @override
  void paint(Canvas canvas, Size size) {
    final top = (size.height - 6) / 2;
    final x = size.width * value;
    canvas
      ..drawRect(Rect.fromLTWH(0, top, x, 6), Paint()..color = on)
      ..drawRect(Rect.fromLTWH(x, top, size.width - x, 6), Paint()..color = off);
    final tx = math.min(math.max(x - 2, 0.0), size.width - 4);
    canvas.drawRect(Rect.fromLTWH(tx, top - 3, 4, 12), Paint()..color = thumb);
  }

  @override
  bool shouldRepaint(_RangePainter old) => old.value != value || old.on != on || old.off != off;
}

/// The web's `Spinner` (a turning `loader-2`).
class PlayerSpinner extends StatefulWidget {
  const PlayerSpinner({super.key, this.size = 24, this.color = const Color(0xB3FFFFFF)});
  final double size;
  final Color color;

  @override
  State<PlayerSpinner> createState() => _PlayerSpinnerState();
}

class _PlayerSpinnerState extends State<PlayerSpinner> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turn,
    child: Icon(LucideIcons.loader2, size: widget.size, color: widget.color),
  );
}

/// A row that, when too narrow for its children, cuts off the end instead of overflowing (the
/// web's `overflow-hidden` bars). With room to spare it is a plain [Row]: its [Spacer]s and
/// [Expanded] children share what is left.
class ClipRow extends Flex {
  const ClipRow({super.key, required super.children}) : super(direction: Axis.horizontal, clipBehavior: Clip.hardEdge);

  @override
  RenderFlex createRenderObject(BuildContext context) => _ClippedFlex(
    direction: direction,
    mainAxisAlignment: mainAxisAlignment,
    mainAxisSize: mainAxisSize,
    crossAxisAlignment: crossAxisAlignment,
    textDirection: getEffectiveTextDirection(context),
    verticalDirection: verticalDirection,
    clipBehavior: clipBehavior,
  );
}

/// Paints clipped, without the debug overflow stripes (the clipping is meant).
class _ClippedFlex extends RenderFlex {
  _ClippedFlex({
    super.direction,
    super.mainAxisAlignment,
    super.mainAxisSize,
    super.crossAxisAlignment,
    super.textDirection,
    super.verticalDirection,
    super.clipBehavior,
  });

  final _clip = LayerHandle<ClipRectLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      defaultPaint,
      oldLayer: _clip.layer,
    );
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

/// The player's width, for what is drawn inside it and sizes by it (the web's container
/// queries on the player, such as the logging bar's).
class PlayerScope extends InheritedWidget {
  const PlayerScope({super.key, required this.width, required super.child});
  final double width;

  static double? widthOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PlayerScope>()?.width;

  @override
  bool updateShouldNotify(PlayerScope oldWidget) => oldWidget.width != width;
}
