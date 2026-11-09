import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../domain/services/media_player.dart';
import '../../../shared/widgets/native_menu.dart';
import 'mark_owner.dart';
import 'cloud_marks.dart';

/// The part of a mark under the pointer: a trim's body or one of its edges, or a marker.
enum _Part { body, start, end, marker }

class _Hit {
  const _Hit(this.mark, this.part);
  final CloudMark mark;
  final _Part part;
}

enum _TimelineAction { goHere, markerHere, markInHere, markOutHere, copyTime }

/// The video's timeline under the player, as an editor shows it:
/// - a minimal ruler, trims as bars and markers as flags, the playhead, a pending In;
/// - hovering shows the timecode there, or a mark's name, times, length and note;
/// - clicking or dragging empty space seeks; trims move by their body and resize by their
///   edges, markers move, each snapped to frames and saved when let go;
/// - the cursor tells what a drag would do, and right-click offers what fits the spot.
class MarkTimeline extends ConsumerStatefulWidget {
  const MarkTimeline({
    super.key,
    required this.owner,
    required this.marks,
    required this.duration,
    required this.position,
    required this.fps,
    required this.onSeek,
    this.player,
    this.pendingIn,
    this.outPoint,
    this.viewStart = 0,
    this.viewEnd,
    this.showRuler = true,
    this.onMarkIn,
    this.onMarkOut,
    this.onMarker,
  });

  final MarkOwner owner;
  final List<CloudMark> marks;
  final double duration;
  final double position;
  final double fps;
  final ValueChanged<double> onSeek;
  final MediaPlayer? player;
  final double? pendingIn;

  /// An Out point set before the trim is made (the cued range runs In → Out, else In →
  /// playhead).
  final double? outPoint;

  /// The part of the video shown (a zoomed timeline around it); all of it by default.
  final double viewStart;
  final double? viewEnd;

  /// Without its ruler when it sits in a timeline that has one.
  final bool showRuler;

  /// How far the lanes move up without the ruler.
  double get _shift => showRuler ? 0 : markerTop - 2;

  /// From the menu: In at a time, the trim's Out at a time, a marker at a time.
  final ValueChanged<double>? onMarkIn;
  final ValueChanged<double>? onMarkOut;
  final ValueChanged<double>? onMarker;

  // The web's timeline: a ruler, a lane of marker diamonds, a lane of trim bars.
  static const rulerHeight = 18.0;
  static const markerTop = 20.0;
  static const markerHeight = 12.0;
  static const laneTop = 34.0;
  static const laneHeight = 18.0;
  static const height = laneTop + laneHeight + 2;

  @override
  ConsumerState<MarkTimeline> createState() => _MarkTimelineState();
}

class _MarkTimelineState extends ConsumerState<MarkTimeline> {
  final _link = LayerLink();
  final _tip = OverlayPortalController();

  double _width = 1;
  Offset? _hover;
  _Hit? _hoverHit;

  _Hit? _drag;
  CloudMark? _preview;
  double _grab = 0;
  bool _scrubbing = false;

  /// Moved or resized here, saved but not read back yet.
  final _saved = <int, CloudMark>{};

  double get _duration => math.max(widget.duration, 0.001);
  double get _from => widget.viewStart.clamp(0.0, _duration);
  double get _span => math.max((widget.viewEnd ?? _duration).clamp(0.0, _duration) - _from, 0.001);
  double _x(double t) => ((t - _from) / _span) * _width;
  double _t(double x) => (_from + (x / _width) * _span).clamp(0.0, _duration);
  double _snap(double t) => (t * widget.fps).round() / widget.fps;
  double get _frame => 1 / math.max(widget.fps, 1);

  /// The marks as shown: the one being dragged as it moves, saved ones until read back.
  List<CloudMark> get _marks => [
    for (final m in widget.marks)
      if (_preview != null && _preview!.id == m.id) _preview! else _saved[m.id] ?? m,
  ];

  @override
  void didUpdateWidget(MarkTimeline old) {
    super.didUpdateWidget(old);
    // What the server now has replaces what was shown while saving.
    if (old.marks != widget.marks) _saved.clear();
  }

  // ---- what is where ---------------------------------------------------------------------

