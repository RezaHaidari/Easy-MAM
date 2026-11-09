import 'dart:io';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart' show SegmentResult, SegmentStatus, Thumbnail;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/search_label.dart';
import 'timeline_geometry.dart';

/// Multi-lane timeline: a ruler, shot cuts, one named lane per search label or
/// script kind with its segments (hatched = unverified, solid = verified), the
/// confidence curve of the selected label and a playhead.
///
/// Click to seek, drag to scrub, click a bar to select it. Zoom with the
/// buttons, Ctrl/⌘ + wheel or a trackpad pinch; pan with the wheel or two
/// fingers. While zoomed in, the view pages along with playback.
class TimelineView extends StatefulWidget {
  const TimelineView({
    super.key,
    required this.duration,
    required this.labels,
    required this.position,
    required this.onSeek,
    required this.onSegmentTap,
    this.onScrubStart,
    this.onScrub,
    this.onScrubEnd,
    this.playing,
    this.highlightedSegmentId,
    this.laneTitle,
    this.selectedLabelId,
    this.selectedSegmentId,
    this.cuts = const [],
    this.thumbnails = const [],
    this.showRejected = false,
    this.emptyHint = '',
    this.compact = false,
    this.marks,
    this.marksTitle = '',
  });

  final double duration;
  final List<SearchLabel> labels;
  final ValueListenable<double> position;
  final ValueChanged<double> onSeek;
  final void Function(SearchLabel label, SegmentResult segment) onSegmentTap;

  /// Dragging the playhead; without these, a drag seeks through [onSeek].
  final VoidCallback? onScrubStart;
  final ValueChanged<double>? onScrub;
  final VoidCallback? onScrubEnd;

  /// Whether the video plays (the view follows the playhead only then).
  final ValueListenable<bool>? playing;

  /// A segment to outline (e.g. the script entry under the mouse).
  final ValueListenable<String?>? highlightedSegmentId;

  /// Name shown for a lane (defaults to the label's query).
  final String Function(SearchLabel label)? laneTitle;
  final String? selectedLabelId;
  final String? selectedSegmentId;
  final List<double> cuts;
  final List<Thumbnail> thumbnails;
  final bool showRejected;
  final String emptyHint;

  /// The markers and trims row above the lanes, drawn for the part of the video shown
  /// (it follows the zoom); its title goes in the gutter.
  final Widget Function(double viewStart, double viewEnd)? marks;
  final String marksTitle;

  /// Phones: slimmer lanes, colour dots instead of lane names and zoom buttons, and
  /// touch gestures (pinch to zoom, drag to scrub; two fingers pan a zoomed view).
  final bool compact;

  TimelineDims get dims => compact ? TimelineDims.compact : TimelineDims.regular;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

/// Sizes of the timeline's parts.
class TimelineDims {
  const TimelineDims({required this.ruler, required this.lane, required this.gap, required this.gutter});

  static const regular = TimelineDims(ruler: 24, lane: 22, gap: 6, gutter: 96);
  static const compact = TimelineDims(ruler: 18, lane: 18, gap: 5, gutter: 14);

  final double ruler, lane, gap, gutter;

  double laneTop(int i) => ruler + gap + i * (lane + gap);
}

class _TimelineViewState extends State<TimelineView> {
  TimelineDims get _d => widget.dims;
  double _viewStart = 0;
  double? _viewEnd;
  double _width = 1;
  final _hoverX = ValueNotifier<double?>(null);
  bool _dragging = false;
  double _pinchScale = 1;

  /// Segments under the playhead ("labelId/segmentId"); changes only when the playhead crosses a boundary.
  Set<String> _active = const {};

  /// The last time the user moved the view; following pauses for a moment after that.
  DateTime _userViewAt = DateTime.fromMillisecondsSinceEpoch(0);

