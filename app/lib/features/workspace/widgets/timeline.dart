import 'dart:io';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart' show SegmentResult, SegmentStatus, Thumbnail;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/search_label.dart';
import 'timeline_geometry.dart';

/// Multi-lane timeline: a ruler, shot cuts, one lane per search label with its
/// segments (hatched = unverified, solid = verified), the confidence curve of
/// the selected label and a playhead. Click to seek, click a bar to select it,
/// Ctrl/⌘ + scroll to zoom, scroll to pan.
class TimelineView extends StatefulWidget {
  const TimelineView({
    super.key,
    required this.duration,
    required this.labels,
    required this.position,
    required this.onSeek,
    required this.onSegmentTap,
    this.selectedLabelId,
    this.selectedSegmentId,
    this.cuts = const [],
    this.thumbnails = const [],
    this.showRejected = false,
    this.emptyHint = '',
  });

  final double duration;
  final List<SearchLabel> labels;
  final ValueNotifier<double> position;
  final ValueChanged<double> onSeek;
  final void Function(SearchLabel label, SegmentResult segment) onSegmentTap;
  final String? selectedLabelId;
  final String? selectedSegmentId;
  final List<double> cuts;
  final List<Thumbnail> thumbnails;
  final bool showRejected;
  final String emptyHint;

