import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Small charts drawn by hand: a ring for a share, a bar of parts, and bars per day.

/// A share as a ring, filled from the top clockwise; [center] inside (by default the
/// percentage).
class RingGauge extends StatelessWidget {
  const RingGauge({super.key, required this.value, required this.color, this.size = 88, this.stroke = 9, this.center});

  /// 0–1.
  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: v),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => CustomPaint(
          painter: _RingPainter(t, color, theme.colorScheme.surfaceContainerHighest, stroke),
          child: child,
        ),
        child: Center(
          child:
              center ??
              Text(
                '${(v * 100).round()}%',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track, this.stroke);
  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arc, 0, math.pi * 2, false, paint..color = track);
    if (value > 0) canvas.drawArc(arc, -math.pi / 2, math.pi * 2 * value, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track || old.stroke != stroke;
}

/// One part of a [PartsBar].
typedef ChartPart = ({double value, Color color, String label});

/// Parts of a whole as one rounded bar, with a legend below.
class PartsBar extends StatelessWidget {
  const PartsBar({super.key, required this.parts, this.height = 10, this.legend = true});

  final List<ChartPart> parts;
  final double height;
  final bool legend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = parts.fold<double>(0, (s, p) => s + math.max(0, p.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: SizedBox(
            height: height,
            child: total <= 0
                ? ColoredBox(color: theme.colorScheme.surfaceContainerHighest)
                : Row(
                    children: [
                      for (final (i, p) in parts.indexed)
                        if (p.value > 0)
                          Expanded(
                            flex: math.max(1, (p.value / total * 1000).round()),
                            child: Container(
                              margin: EdgeInsets.only(left: i == 0 ? 0 : 1.5),
                              color: p.color,
                            ),
                          ),
                    ],
                  ),
          ),
        ),
        if (legend) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [for (final p in parts) _LegendDot(color: p.color, label: p.label)],
          ),
        ],
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 6),
        Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

/// One group of [GroupedBars]: its label under the bars, its values (one per series) and
/// what a pointer over it says.
typedef BarGroup = ({String label, List<double> values, String tooltip});

/// Bars side by side per group (days), one colour per series, over light grid lines; a
/// legend of [series] above when given.
class GroupedBars extends StatelessWidget {
  const GroupedBars({
    super.key,
    required this.groups,
    required this.colors,
    this.series = const [],
    this.height = 140,
    this.labelEvery = 1,
  });

  final List<BarGroup> groups;
  final List<Color> colors;
  final List<String> series;
  final double height;

  /// Shows every n-th group's label (narrow charts).
  final int labelEvery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final top = groups.fold<double>(0, (m, g) => g.values.fold(m, math.max));
    final scale = _niceCeiling(top);
    final grid = theme.colorScheme.outlineVariant.withValues(alpha: 0.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (series.isNotEmpty) ...[
          Wrap(
            spacing: 14,
            children: [for (final (i, s) in series.indexed) _LegendDot(color: colors[i % colors.length], label: s)],
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The scale: top, middle, zero.
              SizedBox(
                width: 28,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_short(scale), style: muted),
                    Text(_short(scale / 2), style: muted),
                    Text('0', style: muted),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: CustomPaint(
                  painter: _GridPainter(grid),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final g in groups)
                        Expanded(
                          child: Tooltip(
                            message: g.tooltip,
                            waitDuration: Duration.zero,
                            child: Container(
                              color: Colors.transparent,
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final (i, v) in g.values.indexed)
                                    Flexible(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 1),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(maxWidth: 12),
                                          child: TweenAnimationBuilder<double>(
                                            tween: Tween(end: scale <= 0 ? 0 : v / scale),
                                            duration: const Duration(milliseconds: 600),
                                            curve: Curves.easeOutCubic,
                                            builder: (context, t, _) => Container(
                                              height: math.max(v > 0 ? 2 : 0, (height - 2) * t),
                                              decoration: BoxDecoration(
                                                color: colors[i % colors.length],
                                                borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const SizedBox(width: 34),
            for (final (i, g) in groups.indexed)
              Expanded(
                child: Text(
                  i % labelEvery == 0 ? g.label : '',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: muted,
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// A round number at or above [v] (1, 2, 5 × 10ⁿ), so the scale reads easily.
  static double _niceCeiling(double v) {
    if (v <= 0) return 4;
    final p = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final m in const [1, 2, 4, 5, 10]) {
      if (m * p >= v) return m * p;
    }
    return 10 * p;
  }

  static String _short(double v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}k' : '${v.round()}';
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      final y = (size.height * f).roundToDouble() + (f == 1 ? -0.5 : 0.5);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.color != color;
}