  List<Thumbnail> _thumbs = const [];

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_onPosition);
    widget.highlightedSegmentId?.addListener(_repaint);
    _thumbs = _sorted(widget.thumbnails);
  }

  @override
  void didUpdateWidget(TimelineView old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) {
      old.position.removeListener(_onPosition);
      widget.position.addListener(_onPosition);
    }
    if (old.highlightedSegmentId != widget.highlightedSegmentId) {
      old.highlightedSegmentId?.removeListener(_repaint);
      widget.highlightedSegmentId?.addListener(_repaint);
    }
    if (old.duration != widget.duration) {
      _viewStart = 0;
      _viewEnd = null;
    }
    if (!identical(old.thumbnails, widget.thumbnails)) _thumbs = _sorted(widget.thumbnails);
    if (!identical(old.labels, widget.labels) || old.showRejected != widget.showRejected) _active = _activeAt();
  }

  @override
  void dispose() {
    widget.position.removeListener(_onPosition);
    widget.highlightedSegmentId?.removeListener(_repaint);
    _hoverX.dispose();
    super.dispose();
  }

  static List<Thumbnail> _sorted(List<Thumbnail> t) => [...t]..sort((a, b) => a.timeSec.compareTo(b.timeSec));

  void _repaint() {
    if (mounted) setState(() {});
  }

  Set<String> _activeAt() {
    final t = widget.position.value;
    return {
      for (final l in widget.labels)
        for (final s in l.visibleSegments(includeRejected: widget.showRejected))
          if (t >= s.start && t < s.end) '${l.id}/${s.id}',
    };
  }

  void _onPosition() {
    var changed = false;
    final active = _activeAt();
    if (!setEquals(active, _active)) {
      _active = active;
      changed = true;
    }
    // Page the zoomed view along with playback (like an editor), unless the user just moved it.
    final t = widget.position.value;
    final g = _geometry(_width);
    final following = (widget.playing?.value ?? false) || _dragging;
    if (following &&
        g.span < widget.duration - 1e-6 &&
        DateTime.now().difference(_userViewAt) > const Duration(seconds: 2) &&
        (t > g.viewEnd - g.span * 0.04 || t < g.viewStart)) {
      final start = (t - g.span * 0.1).clamp(0, math.max(0, widget.duration - g.span)).toDouble();
      _viewStart = start;
      _viewEnd = start + g.span;
      changed = true;
    }
    if (changed && mounted) setState(() {});
  }

  TimelineGeometry _geometry(double width) =>
      TimelineGeometry(duration: widget.duration, width: width, viewStart: _viewStart, viewEnd: _viewEnd);

  bool get _zoomed => _viewEnd != null && (_viewEnd! - _viewStart) < widget.duration - 1e-6;

  void _setView((double, double) view, {bool user = true}) {
    setState(() {
      _viewStart = view.$1;
      _viewEnd = view.$2;
    });
    if (user) _userViewAt = DateTime.now();
  }

  void _zoomBy(double factor, {double? anchorX}) {
    final g = _geometry(_width);
    // Buttons zoom around the playhead when it is visible, else around the centre.
    final t = widget.position.value;
    final x = anchorX ?? (t >= g.viewStart && t <= g.viewEnd ? g.timeToX(t) : _width / 2);
    _setView(g.zoom(factor, x));
  }

  void _fit() => _setView((0, widget.duration));

  (SearchLabel, SegmentResult)? _hit(Offset p, TimelineGeometry g) {
    final lane = ((p.dy - _d.ruler - _d.gap) / (_d.lane + _d.gap)).floor();
    if (lane < 0 || lane >= widget.labels.length) return null;
    final label = widget.labels[lane];
    final t = g.xToTime(p.dx);
    final tolerance = (widget.compact ? 8 : 3) / g.pixelsPerSecond; // fingers are less precise
    for (final s in label.visibleSegments(includeRejected: widget.showRejected)) {
      if (t >= s.start - tolerance && t <= s.end + tolerance) return (label, s);
    }
    return null;
  }

  void _onScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final g = _geometry(_width);
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed) {
      _zoomBy(event.scrollDelta.dy < 0 ? 1.25 : 0.8, anchorX: event.localPosition.dx);
    } else if (g.span < widget.duration) {
      final delta = event.scrollDelta.dx != 0 ? event.scrollDelta.dx : event.scrollDelta.dy;
      _setView(g.pan(delta));
    }
  }

  // Trackpads (macOS) send pan/zoom gestures rather than scroll events.
  void _onPanZoomStart(PointerPanZoomStartEvent e) => _pinchScale = 1;

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent e) {
    final g = _geometry(_width);
    if ((e.scale - _pinchScale).abs() > 1e-3) {
      final factor = e.scale / _pinchScale;
      _pinchScale = e.scale;
      _setView(g.zoom(factor, e.localPosition.dx));
      return;
    }
    final d = e.panDelta;
    final delta = d.dx.abs() >= d.dy.abs() ? -d.dx : -d.dy;
    if (delta != 0 && g.span < widget.duration) _setView(g.pan(delta));
  }

  void _scrubStart(double x) {
    _dragging = true;
    widget.onScrubStart?.call();
    _scrub(x);
  }

  void _scrub(double x) {
    _hoverX.value = x.clamp(0, _width).toDouble();
    final t = _geometry(_width).xToTime(x);
    (widget.onScrub ?? widget.onSeek)(t);
  }

  void _scrubEnd() {
    if (!_dragging) return;
    _dragging = false;
    widget.onScrubEnd?.call();
    if (widget.compact) _hoverX.value = null; // no pointer stays over it on touch screens
  }

  // Touch (compact): one finger scrubs, two pinch to zoom and pan.
  double _scaleBase = 1;
  double? _lastFocalX;
  bool _pinching = false;

  void _onScaleStart(ScaleStartDetails d) {
    _scaleBase = 1;
    _lastFocalX = d.localFocalPoint.dx;
    _pinching = d.pointerCount > 1;
    if (!_pinching) _scrubStart(d.localFocalPoint.dx);
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount > 1) {
      if (!_pinching) {
        _pinching = true;
        _scrubEnd();
      }
      final g = _geometry(_width);
      var view = g.zoom(d.scale / _scaleBase, d.localFocalPoint.dx);
      _scaleBase = d.scale;
      final last = _lastFocalX;
      if (last != null) {
        final moved = TimelineGeometry(
          duration: widget.duration,
          width: _width,
          viewStart: view.$1,
          viewEnd: view.$2,
        ).pan(last - d.localFocalPoint.dx);
        view = moved;
      }
      _lastFocalX = d.localFocalPoint.dx;
      _setView(view);
    } else if (!_pinching) {
      _scrub(d.localFocalPoint.dx);
    }
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (!_pinching) _scrubEnd();
    _pinching = false;
    _lastFocalX = null;
  }

  Thumbnail? _nearestThumb(double t) {
    final list = _thumbs;
    if (list.isEmpty) return null;
    var lo = 0, hi = list.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (list[mid].timeSec < t) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0 && (list[lo - 1].timeSec - t).abs() < (list[lo].timeSec - t).abs()) lo--;
    return list[lo];
  }

  @override
  Widget build(BuildContext context) {
    final lanes = math.max(1, widget.labels.length);
    final height = _d.laneTop(lanes);
    final theme = Theme.of(context);
    final lanesView = SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _d.gutter,
            child: _Gutter(
              dims: _d,
              compact: widget.compact,
              labels: widget.labels,
              title: widget.laneTitle,
              zoomed: _zoomed,
              onZoomIn: () => _zoomBy(1.6),
              onZoomOut: () => _zoomBy(1 / 1.6),
              onFit: _fit,
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                _width = math.max(1, constraints.maxWidth);
                final g = _geometry(_width);
                return Listener(
                  onPointerSignal: _onScroll,
                  onPointerPanZoomStart: _onPanZoomStart,
                  onPointerPanZoomUpdate: _onPanZoomUpdate,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onHover: (e) => _hoverX.value = e.localPosition.dx,
                    onExit: (_) {
                      if (!_dragging) _hoverX.value = null;
                    },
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
                      onHorizontalDragStart: widget.compact ? null : (d) => _scrubStart(d.localPosition.dx),
                      onHorizontalDragUpdate: widget.compact ? null : (d) => _scrub(d.localPosition.dx),
                      onHorizontalDragEnd: widget.compact ? null : (_) => _scrubEnd(),
                      onHorizontalDragCancel: widget.compact ? null : _scrubEnd,
                      onScaleStart: widget.compact ? _onScaleStart : null,
                      onScaleUpdate: widget.compact ? _onScaleUpdate : null,
                      onScaleEnd: widget.compact ? _onScaleEnd : null,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _TimelinePainter(
                                  colors: context.mam,
                                  dims: _d,
                                  geometry: g,
                                  labels: widget.labels,
                                  cuts: widget.cuts,
                                  selectedLabelId: widget.selectedLabelId,
                                  selectedSegmentId: widget.selectedSegmentId,
                                  highlightedSegmentId: widget.highlightedSegmentId?.value,
                                  active: _active,
                                  showRejected: widget.showRejected,
                                  theme: theme,
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _OverlayPainter(
                                  position: widget.position,
                                  hoverX: _hoverX,
                                  geometry: g,
                                  color: context.mam.onair,
                                  hoverColor: context.mam.fgFaint.withValues(alpha: 0.5),
                                ),
                              ),
                            ),
                          ),
                          if (widget.labels.isEmpty && widget.emptyHint.isNotEmpty)
                            Positioned(
                              left: 0,
                              right: 0,
                              top: _d.laneTop(0),
                              height: _d.lane,
                              child: Center(
                                child: Text(
                                  widget.emptyHint,
                                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                ),
                              ),
                            ),
                          ValueListenableBuilder<double?>(
                            valueListenable: _hoverX,
                            builder: (context, hover, _) {
                              if (hover == null) return const SizedBox.shrink();
                              final t = g.xToTime(hover);
                              return Positioned(
                                left: (hover - 70).clamp(0, math.max(0, _width - 140)).toDouble(),
                                bottom: height + 6,
                                child: IgnorePointer(
                                  child: _HoverCard(time: t, thumbnail: _nearestThumb(t)),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
    final marks = widget.marks;
    if (marks == null) return lanesView;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: _d.gutter,
              child: widget.compact
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(left: 4, right: 6),
                      child: Text(
                        widget.marksTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(color: context.mam.fgFaint),
                      ),
                    ),
            ),
            Expanded(child: marks(_viewStart, _viewEnd ?? widget.duration)),
          ],
        ),
        lanesView,
      ],
    );
  }
}

