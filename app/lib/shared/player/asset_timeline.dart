import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_models.dart' show CloudMark;
import '../ui/lucide_icons.dart';
import '../widgets/menu_entries.dart';
import 'player_parts.dart';

/// Labelled tick spacing (seconds) giving at least ~96 px between labels.
double _tickStep(double pxPerSecond) {
  const steps = [1 / 25, 0.2, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600];
  return steps.firstWhere((s) => s * pxPerSecond >= 96, orElse: () => 3600).toDouble();
}

/// Ruler labels: whole seconds read as HH:MM:SS; below a second the frames are shown.
String _rulerLabel(double s, double step, double fps) =>
    step >= 1 ? timecode(s, fps).substring(0, 8) : timecode(s, fps);

const _maxZoom = 60.0;
const _gutter = 64.0;
const _laneRow = 14.0;

/// An item of an extra lane (a person on screen, a line of text, a spoken sentence).
@immutable
class TimelineLaneItem {
  const TimelineLaneItem({
    required this.id,
    required this.start,
    required this.end,
    required this.label,
    required this.color,
    this.title,
  });
  final Object id;
  final double start;
  final double end;
  final String label;
  final Color color;
  final String? title;
}

/// An extra row under the trims (people on screen, text in picture …); items seek on click.
@immutable
class TimelineLane {
  const TimelineLane({required this.id, required this.label, required this.items, this.menu});
  final String id;
  final String label;
  final List<TimelineLaneItem> items;

  /// Extra right-click entries for an item of this lane.
  final List<MenuEntry> Function(TimelineLaneItem item)? menu;
}

/// Packs items into as few rows as needed so overlapping ones sit one above the other.
({List<(TimelineLaneItem, int)> placed, int rows}) _packRows(List<TimelineLaneItem> items) {
  final ends = <double>[];
  final sorted = [...items]..sort((a, b) => a.start.compareTo(b.start));
  final placed = <(TimelineLaneItem, int)>[];
  for (final item in sorted) {
    var row = ends.indexWhere((end) => end <= item.start);
    if (row < 0) {
      ends.add(0);
      row = ends.length - 1;
    }
    ends[row] = item.end + 0.05;
    placed.add((item, row));
  }
  return (placed: placed, rows: math.max(1, ends.length));
}

double _laneHeight(int rows) => math.max(32, 8 + rows * _laneRow);

/// Editing-style timeline under the player (the web's `AssetTimeline`): timecode ruler, marker
/// and trim lanes, extra lanes, the in / out range and the playhead. Click or drag to scrub;
/// drag the amber handles to adjust in and out frame by frame; Ctrl/⌘ + wheel (or a pinch)
/// zooms around the pointer; double-click a mark to edit it.
class AssetTimeline extends StatefulWidget {
  const AssetTimeline({
    super.key,
    required this.duration,
    required this.fps,
    required this.time,
    required this.marks,
    required this.inPoint,
    required this.outPoint,
    required this.onSeek,
    required this.onSelectMark,
    this.selectedMark,
    this.onEditMark,
    this.onInPoint,
    this.onOutPoint,
    this.lanes = const [],
    this.markMenu,
    this.bodyMenu,
  });

  final double duration;
  final double fps;
  final ValueListenable<double> time;
  final List<CloudMark> marks;
  final double? inPoint;
  final double? outPoint;
  final int? selectedMark;
  final ValueChanged<double> onSeek;
  final ValueChanged<CloudMark> onSelectMark;
  final ValueChanged<CloudMark>? onEditMark;
  final ValueChanged<double>? onInPoint;
  final ValueChanged<double>? onOutPoint;
  final List<TimelineLane> lanes;

  /// Right-click menu of a marker or trim (the same as in the lists).
  final List<MenuEntry> Function(CloudMark mark)? markMenu;

  /// Right-click on empty timeline: what to do at that time (the timeline adds zoom).
  final List<MenuEntry> Function(double seconds)? bodyMenu;

  @override
  State<AssetTimeline> createState() => _AssetTimelineState();
}

class _AssetTimelineState extends State<AssetTimeline> {
  final _scroll = ScrollController();
  double _viewport = 800;
  double _zoom = 1;
  double? _hover;

  double get _total => math.max(1, widget.duration);
  double get _width => math.max(_viewport, _viewport * _zoom);
  double get _pps => _width / _total;
  double _x(double s) => (s * _pps).clamp(0.0, _width);
  double _snap(double s) => (s * widget.fps).round() / widget.fps;
  double _timeAt(double localX) => _snap((localX / _pps).clamp(0.0, _total));