  _Hit? _hitAt(Offset p) {
    if (p.dy + widget._shift < MarkTimeline.rulerHeight) return null;
    final marks = _marks;
    for (final m in marks.reversed.where((m) => m.marker)) {
      if ((p.dx - _x(m.start)).abs() <= 6) return _Hit(m, _Part.marker);
    }
    final trims = marks.where((m) => !m.marker).toList()..sort((a, b) => a.duration.compareTo(b.duration));
    for (final m in trims) {
      final a = _x(m.start), b = _x(m.end);
      if ((p.dx - a).abs() <= 5 && b - a > 8) return _Hit(m, _Part.start);
      if ((p.dx - b).abs() <= 5 && b - a > 8) return _Hit(m, _Part.end);
    }
    for (final m in trims) {
      if (p.dx >= _x(m.start) - 1 && p.dx <= _x(m.end) + 1) return _Hit(m, _Part.body);
    }
    return null;
  }

  MouseCursor get _cursor {
    if (_drag != null) {
      return _drag!.part == _Part.start || _drag!.part == _Part.end
          ? SystemMouseCursors.resizeLeftRight
          : SystemMouseCursors.grabbing;
    }
    if (_scrubbing) return SystemMouseCursors.resizeLeftRight;
    return switch (_hoverHit?.part) {
      _Part.start || _Part.end => SystemMouseCursors.resizeLeftRight,
      _Part.body || _Part.marker => SystemMouseCursors.grab,
      null => SystemMouseCursors.precise,
    };
  }

  void _setHover(Offset? p) {
    setState(() {
      _hover = p;
      _hoverHit = p == null ? null : _hitAt(p);
    });
    if (p == null && _drag == null) {
      _tip.hide();
    } else {
      _tip.show();
    }
  }

  // ---- dragging --------------------------------------------------------------------------

  void _dragStart(DragStartDetails d) {
    final hit = _hitAt(d.localPosition);
    if (hit == null) {
      _scrubbing = true;
      widget.onSeek(_t(d.localPosition.dx));
      setState(() {});
      return;
    }
    setState(() {
      _drag = hit;
      _preview = hit.mark;
      _grab = _t(d.localPosition.dx) - hit.mark.start;
    });
    _tip.show();
  }

  void _dragUpdate(DragUpdateDetails d) {
    final t = _t(d.localPosition.dx);
    setState(() => _hover = d.localPosition);
    if (_scrubbing) {
      widget.onSeek(t);
      return;
    }
    final hit = _drag;
    if (hit == null) return;
    final m = hit.mark;
    final frame = _frame;
    final next = switch (hit.part) {
      _Part.body => () {
        final length = m.end - m.start;
        final start = _snap((t - _grab).clamp(0.0, math.max(0.0, _duration - length)));
        return _with(m, start: start, end: start + length);
      }(),
      _Part.start => _with(m, start: _snap(t.clamp(0.0, m.end - frame))),
      _Part.end => _with(m, end: _snap(t.clamp(m.start + frame, _duration))),
      _Part.marker => _with(m, start: _snap((t - _grab).clamp(0.0, _duration))),
    };
    setState(() => _preview = next);
  }