/// Lane names and the zoom buttons, left of the lanes.
class _Gutter extends StatelessWidget {
  const _Gutter({
    required this.dims,
    required this.compact,
    required this.labels,
    required this.title,
    required this.zoomed,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFit,
  });

  final TimelineDims dims;

  /// Colour dots only (the lane names are in the script and search tabs).
  final bool compact;
  final List<SearchLabel> labels;
  final String Function(SearchLabel)? title;
  final bool zoomed;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onFit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget button(IconData icon, String tip, VoidCallback? onTap) => IconButton(
      tooltip: tip,
      onPressed: onTap,
      icon: Icon(icon, size: 15),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 26, height: 22),
      color: muted,
    );
    if (compact) {
      return Stack(
        children: [
          for (final (i, label) in labels.indexed)
            Positioned(
              left: 0,
              top: dims.laneTop(i) + (dims.lane - 8) / 2,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: LabelPalette.of(label.colorIndex).withValues(alpha: label.visible ? 1 : 0.4),
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      );
    }
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          height: dims.ruler,
          child: Row(
            children: [
              button(Icons.remove_rounded, l10n.timelineZoomOut, zoomed ? onZoomOut : null),
              button(Icons.add_rounded, l10n.timelineZoomIn, onZoomIn),
              button(Icons.fit_screen_outlined, l10n.timelineFit, zoomed ? onFit : null),
            ],
          ),
        ),
        for (final (i, label) in labels.indexed)
          Positioned(
            left: 0,
            right: Gap.sm,
            top: dims.laneTop(i),
            height: dims.lane,
            child: Tooltip(
              message: title?.call(label) ?? label.query,
              waitDuration: const Duration(milliseconds: 500),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: LabelPalette.of(label.colorIndex).withValues(alpha: label.visible ? 1 : 0.4),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title?.call(label) ?? label.query,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(color: muted, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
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
    required this.dims,
    required this.geometry,
    required this.labels,
    required this.cuts,
    required this.selectedLabelId,
    required this.selectedSegmentId,
    required this.highlightedSegmentId,
    required this.active,
    required this.showRejected,
    required this.theme,
    required this.colors,
  });

  /// The web timeline's colours (ruler, lanes), shared with the marks row above.
  final MamColors colors;
  final TimelineDims dims;
  final TimelineGeometry geometry;
  final List<SearchLabel> labels;
  final List<double> cuts;
  final String? selectedLabelId;
  final String? selectedSegmentId;
  final String? highlightedSegmentId;
  final Set<String> active;
  final bool showRejected;
  final ThemeData theme;

  @override
  void paint(Canvas canvas, Size size) {
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final g = geometry;

    // Ruler
    final tickPaint = Paint()..color = colors.lineStrong;
    for (final t in g.ticks()) {
      final x = g.timeToX(t);
      canvas.drawLine(Offset(x, dims.ruler - 6), Offset(x, dims.ruler), tickPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: formatClock(t),
          style: MamType.mono(size: 9.5, color: colors.fgFaint),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final lx = x + 3 + tp.width > size.width ? x - 3 - tp.width : x + 3;
      tp.paint(canvas, Offset(lx, 2));
    }
    canvas.drawLine(Offset(0, dims.ruler), Offset(size.width, dims.ruler), tickPaint);

    // Lane backgrounds
    final lanes = math.max(1, labels.length);
    final laneBg = Paint()..color = colors.mediaBg;
    for (var i = 0; i < lanes; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, dims.laneTop(i), size.width, dims.lane), const Radius.circular(5)),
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
      canvas.drawLine(Offset(x, dims.ruler + 2), Offset(x, size.height), cutPaint);
    }

    final outline = Paint()
      ..color = scheme.onSurface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    // Segments per lane
    for (var i = 0; i < labels.length; i++) {
      final label = labels[i];
      final color = LabelPalette.of(label.colorIndex);
      final top = dims.laneTop(i);
      final laneRect = Rect.fromLTWH(0, top, size.width, dims.lane);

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
        final rect = Rect.fromLTRB(x0, top + 2, x1, top + dims.lane - 2);
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));
        final rejected = s.status == SegmentStatus.rejected;
        final wrong = label.feedback[s.id] == false;
        final isActive = active.contains('${label.id}/${s.id}');
        final base = rejected || wrong ? muted.withValues(alpha: 0.35) : color;
        final alpha = rejected ? 1.0 : (isActive ? 1.0 : 0.45 + 0.55 * s.displayConfidence.clamp(0, 1));
        if (isActive && !rejected) {
          // Soft glow around what is playing now.
          canvas.drawRRect(
            rrect.inflate(2),
            Paint()
              ..color = color.withValues(alpha: 0.35)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
          );
        }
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
        final selected = s.id == selectedSegmentId && label.id == selectedLabelId;
        if (selected || s.id == highlightedSegmentId) canvas.drawRRect(rrect.inflate(1.5), outline);
      }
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
      old.highlightedSegmentId != highlightedSegmentId ||
      old.active != active ||
      old.showRejected != showRejected ||
      old.dims != dims ||
      old.theme != theme;
}