  @override
  void initState() {
    super.initState();
    widget.time.addListener(_follow);
  }

  @override
  void didUpdateWidget(AssetTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.time != widget.time) {
      oldWidget.time.removeListener(_follow);
      widget.time.addListener(_follow);
    }
  }

  @override
  void dispose() {
    widget.time.removeListener(_follow);
    _scroll.dispose();
    super.dispose();
  }

  /// Keeps the playhead in view while zoomed in and playing.
  void _follow() {
    if (_zoom == 1 || !_scroll.hasClients) return;
    final px = _x(widget.time.value);
    final left = _scroll.offset;
    if (px < left || px > left + _viewport - 24) {
      _scroll.jumpTo((px - _viewport / 3).clamp(0.0, _scroll.position.maxScrollExtent));
    }
  }

  /// Zooms keeping the time under [anchorPx] (viewport pixels) in place.
  void _zoomTo(double next, [double? anchorPx]) {
    final anchor = anchorPx ?? _viewport / 2;
    final z = next.clamp(1.0, _maxZoom);
    final at = ((_scroll.hasClients ? _scroll.offset : 0) + anchor) / _pps;
    setState(() => _zoom = z);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(
        (at * (math.max(_viewport, _viewport * z) / _total) - anchor).clamp(0.0, _scroll.position.maxScrollExtent),
      );
    });
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance;
    if (!(keys.isControlPressed || keys.isMetaPressed)) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (event) {
      final s = event as PointerScrollEvent;
      _zoomTo(_zoom * (s.scrollDelta.dy < 0 ? 1.25 : 0.8), s.localPosition.dx);
    });
  }

  double _pinchFrom = 1;

  List<MenuEntry> _bodyEntries(double s) {
    final l10n = context.l10n;
    return [
      MenuHeading(timecode(s, widget.fps)),
      ...?widget.bodyMenu?.call(s),
      if (widget.bodyMenu == null)
        MenuItem(label: l10n.timelinePlayFromHere, icon: LucideIcons.play, onSelect: () => widget.onSeek(s)),
      const MenuSeparator(),
      MenuItem(
        label: l10n.timelineZoomInHere,
        icon: LucideIcons.zoomIn,
        enabled: _zoom < _maxZoom,
        onSelect: () => _zoomTo(_zoom * 2, _x(s) - (_scroll.hasClients ? _scroll.offset : 0)),
      ),
      MenuItem(
        label: l10n.timelineZoomOut,
        icon: LucideIcons.zoomOut,
        enabled: _zoom > 1,
        onSelect: () => _zoomTo(_zoom / 2),
      ),
      MenuItem(
        label: l10n.timelineFitClip,
        icon: LucideIcons.maximize,
        enabled: _zoom != 1,
        onSelect: () => _zoomTo(1),
      ),
    ];
  }

  /// People and text items: play, use the range as in / out, copy the times.
  List<MenuEntry> _laneEntries(TimelineLaneItem item, TimelineLane lane) {
    final l10n = context.l10n;
    final fps = widget.fps;
    return [
      MenuHeading(item.label),
      MenuItem(label: l10n.timelinePlayFromHere, icon: LucideIcons.play, onSelect: () => widget.onSeek(item.start)),
      if (widget.onInPoint != null && widget.onOutPoint != null && item.end > item.start)
        MenuItem(
          label: l10n.timelineUseAsInOut,
          icon: LucideIcons.scissors,
          onSelect: () {
            widget.onInPoint!(item.start);
            widget.onOutPoint!(item.end);
            widget.onSeek(item.start);
          },
        ),
      MenuItem(
        label: l10n.copyTimecode,
        icon: LucideIcons.copy,
        onSelect: () => unawaited(
          Clipboard.setData(
            ClipboardData(
              text: item.end > item.start
                  ? '${timecode(item.start, fps)} - ${timecode(item.end, fps)}'
                  : timecode(item.start, fps),
            ),
          ),
        ),
      ),
      if (lane.menu != null) ...[const MenuSeparator(), ...lane.menu!(item)],
    ];
  }

  /// Dragging an in / out handle moves the mark and shows that frame in the player.
  void _dragHandle(bool isIn, double localX) {
    final s = _timeAt(localX);
    if (isIn) {
      if (widget.outPoint != null && s >= widget.outPoint!) return;
      widget.onInPoint?.call(s);
    } else {
      if (widget.inPoint != null && s <= widget.inPoint!) return;
      widget.onOutPoint?.call(s);
    }
    widget.onSeek(s);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final fps = widget.fps;
    final markers = widget.marks.where((m) => m.marker).toList();
    final trims = widget.marks.where((m) => !m.marker).toList();
    final inP = widget.inPoint, outP = widget.outPoint;
    final screen = MediaQuery.sizeOf(context).width;
    final packed = [for (final lane in widget.lanes) (lane: lane, pack: _packRows(lane.items))];
    final lanesHeight = packed.fold(0.0, (n, l) => n + _laneHeight(l.pack.rows));
    final label = MamType.label(context);
    final xs = TextStyle(fontSize: 11, color: c.fg);

    final header = Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: ClipRow(
        children: [
          Text(l10n.timelineTitle, style: label),
          if (screen >= 1280) ...[
            const SizedBox(width: 12),
            Text(
              l10n.timelineCounts('${markers.length}', '${trims.length}'),
              style: MamType.mono(size: 11, color: c.fgFaint),
            ),
          ],
          if (inP != null || outP != null) ...[
            const SizedBox(width: 12),
            if (inP != null)
              _LinkText(
                text: 'IN ${timecode(inP, fps)}',
                tip: l10n.playerGoToIn,
                color: c.cued,
                onTap: () => widget.onSeek(inP),
              ),
            if (inP != null && outP != null) const SizedBox(width: 8),
            if (outP != null)
              _LinkText(
                text: 'OUT ${timecode(outP, fps)}',
                tip: l10n.playerGoToOut,
                color: c.cued,
                onTap: () => widget.onSeek(outP),
              ),
            if (inP != null && outP != null && outP > inP) ...[
              const SizedBox(width: 8),
              Text('DUR ${timecode(outP - inP, fps)}', style: MamType.mono(size: 11, color: c.fgMuted)),
            ],
          ],
          const Spacer(),
          if (screen >= 1536) ...[
            Text(l10n.timelineZoomHint, style: xs.copyWith(color: c.fgFaint)),
            const SizedBox(width: 12),
          ],
          _ZoomButton(
            label: l10n.timelineZoomOut,
            icon: LucideIcons.minus,
            onTap: _zoom <= 1 ? null : () => _zoomTo(_zoom / 1.6),
          ),
          const SizedBox(width: 2),
          _ZoomSlider(value: _zoom, onChanged: (z) => _zoomTo(z), label: l10n.timelineZoom),
          const SizedBox(width: 2),
          _ZoomButton(
            label: l10n.timelineZoomIn,
            icon: LucideIcons.plus,
            onTap: _zoom >= _maxZoom ? null : () => _zoomTo(_zoom * 1.6),
          ),
          const SizedBox(width: 2),
          _ZoomButton(
            label: l10n.timelineFitClip,
            icon: LucideIcons.maximize,
            onTap: _zoom == 1 ? null : () => _zoomTo(1),
          ),
        ],
      ),
    );

    // Lane names stay put while the lanes scroll.
    final caps = label.copyWith(fontSize: 9);
    final gutter = Container(
      width: _gutter,
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border(right: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 24,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
          ),
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            child: Text(l10n.timelineMarkers, style: caps),
          ),
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            child: Text(l10n.timelineTrims, style: caps),
          ),
          for (final l in packed)
            Container(
              height: _laneHeight(l.pack.rows),
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              alignment: Alignment.topLeft,
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: Text(l.lane.label, style: caps, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
    );

    final height = 84 + lanesHeight;
    final body = LayoutBuilder(
      builder: (context, box) {
        _viewport = math.max(1, box.maxWidth);
        final width = _width;
        final step = _tickStep(_pps);
        final range = inP != null && outP != null && outP > inP;
        final showMarkerNames = _zoom * _viewport > 600;
        final lanes = <Widget>[];
        var top = 84.0;
        for (final l in packed) {
          final h = _laneHeight(l.pack.rows);
          lanes.add(
            Positioned(
              left: 0,
              right: 0,
              top: top,
              height: h,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final (item, row) in l.pack.placed)
                      _laneItem(item, l.lane, row, math.max(4.0, _x(item.end) - _x(item.start))),
                  ],
                ),
              ),
            ),
          );
          top += h;
        }
        final content = SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Ruler: labelled ticks with four minor ticks between them.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 24,
                child: CustomPaint(
                  painter: _RulerPainter(pps: _pps, step: step, total: _total, fps: fps, colors: c),
                ),
              ),
              // In / out range with draggable handles.
              if (inP != null)
                Positioned(
                  left: _x(inP),
                  width: range ? _x(outP) - _x(inP) : 0,
                  top: 24,
                  bottom: 0,
                  child: ColoredBox(color: c.cued.withValues(alpha: 0.12)),
                ),
              // Marker lane
              for (final m in markers) _marker(m, showMarkerNames),
              // Trim lane
              for (final m in trims) _trim(m),
              ...lanes,
              if (inP != null) _handle(isIn: true, at: _x(inP)),
              if (range) _handle(isIn: false, at: _x(outP)),
              // Hover position
              if (_hover != null)
                Positioned(
                  left: _x(_hover!),
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          top: 24,
                          bottom: 0,
                          left: 0,
                          width: 1,
                          child: ColoredBox(color: c.fg.withValues(alpha: 0.25)),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          child: FractionalTranslation(
                            translation: const Offset(-0.5, 0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                color: c.surface4,
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: c.shadowPop,
                              ),
                              child: Text(timecode(_hover!, fps), style: MamType.mono(size: 10, color: c.fg)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // Playhead
              ValueListenableBuilder<double>(
                valueListenable: widget.time,
                builder: (context, t, _) => Positioned(
                  left: _x(t) - 5.5,
                  top: 0,
                  bottom: 0,
                  width: 11,
                  child: IgnorePointer(child: CustomPaint(painter: _PlayheadPainter(c.onair))),
                ),
              ),
            ],
          ),
        );
        double? menuAt;
        return Listener(
          onPointerSignal: _onSignal,
          onPointerPanZoomStart: (_) => _pinchFrom = _zoom,
          onPointerPanZoomUpdate: (e) {
            if (e.scale != 1) _zoomTo(_pinchFrom * e.scale, e.localPosition.dx);
          },
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onHover: (e) => setState(() => _hover = _timeAt(e.localPosition.dx)),
              onExit: (_) => setState(() => _hover = null),
              child: MenuEntriesRegion(
                onOpen: (p) => menuAt = _timeAt(p.dx),
                entries: () => _bodyEntries(menuAt ?? 0),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => widget.onSeek(_timeAt(d.localPosition.dx)),
                  onHorizontalDragUpdate: (d) {
                    setState(() => _hover = _timeAt(d.localPosition.dx));
                    widget.onSeek(_timeAt(d.localPosition.dx));
                  },
                  child: content,
                ),
              ),
            ),
          ),
        );
      },
    );

    return Container(
      decoration: BoxDecoration(
        color: c.surface1,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                gutter,
                Expanded(child: body),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _handle({required bool isIn, required double at}) {
    final c = context.mam;
    return Positioned(
      left: at - 6,
      top: 24,
      bottom: 0,
      width: 12,
      child: Semantics(
        label: isIn ? context.l10n.timelineDragIn : context.l10n.timelineDragOut,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          child: _HandleBody(
            isIn: isIn,
            color: c.cued,
            onDrag: (globalX) {
              final box = context.findRenderObject();
              if (box is! RenderBox) return;
              // The handle's spot in the lanes (the scroller's content).
              final scrollX = _scroll.hasClients ? _scroll.offset : 0.0;
              final local = box.globalToLocal(Offset(globalX, 0)).dx - _gutter + scrollX;
              _dragHandle(isIn, local);
            },
          ),
        ),
      ),
    );
  }

  Widget _marker(CloudMark m, bool names) {
    final c = context.mam;
    final selected = widget.selectedMark == m.id;
    final fps = widget.fps;
    return Positioned(
      left: _x(m.start) - 5,
      top: 24 + 4,
      height: 20,
      child: _MarkTarget(
        tip: '${m.name} · ${timecode(m.start, fps)}',
        menu: widget.markMenu == null ? null : () => widget.markMenu!(m),
        onTap: () => widget.onSelectMark(m),
        onDoubleTap: widget.onEditMark == null ? null : () => widget.onEditMark!(m),
        builder: (hover) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.rotate(
              angle: math.pi / 4,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: selected || hover ? c.warn : c.warn.withValues(alpha: 0.8),
                  border: Border.all(color: selected ? Colors.white : c.warn.withValues(alpha: 0.6)),
                ),
              ),
            ),
            if (names) ...[
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 112),
                child: Text(
                  m.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: selected ? c.fg : c.fgMuted),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _trim(CloudMark m) {
    final c = context.mam;
    final selected = widget.selectedMark == m.id;
    final fps = widget.fps;
    final w = math.max(4.0, _x(m.end) - _x(m.start));
    return Positioned(
      left: _x(m.start),
      top: 52 + 4,
      width: w,
      height: 24,
      child: _MarkTarget(
        tip: '${m.name} · ${timecode(m.start, fps)} – ${timecode(m.end, fps)}',
        menu: widget.markMenu == null ? null : () => widget.markMenu!(m),
        onTap: () => widget.onSelectMark(m),
        onDoubleTap: widget.onEditMark == null ? null : () => widget.onEditMark!(m),
        builder: (hover) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? c.typeVideo : c.typeVideo.withValues(alpha: hover ? 0.75 : 0.5),
            border: Border.all(color: selected ? Colors.white : c.typeVideo.withValues(alpha: 0.6)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              if (w > 40)
                Flexible(
                  child: Text(
                    m.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: Colors.white),
                  ),
                ),
              if (w > 140) ...[
                const Spacer(),
                const SizedBox(width: 6),
                Text(timecode(m.end - m.start, fps), style: MamType.mono(size: 10, color: const Color(0xB3FFFFFF))),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _laneItem(TimelineLaneItem item, TimelineLane lane, int row, double w) {
    final fps = widget.fps;
    return Positioned(
      left: _x(item.start),
      top: 4 + row * _laneRow,
      width: w,
      height: _laneRow - 2,
      child: _MarkTarget(
        tip: item.title ?? '${item.label} · ${timecode(item.start, fps)} – ${timecode(item.end, fps)}',
        menu: () => _laneEntries(item, lane),
        onTap: () => widget.onSeek(item.start),
        builder: (hover) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: hover ? Color.lerp(item.color, Colors.white, 0.1) : item.color,
            borderRadius: BorderRadius.circular(3),
          ),
          child: w > 44
              ? Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: Color(0xD9000000),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// A mark on the timeline: its own click, double-click and right-click (not the timeline's).
class _MarkTarget extends StatefulWidget {
  const _MarkTarget({required this.tip, required this.builder, required this.onTap, this.onDoubleTap, this.menu});
  final String tip;
  final Widget Function(bool hover) builder;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;
  final List<MenuEntry> Function()? menu;

  @override
  State<_MarkTarget> createState() => _MarkTargetState();
}

class _MarkTargetState extends State<_MarkTarget> {
  bool _hover = false;
  DateTime _last = DateTime(0);

  @override
  Widget build(BuildContext context) => Tooltip(
    message: widget.tip,
    waitDuration: MamMotion.tooltip,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Claims the press, so the timeline under it does not seek or drag.
        onHorizontalDragStart: (_) {},
        onTap: () {
          final now = DateTime.now();
          final twice = now.difference(_last) < kDoubleTapTimeout;
          _last = twice ? DateTime(0) : now;
          widget.onTap();
          if (twice) widget.onDoubleTap?.call();
        },
        onSecondaryTapUp: widget.menu == null
            ? null
            : (d) => unawaited(showMenuEntries(context, d.globalPosition, widget.menu!())),
        onLongPressStart: widget.menu == null || isDesktopPlatform
            ? null
            : (d) => unawaited(showMenuEntries(context, d.globalPosition, widget.menu!())),
        child: widget.builder(_hover),
      ),
    ),
  );
}

/// An amber in / out handle: the line, and the flag at its top (wider on hover).
class _HandleBody extends StatefulWidget {
  const _HandleBody({required this.isIn, required this.color, required this.onDrag});
  final bool isIn;
  final Color color;
  final ValueChanged<double> onDrag;

  @override
  State<_HandleBody> createState() => _HandleBodyState();
}

class _HandleBodyState extends State<_HandleBody> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final flag = _hover ? 10.0 : 8.0;
    const r = Radius.circular(6);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {},
        onHorizontalDragUpdate: (d) => widget.onDrag(d.globalPosition.dx),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(left: 5, top: 0, bottom: 0, width: 2, child: ColoredBox(color: widget.color)),
            Positioned(
              left: widget.isIn ? 6 : 6 - flag,
              top: 0,
              width: flag,
              height: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: widget.isIn
                      ? const BorderRadius.only(topRight: r, bottomRight: r)
                      : const BorderRadius.only(topLeft: r, bottomLeft: r),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({required this.pps, required this.step, required this.total, required this.fps, required this.colors});
  final double pps;
  final double step;
  final double total;
  final double fps;
  final MamColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = colors;
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = c.surface2)
      ..drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), Paint()..color = c.line);
    final major = Paint()..color = c.lineStrong;
    final minor = Paint()..color = c.line;
    final style = MamType.mono(size: 10, color: c.fgFaint);
    for (var i = 0; i < 2000; i++) {
      final s = i * step;
      if (s > total + 1e-6) break;
      final x = (s * pps).clamp(0.0, size.width).floorToDouble();
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), major);
      for (var k = 1; k <= 4; k++) {
        canvas.drawRect(Rect.fromLTWH((x + step * pps * k / 5).floorToDouble(), size.height - 6, 1, 6), minor);
      }
      final text = TextPainter(
        text: TextSpan(text: _rulerLabel(s, step, fps), style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(x + 4, 2));
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.pps != pps || old.step != step || old.total != total || old.fps != fps || old.colors != colors;
}

/// The on-air playhead: an 11 × 9 head on the ruler and a 1 px line.
class _PlayheadPainter extends CustomPainter {
  _PlayheadPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    canvas
      ..drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(11, 0)
          ..lineTo(11, 9 * 0.45)
          ..lineTo(5.5, 9)
          ..lineTo(0, 9 * 0.45)
          ..close(),
        p,
      )
      ..drawRect(Rect.fromLTWH(5, 0, 1, size.height), p);
  }

  @override
  bool shouldRepaint(_PlayheadPainter old) => old.color != color;
}

class _LinkText extends StatefulWidget {
  const _LinkText({required this.text, required this.tip, required this.color, required this.onTap});
  final String text;
  final String tip;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<_LinkText> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: widget.tip,
    waitDuration: MamMotion.tooltip,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Text(
          widget.text,
          style: MamType.mono(
            size: 11,
            color: widget.color,
          ).copyWith(decoration: _hover ? TextDecoration.underline : null, decorationColor: widget.color),
        ),
      ),
    ),
  );
}

