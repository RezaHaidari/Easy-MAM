import 'dart:math' as math;

/// Maps between time (seconds) and horizontal pixels for the visible window
/// of the timeline. Pure logic, unit tested.
class TimelineGeometry {
  TimelineGeometry({required this.duration, required this.width, double viewStart = 0, double? viewEnd})
    : viewStart = viewStart.clamp(0, math.max(0, duration)).toDouble(),
      viewEnd = (viewEnd ?? duration).clamp(0, math.max(0, duration)).toDouble();

  final double duration;
  final double width;
  final double viewStart;
  final double viewEnd;

  double get span => math.max(1e-6, viewEnd - viewStart);
  double get pixelsPerSecond => width / span;

  double timeToX(double t) => (t - viewStart) / span * width;
  double xToTime(double x) => (viewStart + x / width * span).clamp(0, duration).toDouble();

  static const _steps = <double>[0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200];

  /// Tick positions (seconds) spaced at least [minSpacing] pixels apart.
  List<double> ticks({double minSpacing = 84}) {
    if (duration <= 0 || width <= 0) return const [];
    final step = _steps.firstWhere((s) => s * pixelsPerSecond >= minSpacing, orElse: () => _steps.last);
    final first = (viewStart / step).ceil() * step;
    return [for (var t = first; t <= viewEnd + 1e-9; t += step) t];
  }

  /// New window after zooming by [factor] (> 1 zooms in) around [anchorX].
  (double, double) zoom(double factor, double anchorX, {double minSpan = 5}) {
    final anchor = xToTime(anchorX);
    final newSpan = (span / factor).clamp(math.min(minSpan, duration), duration).toDouble();
    final ratio = (anchor - viewStart) / span;
    var start = anchor - ratio * newSpan;
    start = start.clamp(0, math.max(0, duration - newSpan)).toDouble();
    return (start, start + newSpan);
  }

  /// New window after panning by [dx] pixels.
  (double, double) pan(double dx) {
    final dt = dx / pixelsPerSecond;
    final start = (viewStart + dt).clamp(0, math.max(0, duration - span)).toDouble();
    return (start, start + span);
  }
}