/// Playhead and hover line: repaints on its own every frame without touching the lanes.
class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.position,
    required this.hoverX,
    required this.geometry,
    required this.color,
    required this.hoverColor,
  }) : super(repaint: Listenable.merge([position, hoverX]));

  final ValueListenable<double> position;
  final ValueListenable<double?> hoverX;
  final TimelineGeometry geometry;
  final Color color;
  final Color hoverColor;

  @override
  void paint(Canvas canvas, Size size) {
    final hx = hoverX.value;
    if (hx != null) canvas.drawLine(Offset(hx, 0), Offset(hx, size.height), Paint()..color = hoverColor);

    final t = position.value;
    if (t < geometry.viewStart || t > geometry.viewEnd) return;
    final x = geometry.timeToX(t);
    canvas.drawLine(
      Offset(x, 4),
      Offset(x, size.height),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
    final head = Path()
      ..moveTo(x - 6, 0)
      ..lineTo(x + 6, 0)
      ..lineTo(x + 6, 5)
      ..lineTo(x, 10)
      ..lineTo(x - 6, 5)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_OverlayPainter old) =>
      old.geometry.viewStart != geometry.viewStart ||
      old.geometry.viewEnd != geometry.viewEnd ||
      old.geometry.width != geometry.width ||
      old.color != color ||
      old.position != position;
}