/// A 24 × 24 zoom button (muted; the surface on hover; faded when it cannot go further).
class _ZoomButton extends StatelessWidget {
  const _ZoomButton({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: label,
      waitDuration: MamMotion.tooltip,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        child: Opacity(
          opacity: onTap == null ? 0.35 : 1,
          child: Hoverable(
            onTap: onTap,
            builder: (context, hover) => Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: hover ? c.surface4 : null, borderRadius: BorderRadius.circular(6)),
              child: Icon(icon, size: 14, color: hover ? c.fg : c.fgMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// The zoom range (96 px, the accent): 1× … 60× in halves.
class _ZoomSlider extends StatelessWidget {
  const _ZoomSlider({required this.value, required this.onChanged, required this.label});
  final double value;
  final ValueChanged<double> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    const width = 96.0;
    double at(double x) => ((1 + (x / width).clamp(0.0, 1.0) * (_maxZoom - 1)) * 2).round() / 2;
    return Semantics(
      slider: true,
      label: label,
      value: '${value.toStringAsFixed(1)}×',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => onChanged(at(d.localPosition.dx)),
          onHorizontalDragUpdate: (d) => onChanged(at(d.localPosition.dx)),
          child: CustomPaint(size: const Size(width, 16), painter: _ZoomPainter((value - 1) / (_maxZoom - 1), c)),
        ),
      ),
    );
  }
}

class _ZoomPainter extends CustomPainter {
  _ZoomPainter(this.f, this.c);
  final double f;
  final MamColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    const r = 7.0;
    final x = r + (size.width - 2 * r) * f.clamp(0.0, 1.0);
    canvas
      ..drawRRect(
        RRect.fromLTRBR(0, mid - 2, size.width, mid + 2, const Radius.circular(2)),
        Paint()..color = c.lineStrong,
      )
      ..drawRRect(RRect.fromLTRBR(0, mid - 2, x, mid + 2, const Radius.circular(2)), Paint()..color = c.accent)
      ..drawCircle(Offset(x, mid), r, Paint()..color = c.accent);
  }

  @override
  bool shouldRepaint(_ZoomPainter old) => old.f != f || old.c != c;
}