  Future<void> _dragEnd([DragEndDetails? _]) async {
    if (_scrubbing) {
      setState(() => _scrubbing = false);
      return;
    }
    final hit = _drag, moved = _preview;
    setState(() {
      _drag = null;
      _preview = null;
    });
    if (_hover == null) _tip.hide();
    if (hit == null || moved == null) return;
    final m = hit.mark;
    if (moved.start == m.start && moved.end == m.end) return;
    // The frame where the changed edge now is.
    widget.onSeek(hit.part == _Part.end ? moved.end : moved.start);
    setState(() => _saved[m.id] = moved);
    final messenger = ScaffoldMessenger.of(context);
    final error = await saveMarkOf(ref, widget.owner, moved);
    if (!mounted) return;
    if (error != null) {
      setState(() => _saved.remove(m.id));
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
  }

  static CloudMark _with(CloudMark m, {double? start, double? end}) => CloudMark(
    id: m.id,
    name: m.name,
    start: start ?? m.start,
    end: m.marker ? 0 : end ?? m.end,
    description: m.description,
    marker: m.marker,
  );

  // ---- right-click -----------------------------------------------------------------------

  Future<void> _menu(TapUpDetails d) async {
    final l10n = context.l10n;
    final hit = _hitAt(d.localPosition);
    final t = _snap(_t(d.localPosition.dx));
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final at = overlay.globalToLocal(d.globalPosition);
    final position = RelativeRect.fromRect(at & const Size(1, 1), Offset.zero & overlay.size);
    _tip.hide();
    if (hit != null) {
      final m = hit.mark;
      final action = await showMenu<MarkAction>(
        context: context,
        position: position,
        items: [
          NativeMenuItem(
            value: MarkAction.go,
            icon: m.marker ? Icons.my_location_rounded : Icons.play_arrow_rounded,
            label: m.marker ? l10n.markGoTo : l10n.markPlay,
          ),
          if (!m.marker)
            NativeMenuItem(value: MarkAction.goOut, icon: Icons.last_page_rounded, label: l10n.markGoToOut),
          NativeMenuItem(value: MarkAction.edit, icon: Icons.edit_outlined, label: l10n.markEdit),
          NativeMenuItem(value: MarkAction.copy, icon: Icons.content_copy_rounded, label: l10n.copyTimecode),
          if (!m.marker && widget.owner.inCloud)
            NativeMenuItem(value: MarkAction.newAsset, icon: Icons.library_add_outlined, label: l10n.markNewAsset),
          NativeMenu.divider,
          NativeMenuItem(
            value: MarkAction.delete,
            icon: Icons.delete_outline_rounded,
            label: l10n.delete,
            destructive: true,
          ),
        ],
      );
      if (action == null || !mounted) return;
      await runMarkAction(
        context,
        ref,
        owner: widget.owner,
        mark: m,
        action: action,
        fps: widget.fps,
        duration: widget.duration,
        player: widget.player,
      );
      return;
    }
    final pending = widget.pendingIn;
    final time = timecode(t, widget.fps);
    final action = await showMenu<_TimelineAction>(
      context: context,
      position: position,
      items: [
        NativeMenuItem(value: _TimelineAction.goHere, icon: Icons.my_location_rounded, label: l10n.markGoHere(time)),
        NativeMenu.divider,
        if (widget.onMarker != null)
          NativeMenuItem(value: _TimelineAction.markerHere, icon: Icons.flag_rounded, label: l10n.markMarkerHere),
        if (pending == null && widget.onMarkIn != null && t < _duration - _frame)
          NativeMenuItem(value: _TimelineAction.markInHere, icon: Icons.first_page_rounded, label: l10n.markInHere),
        if (pending != null && widget.onMarkOut != null && t >= pending + _frame)
          NativeMenuItem(value: _TimelineAction.markOutHere, icon: Icons.last_page_rounded, label: l10n.markOutHere),
        NativeMenu.divider,
        NativeMenuItem(value: _TimelineAction.copyTime, icon: Icons.content_copy_rounded, label: l10n.copyTimecode),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _TimelineAction.goHere:
        widget.onSeek(t);
      case _TimelineAction.markerHere:
        widget.onMarker?.call(t);
      case _TimelineAction.markInHere:
        widget.onMarkIn?.call(t);
      case _TimelineAction.markOutHere:
        widget.onMarkOut?.call(t);
      case _TimelineAction.copyTime:
        await Clipboard.setData(ClipboardData(text: time));
    }
  }

  // ---- the tooltip -----------------------------------------------------------------------

  Widget _tooltip(BuildContext context) {
    final p = _hover;
    if (p == null && _drag == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final fps = widget.fps;
    final hit = _drag != null && _preview != null ? _Hit(_preview!, _drag!.part) : _hoverHit;
    final x = hit != null && _drag != null
        ? _x(hit.part == _Part.end ? hit.mark.end : hit.mark.start)
        : (p?.dx ?? 0).clamp(0.0, _width);
    final lines = <Widget>[];
    final muted = theme.textTheme.labelSmall?.copyWith(color: Colors.white70, fontFeatures: _tabular);
    final strong = theme.textTheme.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600);
    if (hit == null) {
      lines.add(Text(timecode(_snap(_t(x)), fps), style: strong?.copyWith(fontFeatures: _tabular)));
    } else {
      final m = hit.mark;
      lines.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              m.marker ? Icons.flag_rounded : Icons.content_cut_rounded,
              size: 13,
              color: m.marker ? markerColor : trimColor,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(m.name, style: strong, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
      lines.add(
        Text(
          m.marker
              ? timecode(m.start, fps)
              : '${timecode(m.start, fps)} → ${timecode(m.end, fps)} · ${timecode(m.duration, fps)}',
          style: muted,
        ),
      );
      if (m.description.trim().isNotEmpty) {
        lines.add(
          Text(
            m.description.trim(),
            style: muted?.copyWith(fontFeatures: const []),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        );
      }
      if (_drag == null) {
        lines.add(
          Text(switch (hit.part) {
            _Part.body || _Part.marker => l10n.markHintMove,
            _Part.start || _Part.end => l10n.markHintResize,
          }, style: muted?.copyWith(fontFeatures: const [], color: Colors.white54)),
        );
      }
    }
    // Kept inside the timeline's width (left, centred or right of the spot).
    final edge = x < 90
        ? Alignment.bottomLeft
        : x > _width - 90
        ? Alignment.bottomRight
        : Alignment.bottomCenter;
    // Loose constraints (the overlay's are the whole window), placed by the link.
    return Align(
      alignment: Alignment.topLeft,
      child: CompositedTransformFollower(
        link: _link,
        targetAnchor: Alignment.topLeft,
        followerAnchor: edge,
        offset: Offset(x, -4),
        child: IgnorePointer(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xF21C1C1E),
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: lines,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _tabular = [FontFeature.tabularFigures()];

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _tip,
      overlayChildBuilder: _tooltip,
      child: CompositedTransformTarget(
        link: _link,
        child: LayoutBuilder(
          builder: (context, c) {
            _width = math.max(c.maxWidth, 1);
            return MouseRegion(
              cursor: _cursor,
              onEnter: (e) => _setHover(e.localPosition),
              onHover: (e) => _setHover(e.localPosition),
              onExit: (_) => _setHover(null),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // A drag counts from where the button went down (not where it was
                // recognised, a few pixels on): a mark moves exactly as far as the pointer.
                dragStartBehavior: DragStartBehavior.down,
                onTapUp: (d) => widget.onSeek(_t(d.localPosition.dx)),
                onSecondaryTapUp: (d) => unawaited(_menu(d)),
                onHorizontalDragStart: _dragStart,
                onHorizontalDragUpdate: _dragUpdate,
                onHorizontalDragEnd: (d) => unawaited(_dragEnd(d)),
                onHorizontalDragCancel: () => unawaited(_dragEnd()),
                child: Semantics(
                  label: context.l10n.markTimeline,
                  value: timecode(widget.position, widget.fps),
                  child: CustomPaint(
                    size: Size(_width, MarkTimeline.height - widget._shift),
                    painter: _TimelinePainter(
                      marks: _marks,
                      from: _from,
                      span: _span,
                      duration: _duration,
                      position: widget.position,
                      pendingIn: widget.pendingIn,
                      outPoint: widget.outPoint,
                      hoverX: _drag == null && _hoverHit == null ? _hover?.dx : null,
                      active: _drag?.mark.id ?? _hoverHit?.mark.id,
                      colors: context.mam,
                      shift: widget._shift,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter({
    required this.marks,
    required this.from,
    required this.span,
    required this.duration,
    required this.position,
    required this.pendingIn,
    required this.outPoint,
    required this.hoverX,
    required this.active,
    required this.colors,
    required this.shift,
  });

  /// The lanes drawn this far up, without the ruler (0: with it).
  final double shift;
  final List<CloudMark> marks;
  final double from;
  final double span;
  final double duration;
  final double position;
  final double? pendingIn;
  final double? outPoint;
  final double? hoverX;
  final int? active;
  final MamColors colors;

  static const _steps = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200];

  @override
  void paint(Canvas canvas, Size size) {
    final c = colors;
    double x(double t) => (t - from) / span * size.width;
    const ruler = MarkTimeline.rulerHeight;
    const mTop = MarkTimeline.markerTop, mH = MarkTimeline.markerHeight;
    const top = MarkTimeline.laneTop, lane = MarkTimeline.laneHeight;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(0, -shift);

    // The ruler: a labelled tick every [step] (about 80 px apart), small ones between.
    final step = _steps.firstWhere((s) => s / span * size.width >= 80, orElse: () => _steps.last).toDouble();
    final minor = step >= 10 ? step / 5 : step / 2;
    final tickPaint = Paint()
      ..color = c.lineStrong
      ..strokeWidth = 1;
    final label = MamType.mono(size: 9.5, color: c.fgFaint);
    for (var t = (from / minor).floor() * minor; shift == 0 && t <= from + span + 1e-6; t += minor) {
      if (t < 0) continue;
      final dx = x(t).roundToDouble() + 0.5;
      final major = (t / step - (t / step).roundToDouble()).abs() < 1e-6;
      canvas.drawLine(Offset(dx, major ? ruler - 7 : ruler - 4), Offset(dx, ruler), tickPaint);
      if (major && t > 0) {
        final text = TextPainter(
          text: TextSpan(text: formatClock(t), style: label),
          textDirection: TextDirection.ltr,
        )..layout();
        if (dx + 3 + text.width < size.width) text.paint(canvas, Offset(dx + 3, 0));
      }
    }
    if (shift == 0) {
      canvas.drawLine(const Offset(0, ruler + 0.5), Offset(size.width, ruler + 0.5), Paint()..color = c.line);
    }

    // The lanes.
    final laneBg = Paint()..color = c.mediaBg;
    canvas
      ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, mTop, size.width, mH), const Radius.circular(3)), laneBg)
      ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, top, size.width, lane), const Radius.circular(3)), laneBg);

    // The cued range: In to Out (or to the playhead while it is being chosen).
    if (pendingIn != null) {
      final a = x(pendingIn!), b = x(outPoint ?? position);
      canvas.drawRect(
        Rect.fromLTRB(math.min(a, b), mTop, math.max(a, b), top + lane),
        Paint()..color = c.cued.withValues(alpha: 0.18),
      );
      final edge = Paint()
        ..color = c.cued
        ..strokeWidth = 2;
      canvas
        ..drawLine(Offset(a, mTop - 2), Offset(a, top + lane), edge)
        ..drawRect(Rect.fromLTWH(a, mTop - 2, 5, 4), edge);
      if (outPoint != null) {
        canvas
          ..drawLine(Offset(b, mTop - 2), Offset(b, top + lane), edge)
          ..drawRect(Rect.fromLTWH(b - 5, mTop - 2, 5, 4), edge);
      }
    }

    for (final m in marks.where((m) => !m.marker)) {
      final a = x(m.start), b = math.max(x(m.end), a + 3);
      final on = m.id == active;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(a, top + 2, b, top + lane - 2), const Radius.circular(3)),
        Paint()..color = c.typeVideo.withValues(alpha: on ? 0.95 : 0.6),
      );
      if (on && b - a > 12) {
        // The edges that resize it.
        final grip = Paint()..color = Colors.white.withValues(alpha: 0.9);
        for (final gx in [a + 2, b - 4.5]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(gx, top + 5, 2.5, lane - 10), const Radius.circular(1)),
            grip,
          );
        }
      }
      if (b - a > 40) {
        final text = TextPainter(
          text: TextSpan(
            text: m.name,
            style: TextStyle(color: c.isDark ? Colors.black : Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
          ),
          maxLines: 1,
          ellipsis: '…',
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: b - a - 12);
        text.paint(canvas, Offset(a + 6, top + (lane - text.height) / 2));
      }
    }
    for (final m in marks.where((m) => m.marker)) {
      final dx = x(m.start);
      final on = m.id == active;
      final r = on ? 6.0 : 5.0;
      const cy = mTop + mH / 2;
      canvas.drawPath(
        Path()
          ..moveTo(dx, cy - r)
          ..lineTo(dx + r, cy)
          ..lineTo(dx, cy + r)
          ..lineTo(dx - r, cy)
          ..close(),
        Paint()..color = c.warn,
      );
      if (on) {
        canvas.drawLine(
          Offset(dx, cy + r),
          Offset(dx, top + lane),
          Paint()
            ..color = c.warn.withValues(alpha: 0.6)
            ..strokeWidth = 1,
        );
      }
    }

    // Where the pointer is (seeking there on a click).
    if (hoverX != null) {
      canvas.drawLine(
        Offset(hoverX!, 0),
        Offset(hoverX!, top + lane),
        Paint()
          ..color = c.fgFaint.withValues(alpha: 0.5)
          ..strokeWidth = 1,
      );
    }

    // The on-air playhead: a line with a small head on the ruler.
    final p = x(position);
    final head = Paint()..color = c.onair;
    canvas
      ..drawPath(
        Path()
          ..moveTo(p - 5, ruler - 7)
          ..lineTo(p + 5, ruler - 7)
          ..lineTo(p, ruler)
          ..close(),
        head,
      )
      ..drawLine(Offset(p, ruler), Offset(p, top + lane + 2), head..strokeWidth = 1.5)
      ..restore();
  }

  @override
  bool shouldRepaint(_TimelinePainter old) =>
      old.position != position ||
      old.marks != marks ||
      old.pendingIn != pendingIn ||
      old.outPoint != outPoint ||
      old.duration != duration ||
      old.from != from ||
      old.span != span ||
      old.hoverX != hoverX ||
      old.active != active ||
      old.colors != colors ||
      old.shift != shift;
}