  static const rulerHeight = 24.0;
  static const laneHeight = 22.0;
  static const laneGap = 6.0;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> {
  double _viewStart = 0;
  double? _viewEnd;
  double? _hoverX;

  @override
  void didUpdateWidget(TimelineView old) {
    super.didUpdateWidget(old);
    if (old.duration != widget.duration) {
      _viewStart = 0;
      _viewEnd = null;
    }
  }

  TimelineGeometry _geometry(double width) =>
      TimelineGeometry(duration: widget.duration, width: width, viewStart: _viewStart, viewEnd: _viewEnd);

  (SearchLabel, SegmentResult)? _hit(Offset p, TimelineGeometry g) {
    final lane =
        ((p.dy - TimelineView.rulerHeight - TimelineView.laneGap) / (TimelineView.laneHeight + TimelineView.laneGap))
            .floor();
    if (lane < 0 || lane >= widget.labels.length) return null;
    final label = widget.labels[lane];
    final t = g.xToTime(p.dx);
    final tolerance = 3 / g.pixelsPerSecond;
    for (final s in label.visibleSegments(includeRejected: widget.showRejected)) {
      if (t >= s.start - tolerance && t <= s.end + tolerance) return (label, s);
    }
    return null;
  }

  void _onScroll(PointerSignalEvent event, TimelineGeometry g) {
    if (event is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance;
    final zoomKey = keys.isControlPressed || keys.isMetaPressed;
    setState(() {
      if (zoomKey) {
        final factor = event.scrollDelta.dy < 0 ? 1.25 : 0.8;
        final (start, end) = g.zoom(factor, event.localPosition.dx);
        _viewStart = start;
        _viewEnd = end;
      } else if (g.span < widget.duration) {
        final delta = event.scrollDelta.dx != 0 ? event.scrollDelta.dx : event.scrollDelta.dy;
        final (start, end) = g.pan(delta);
        _viewStart = start;
        _viewEnd = end;
      }
    });
  }

  Thumbnail? _nearestThumb(double t) {
    Thumbnail? best;
    for (final th in widget.thumbnails) {
      if (best == null || (th.timeSec - t).abs() < (best.timeSec - t).abs()) best = th;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final lanes = math.max(1, widget.labels.length);
    final height =
        TimelineView.rulerHeight + TimelineView.laneGap + lanes * (TimelineView.laneHeight + TimelineView.laneGap);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final g = _geometry(constraints.maxWidth);
        final hover = _hoverX;
        final hoverTime = hover == null ? null : g.xToTime(hover);
        final thumb = hoverTime == null ? null : _nearestThumb(hoverTime);
        return SizedBox(
          height: height,
          child: Listener(
            onPointerSignal: (e) => _onScroll(e, g),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onHover: (e) => setState(() => _hoverX = e.localPosition.dx),
              onExit: (_) => setState(() => _hoverX = null),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final hit = _hit(d.localPosition, g);
                  if (hit != null) {
                    widget.onSegmentTap(hit.$1, hit.$2);
                  } else {
                    widget.onSeek(g.xToTime(d.localPosition.dx));
                  }
                },
                onHorizontalDragUpdate: (d) => widget.onSeek(g.xToTime(d.localPosition.dx)),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _TimelinePainter(
                            geometry: g,
                            labels: widget.labels,
                            cuts: widget.cuts,
                            selectedLabelId: widget.selectedLabelId,
                            selectedSegmentId: widget.selectedSegmentId,
                            showRejected: widget.showRejected,
                            theme: theme,
                            hoverX: hover,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _PlayheadPainter(
                          position: widget.position,
                          geometry: g,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    if (widget.labels.isEmpty && widget.emptyHint.isNotEmpty)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: TimelineView.rulerHeight + TimelineView.laneGap,
                        height: TimelineView.laneHeight,
                        child: Center(
                          child: Text(
                            widget.emptyHint,
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ),
                    if (hover != null && hoverTime != null)
                      Positioned(
                        left: (hover - 70).clamp(0, math.max(0, constraints.maxWidth - 140)).toDouble(),
                        bottom: height + 6,
                        child: IgnorePointer(
                          child: _HoverCard(time: hoverTime, thumbnail: thumb),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HoverCard extends StatelessWidget {
  const _HoverCard({required this.time, this.thumbnail});
  final double time;
  final Thumbnail? thumbnail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final th = thumbnail;
    final file = th == null ? null : File(th.path);
    return Material(
      elevation: 6,
      color: scheme.surface,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (file != null && file.existsSync())
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Image.file(
                  file,
                  width: 132,
                  height: 74,
                  cacheWidth: 264,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
              child: Text(
                formatClock(time),
                style: const TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter({
    required this.geometry,
    required this.labels,
    required this.cuts,
    required this.selectedLabelId,
    required this.selectedSegmentId,
    required this.showRejected,
    required this.theme,
    required this.hoverX,
  });

  final TimelineGeometry geometry;
  final List<SearchLabel> labels;
  final List<double> cuts;
  final String? selectedLabelId;
  final String? selectedSegmentId;
  final bool showRejected;
  final ThemeData theme;
  final double? hoverX;

  double _laneTop(int i) =>
      TimelineView.rulerHeight + TimelineView.laneGap + i * (TimelineView.laneHeight + TimelineView.laneGap);

  @override
  void paint(Canvas canvas, Size size) {
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final g = geometry;

    // Ruler
    final tickPaint = Paint()..color = scheme.outline;
    for (final t in g.ticks()) {
      final x = g.timeToX(t);
      canvas.drawLine(Offset(x, TimelineView.rulerHeight - 6), Offset(x, TimelineView.rulerHeight), tickPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: formatClock(t),
          style: TextStyle(color: muted, fontSize: 10.5, fontFamily: 'Inter'),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final lx = x + 3 + tp.width > size.width ? x - 3 - tp.width : x + 3;
      tp.paint(canvas, Offset(lx, 2));
    }
    canvas.drawLine(const Offset(0, TimelineView.rulerHeight), Offset(size.width, TimelineView.rulerHeight), tickPaint);

    // Lane backgrounds
    final lanes = math.max(1, labels.length);
    final laneBg = Paint()..color = scheme.surfaceContainerHigh;
    for (var i = 0; i < lanes; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, _laneTop(i), size.width, TimelineView.laneHeight),
          const Radius.circular(5),
        ),
        laneBg,
      );
    }

    // Shot cuts
    final cutPaint = Paint()
      ..color = scheme.outline.withValues(alpha: 0.9)
      ..strokeWidth = 1;
    for (final c in cuts) {
      if (c < g.viewStart || c > g.viewEnd) continue;
      final x = g.timeToX(c);
      canvas.drawLine(Offset(x, TimelineView.rulerHeight + 2), Offset(x, size.height), cutPaint);
    }

    // Segments per lane
    for (var i = 0; i < labels.length; i++) {
      final label = labels[i];
      final color = LabelPalette.of(label.colorIndex);
      final top = _laneTop(i);
      final laneRect = Rect.fromLTWH(0, top, size.width, TimelineView.laneHeight);

      final scores = label.scores;
      if (label.id == selectedLabelId && scores != null && scores.times.length > 1) {
        final path = Path()..moveTo(g.timeToX(scores.times.first), laneRect.bottom);
        for (var k = 0; k < scores.times.length; k++) {
          path.lineTo(
            g.timeToX(scores.times[k]),
            laneRect.bottom - scores.values[k].clamp(0, 1) * (laneRect.height - 2),
          );
        }
        path
          ..lineTo(g.timeToX(scores.times.last), laneRect.bottom)
          ..close();
        canvas.save();
        canvas.clipRRect(RRect.fromRectAndRadius(laneRect, const Radius.circular(5)));
        canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.16));
        canvas.restore();
      }

      for (final s in label.visibleSegments(includeRejected: showRejected)) {
        if (s.end < g.viewStart || s.start > g.viewEnd) continue;
        final x0 = g.timeToX(s.start).clamp(0, size.width).toDouble();
        final x1 = math.max(x0 + 3, g.timeToX(s.end).clamp(0, size.width).toDouble());
        final rect = Rect.fromLTRB(x0, top + 2, x1, top + TimelineView.laneHeight - 2);
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));
        final rejected = s.status == SegmentStatus.rejected;
        final wrong = label.feedback[s.id] == false;
        final base = rejected || wrong ? muted.withValues(alpha: 0.35) : color;
        final alpha = rejected ? 1.0 : 0.45 + 0.55 * s.displayConfidence.clamp(0, 1);
        canvas.drawRRect(rrect, Paint()..color = base.withValues(alpha: alpha * (label.visible ? 1 : 0.3)));
        if (s.status == SegmentStatus.candidate && !rejected) {
          // Diagonal hatching marks unverified candidates.
          canvas.save();
          canvas.clipRRect(rrect);
          final hatch = Paint()
            ..color = Colors.white.withValues(alpha: 0.28)
            ..strokeWidth = 1.5;
          for (double hx = rect.left - rect.height; hx < rect.right; hx += 6) {
            canvas.drawLine(Offset(hx, rect.bottom), Offset(hx + rect.height, rect.top), hatch);
          }
          canvas.restore();
        }
        if (s.id == selectedSegmentId && label.id == selectedLabelId) {
          canvas.drawRRect(
            rrect.inflate(1.5),
            Paint()
              ..color = scheme.onSurface
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5,
          );
        }
      }
    }

    final hx = hoverX;
    if (hx != null) {
      canvas.drawLine(Offset(hx, 0), Offset(hx, size.height), Paint()..color = muted.withValues(alpha: 0.5));
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter old) =>
      old.geometry.viewStart != geometry.viewStart ||
      old.geometry.viewEnd != geometry.viewEnd ||
      old.geometry.width != geometry.width ||
      old.labels != labels ||
      old.cuts != cuts ||
      old.selectedLabelId != selectedLabelId ||
      old.selectedSegmentId != selectedSegmentId ||
      old.showRejected != showRejected ||
      old.hoverX != hoverX ||
      old.theme != theme;
}

class _PlayheadPainter extends CustomPainter {
  _PlayheadPainter({required this.position, required this.geometry, required this.color}) : super(repaint: position);

  final ValueNotifier<double> position;
  final TimelineGeometry geometry;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = position.value;
    if (t < geometry.viewStart || t > geometry.viewEnd) return;
    final x = geometry.timeToX(t);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    canvas.drawLine(Offset(x, 4), Offset(x, size.height), paint);
    final head = Path()
      ..moveTo(x - 5, 0)
      ..lineTo(x + 5, 0)
      ..lineTo(x, 7)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PlayheadPainter old) =>
      old.geometry.viewStart != geometry.viewStart || old.geometry.viewEnd != geometry.viewEnd || old.color != color;
}
