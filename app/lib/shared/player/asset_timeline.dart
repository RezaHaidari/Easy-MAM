import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_models.dart' show CloudMark;
import '../layout/breakpoints.dart' show isTouchPlatform;
import '../ui/lucide_icons.dart';
import '../widgets/menu_entries.dart';
import 'player_parts.dart';
import 'timecode.dart';

/// Labelled tick spacing (seconds) giving at least ~96 px between labels.
double timelineTickStep(double pxPerSecond) {
  const steps = [1 / 25, 0.2, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600];
  return steps.firstWhere((s) => s * pxPerSecond >= 96, orElse: () => 3600).toDouble();
}

/// Ruler labels: whole seconds read as HH:MM:SS; below a second the frames are shown.
String _rulerLabel(double s, double step, double fps) =>
    step >= 1 ? toTimecode(s, fps).substring(0, 8) : toTimecode(s, fps);

const _maxZoom = 60.0;
const _gutter = 64.0;
const _header = 32.0;

/// Row heights (px) of the ruler, the marker and trim lanes and the extra lanes; overlapping
/// marks stack in rows.
const _ruler = 24.0;
const _markRow = 20.0;
const _trimRow = 28.0;
const _laneRow = 14.0;
const _maxMarkRows = 4;
const _maxTrimRows = 6;
const _minHeight = 96.0;

double timelineMarkersHeight(int rows) => math.max(28, 6 + rows * _markRow);
double timelineTrimsHeight(int rows) => math.max(32, 4 + rows * _trimRow);
double timelineLaneHeight(int rows) => math.max(32, 8 + rows * _laneRow);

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

/// An extra row under the trims (people on screen, text in picture, speech); items seek on
/// click.
@immutable
class TimelineLane {
  const TimelineLane({required this.id, required this.label, required this.items, this.menu});
  final String id;
  final String label;
  final List<TimelineLaneItem> items;

  /// Extra right-click entries for an item of this lane.
  final List<MenuEntry> Function(TimelineLaneItem item)? menu;
}

/// Items packed into rows (see [packTimelineRows]).
@immutable
class PackedRows<T> {
  const PackedRows(this.placed, this.rows);
  final List<({T item, int row})> placed;
  final int rows;
}

/// Packs items into as few rows as needed so overlapping ones sit one above the other (the
/// web's `packRows`). Past [maxRows] an item goes to the row that frees up first (it may then
/// overlap: a click there lists it). [gap] keeps that much room after each item.
PackedRows<T> packTimelineRows<T>(
  List<T> items,
  (double, double) Function(T item) span,
  double gap, {
  int maxRows = 1 << 30,
}) {
  final spans = [for (final (i, item) in items.indexed) (i: i, item: item, span: span(item))]
    // Stable, as the web's sort.
    ..sort((a, b) {
      final c = a.span.$1.compareTo(b.span.$1);
      return c != 0 ? c : a.i.compareTo(b.i);
    });
  final ends = <double>[];
  final placed = <({T item, int row})>[];
  for (final s in spans) {
    final (from, to) = s.span;
    var row = ends.indexWhere((end) => end <= from);
    if (row < 0) {
      if (ends.length < maxRows) {
        ends.add(double.negativeInfinity);
        row = ends.length - 1;
      } else {
        final least = ends.reduce(math.min);
        row = ends.indexOf(least);
      }
    }
    ends[row] = math.max(ends[row], to + gap);
    placed.add((item: s.item, row: row));
  }
  return PackedRows(placed, math.max(1, ends.length));
}

/// What sits under the pointer: a marker or trim, or an item of an extra lane.
@immutable
class TimelineHit {
  const TimelineHit.mark(CloudMark this.mark) : lane = null, item = null;
  const TimelineHit.item(TimelineLane this.lane, TimelineLaneItem this.item) : mark = null;
  final CloudMark? mark;
  final TimelineLane? lane;
  final TimelineLaneItem? item;

  @override
  bool operator ==(Object other) =>
      other is TimelineHit && other.mark?.id == mark?.id && other.lane?.id == lane?.id && other.item?.id == item?.id;
  @override
  int get hashCode => Object.hash(mark?.id, lane?.id, item?.id);
}

/// A drawn block and what it is, in the lanes' coordinates (y = 0 under the ruler).
class _Block {
  const _Block(this.rect, this.hit, this.selected);
  final Rect rect;
  final TimelineHit hit;
  final bool selected;
}

/// Editing-style timeline under the player (the web's `AssetTimeline`): timecode ruler, marker
/// and trim lanes, extra lanes, the in / out range and the playhead. Click or drag to scrub;
/// drag the amber handles to adjust in and out frame by frame; Ctrl/⌘ + wheel (or a pinch)
/// zooms around the pointer; double-click a mark to edit it. Drag the top edge to make it
/// taller or shorter; marks that overlap stack in rows, and a click where items still overlap
/// lists them to pick one.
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
    this.compact = false,
    this.selectedMark,
    this.onEditMark,
    this.onInPoint,
    this.onOutPoint,
    this.lanes = const [],
    this.markMenu,
    this.bodyMenu,
    this.onSelectItem,
  });

  final double duration;
  final double fps;
  final ValueListenable<double> time;
  final bool compact;
  final List<CloudMark> marks;
  final double? inPoint;
  final double? outPoint;
  final int? selectedMark;
  final ValueChanged<double> onSeek;
  final ValueChanged<CloudMark> onSelectMark;
  final ValueChanged<CloudMark>? onEditMark;
  final ValueChanged<double>? onInPoint;
  final ValueChanged<double>? onOutPoint;

  /// Extra lanes under the trims, in order (people, speech, then text read on screen).
  final List<TimelineLane> lanes;

  /// Right-click menu of a marker or trim (the same as in the lists).
  final List<MenuEntry> Function(CloudMark mark)? markMenu;

  /// Right-click on empty timeline: what to do at that time (the timeline adds zoom).
  final List<MenuEntry> Function(double seconds)? bodyMenu;

  /// A lane item was clicked (after seeking to it): the page shows it in its panel.
  final void Function(String laneId, TimelineLaneItem item)? onSelectItem;

  /// The height someone dragged the top edge to (kept while the app runs); null: "fit, up to
  /// 45 % of the space".
  static double? savedHeight;

  @override
  State<AssetTimeline> createState() => _AssetTimelineState();
}

enum _Drag { none, scrub, inHandle, outHandle, resize }

class _AssetTimelineState extends State<AssetTimeline> {
  final _h = ScrollController();
  final _v = ScrollController();
  final _gutterV = ScrollController();
  final _resizeFocus = FocusNode(debugLabel: 'timeline resize');
  double _viewport = 800;
  double _zoom = 1;
  double? _hover;
  Offset? _pointer;
  int _chunk = 0;
  double? _height = AssetTimeline.savedHeight;
  double? _parentHeight;
  _Drag _drag = _Drag.none;
  double _resizeFrom = 0;
  double _resizeStart = 0;
  bool _resizeHover = false;
  late bool _collapsed = widget.compact;
  double get _rulerHeight => widget.compact ? 18 : _ruler;
  DateTime _lastTap = DateTime(0);
  TimelineHit? _lastHit;
  double _pinchFrom = 1;

  // Built in [build], read by the gestures.
  List<_Block> _blocks = const [];
  double _lanesHeight = 0;
  final _nameWidths = <String, double>{};

  double get _total => math.max(1, widget.duration);
  double get _width => math.max(_viewport, _viewport * _zoom);
  double get _pps => _width / _total;
  double _x(double s) => (s * _pps).clamp(0.0, _width);
  double _timeAt(double contentX) => snapToFrame((contentX / _pps).clamp(0.0, _total), widget.fps);
  bool get _touch => isTouchPlatform(context);

  @override
  void initState() {
    super.initState();
    widget.time.addListener(_follow);
    _h.addListener(_onScroll);
    _v.addListener(_syncGutter);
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
    _h.dispose();
    _v.dispose();
    _gutterV.dispose();
    _resizeFocus.dispose();
    super.dispose();
  }

  /// Only what is near the view is drawn: the window is counted in whole widths of the view,
  /// so it changes only every viewport-width of scrolling.
  void _onScroll() {
    if (!_h.hasClients || _viewport <= 0) return;
    final c = (_h.offset / _viewport).floor();
    if (c != _chunk) setState(() => _chunk = c);
  }

  /// Lane names follow the lanes up and down.
  void _syncGutter() {
    if (_v.hasClients && _gutterV.hasClients) {
      _gutterV.jumpTo(_v.offset.clamp(0.0, _gutterV.position.maxScrollExtent));
    }
  }

  ({double from, double to}) get _window => _zoom <= 1.05
      ? (from: 0, to: _total)
      : (from: (_chunk - 1) * _viewport / _pps, to: (_chunk + 2) * _viewport / _pps);

  /// Keeps the playhead in view while zoomed in and playing.
  void _follow() {
    if (_zoom == 1 || !_h.hasClients) return;
    final px = _x(widget.time.value);
    final left = _h.offset;
    if (px < left || px > left + _viewport - 24) {
      _h.jumpTo((px - _viewport / 3).clamp(0.0, _h.position.maxScrollExtent));
    }
  }

  /// Zooms keeping the time under [anchorPx] (viewport pixels) in place.
  void _zoomTo(double next, [double? anchorPx]) {
    final anchor = anchorPx ?? _viewport / 2;
    final z = next.clamp(1.0, _maxZoom);
    final at = ((_h.hasClients ? _h.offset : 0) + anchor) / _pps;
    setState(() => _zoom = z);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_h.hasClients) return;
      _h.jumpTo((at * (math.max(_viewport, _viewport * z) / _total) - anchor).clamp(0.0, _h.position.maxScrollExtent));
      _onScroll();
    });
  }

  /// Ctrl/⌘ + wheel zooms around the pointer (registered before the scroll views take it).
  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance;
    if (!(keys.isControlPressed || keys.isMetaPressed)) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (event) {
      final s = event as PointerScrollEvent;
      _zoomTo(_zoom * (s.scrollDelta.dy < 0 ? 1.25 : 0.8), s.localPosition.dx - (_h.hasClients ? _h.offset : 0));
    });
  }

  // ---- height --------------------------------------------------------------------------------

  /// The column the timeline sits in (the web's parent element), measured after layout.
  void _measureParent() {
    if (!mounted) return;
    RenderObject? node = context.findRenderObject()?.parent;
    double? height;
    while (node != null) {
      if (node is RenderFlex && node.direction == Axis.vertical && node.hasSize) {
        height = node.size.height;
        break;
      }
      node = node.parent;
    }
    if (height != null && height.isFinite && height != _parentHeight) setState(() => _parentHeight = height);
  }

  double get _parent => _parentHeight ?? MediaQuery.sizeOf(context).height;

  void _setHeight(double? h, {bool save = false}) {
    setState(() => _height = h);
    if (save || h == null) AssetTimeline.savedHeight = h;
  }

  void _nudgeHeight(double by, double current) {
    final max = math.max(_minHeight, _parent - 120);
    _setHeight((current + by).clamp(_minHeight, max).roundToDouble(), save: true);
  }

  // ---- what is where -----------------------------------------------------------------------

  /// Every mark and lane item under [p] (lanes' coordinates), top one first.
  List<TimelineHit> _hitsAt(Offset p) => [
    for (final b in _blocks.reversed)
      if (b.rect.contains(p)) b.hit,
  ];

  /// The in or out handle under [contentX], if any.
  _Drag _handleAt(double contentX) {
    final half = _touch ? 16.0 : 6.0;
    final inP = widget.inPoint, outP = widget.outPoint;
    final range = inP != null && outP != null && outP > inP;
    if (range && (contentX - _x(outP)).abs() <= half) return _Drag.outHandle;
    if (inP != null && (contentX - _x(inP)).abs() <= half) return _Drag.inHandle;
    return _Drag.none;
  }

  /// Converts a position in the content (ruler on top) to the lanes' coordinates.
  Offset _lanesAt(Offset content) => Offset(content.dx, content.dy - _rulerHeight + (_v.hasClients ? _v.offset : 0));

  String _hitName(TimelineHit h) {
    final m = h.mark;
    if (m != null) return m.name.isEmpty ? context.l10n.pgPubUntitled : m.name;
    return '${h.lane!.label}: ${h.item!.label}';
  }

  IconData _hitIcon(TimelineHit h) => h.mark == null
      ? LucideIcons.circle
      : h.mark!.marker
      ? LucideIcons.diamond
      : LucideIcons.scissors;

  String _hitTime(TimelineHit h) => toTimecode(h.mark?.start ?? h.item!.start, widget.fps);

  List<MenuEntry> _hitEntries(TimelineHit h) =>
      h.mark != null ? (widget.markMenu?.call(h.mark!) ?? const []) : _laneEntries(h.item!, h.lane!);

  /// A click on a mark selects it; on a lane item it seeks there and shows it in its panel.
  void _activate(TimelineHit h) {
    if (h.mark != null) return widget.onSelectMark(h.mark!);
    widget.onSeek(h.item!.start);
    widget.onSelectItem?.call(h.lane!.id, h.item!);
  }

  /// The one right-click menu of the timeline, for whatever was clicked (one submenu each
  /// where items overlap).
  List<MenuEntry> _menuEntries(double s, List<TimelineHit> hits) {
    final l10n = context.l10n;
    if (hits.length > 1) {
      return [
        MenuHeading(l10n.timelineItemsHere(hits.length)),
        for (final h in hits) MenuSub(label: _hitName(h), icon: _hitIcon(h), items: _hitEntries(h)),
      ];
    }
    if (hits.length == 1) return _hitEntries(hits.first);
    return [
      MenuHeading(toTimecode(s, widget.fps)),
      ...?widget.bodyMenu?.call(s),
      if (widget.bodyMenu == null)
        MenuItem(label: l10n.timelinePlayFromHere, icon: LucideIcons.play, onSelect: () => widget.onSeek(s)),
      const MenuSeparator(),
      MenuItem(
        label: l10n.timelineZoomInHere,
        icon: LucideIcons.zoomIn,
        enabled: _zoom < _maxZoom,
        onSelect: () => _zoomTo(_zoom * 2, _x(s) - (_h.hasClients ? _h.offset : 0)),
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

  /// People, speech and text items: play, use the range as in / out, copy the times.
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
                  ? '${toTimecode(item.start, fps)} - ${toTimecode(item.end, fps)}'
                  : toTimecode(item.start, fps),
            ),
          ),
        ),
      ),
      if (lane.menu != null) ...[const MenuSeparator(), ...lane.menu!(item)],
    ];
  }

  /// Where items overlap, a click lists them at the pointer to pick one.
  List<MenuEntry> _pickEntries(List<TimelineHit> hits) => [
    MenuHeading(context.l10n.timelineItemsHere(hits.length)),
    for (final h in hits)
      MenuItem(label: _hitName(h), icon: _hitIcon(h), shortcut: _hitTime(h), onSelect: () => _activate(h)),
  ];

  // ---- gestures ----------------------------------------------------------------------------

  void _openMenu(Offset local, Offset global) {
    final s = _timeAt(local.dx);
    final hits = local.dy < _rulerHeight ? const <TimelineHit>[] : _hitsAt(_lanesAt(local));
    unawaited(showMenuEntries(context, global, _menuEntries(s, hits)));
  }

  bool _onSomething(Offset local) =>
      local.dy >= _rulerHeight && (_handleAt(local.dx) != _Drag.none || _hitsAt(_lanesAt(local)).isNotEmpty);

  void _tapDown(TapDownDetails d) {
    // Only the main button seeks, and not on a mark or a handle.
    if (_onSomething(d.localPosition)) return;
    widget.onSeek(_timeAt(d.localPosition.dx));
  }

  void _tapUp(TapUpDetails d) {
    final local = d.localPosition;
    if (local.dy < _rulerHeight) return;
    final hits = _hitsAt(_lanesAt(local));
    if (hits.isEmpty) return;
    final now = DateTime.now();
    final twice = now.difference(_lastTap) < kDoubleTapTimeout && _lastHit == hits.first;
    _lastTap = twice ? DateTime(0) : now;
    _lastHit = hits.first;
    if (hits.length > 1) {
      unawaited(showMenuEntries(context, d.globalPosition, _pickEntries(hits)));
    } else {
      _activate(hits.first);
    }
    if (twice && hits.first.mark != null) widget.onEditMark?.call(hits.first.mark!);
  }

  void _dragStart(DragStartDetails d) {
    final local = d.localPosition;
    final handle = local.dy >= _rulerHeight ? _handleAt(local.dx) : _Drag.none;
    if (handle != _Drag.none) {
      _drag = handle;
    } else if (local.dy >= _rulerHeight && _hitsAt(_lanesAt(local)).isNotEmpty) {
      _drag = _Drag.none;
    } else {
      _drag = _Drag.scrub;
      widget.onSeek(_timeAt(local.dx));
    }
  }

  void _dragUpdate(DragUpdateDetails d) {
    final s = _timeAt(d.localPosition.dx);
    switch (_drag) {
      case _Drag.scrub:
        setState(() => _hover = s);
        widget.onSeek(s);
      // Dragging an in / out handle moves the mark and shows that frame in the player.
      case _Drag.inHandle:
        final outP = widget.outPoint;
        if (outP != null && s >= outP) return;
        widget.onInPoint?.call(s);
        widget.onSeek(s);
      case _Drag.outHandle:
        final inP = widget.inPoint;
        if (inP != null && s <= inP) return;
        widget.onOutPoint?.call(s);
        widget.onSeek(s);
      case _Drag.none || _Drag.resize:
    }
  }

  void _hoverAt(Offset local) {
    final s = _timeAt(local.dx);
    if (s != _hover || local != _pointer) {
      setState(() {
        _hover = s;
        _pointer = local;
      });
    }
  }

  // ---- building ----------------------------------------------------------------------------

  double _nameWidth(String name) => _nameWidths.putIfAbsent(name, () {
    final tp = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(fontSize: MamType.xs2),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return math.min(112, tp.width);
  });

  @override
  Widget build(BuildContext context) {
    if (!widget.compact) WidgetsBinding.instance.addPostFrameCallback((_) => _measureParent());
    final c = context.mam;
    final l10n = context.l10n;
    final fps = widget.fps;
    final markers = widget.marks.where((m) => m.marker).toList();
    final trims = widget.marks.where((m) => !m.marker).toList();
    final inP = widget.inPoint, outP = widget.outPoint;
    final screen = MediaQuery.sizeOf(context).width;
    final label = MamType.label(context);
    final xs = MamType.xs;

    final header = Container(
      height: widget.compact ? 24 : _header,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: ClipRow(
        children: [
          if (widget.compact)
            TextButton.icon(
              style: TextButton.styleFrom(
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => setState(() => _collapsed = !_collapsed),
              icon: Icon(_collapsed ? LucideIcons.chevronRight : LucideIcons.chevronDown, size: 12),
              label: Text(l10n.timelineTitle, style: label),
            )
          else
            Text(l10n.timelineTitle, style: label),
          if (screen >= 1280) ...[
            const SizedBox(width: 12),
            Text(
              l10n.timelineCounts('${markers.length}', '${trims.length}'),
              style: MamType.mono(size: xs, color: c.fgFaint),
            ),
          ],
          if (inP != null || outP != null) ...[
            const SizedBox(width: 12),
            if (inP != null)
              _LinkText(
                text: 'IN ${toTimecode(inP, fps)}',
                tip: l10n.playerGoToIn,
                color: c.cued,
                onTap: () => widget.onSeek(inP),
              ),
            if (inP != null && outP != null) const SizedBox(width: 8),
            if (outP != null)
              _LinkText(
                text: 'OUT ${toTimecode(outP, fps)}',
                tip: l10n.playerGoToOut,
                color: c.cued,
                onTap: () => widget.onSeek(outP),
              ),
            if (inP != null && outP != null && outP > inP) ...[
              const SizedBox(width: 8),
              Text(
                'DUR ${toTimecode(outP - inP, fps)}',
                style: MamType.mono(size: xs, color: c.fgMuted),
              ),
            ],
          ],
          const Spacer(),
          if (screen >= 1536) ...[
            Text(
              l10n.timelineZoomHint,
              style: TextStyle(fontSize: xs, color: c.fgFaint),
            ),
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

    if (widget.compact && _collapsed) return header;
    return LayoutBuilder(
      builder: (context, box) {
        // The lanes' width is known before the rows are packed (marks stack by the pixels they
        // cover): the scroller is the width less the gutter.
        _viewport = math.max(1, box.maxWidth - _gutter);
        final pps = _pps;
        final width = _width;
        // Marks stack by the pixels they cover (diamond and name, or bar), so none hides another.
        final names = width > 600;
        final markerRows = packTimelineRows<CloudMark>(
          markers,
          (m) {
            final at = m.start * pps;
            return (at - 5, at + 7 + (names ? math.min(91, m.name.length * 5.5) + 4 : 0));
          },
          2,
          maxRows: _maxMarkRows,
        );
        final trimRows = packTimelineRows<CloudMark>(
          trims,
          (m) {
            final at = m.start * pps;
            return (at, at + math.max(4, (m.end - m.start) * pps));
          },
          2,
          maxRows: _maxTrimRows,
        );
        final markRow = widget.compact ? 15.0 : _markRow;
        final trimRow = widget.compact ? 19.0 : _trimRow;
        final markersH = widget.compact
            ? 6 + math.max(1, markerRows.rows) * markRow
            : timelineMarkersHeight(markerRows.rows);
        final trimsH = widget.compact ? 4 + math.max(1, trimRows.rows) * trimRow : timelineTrimsHeight(trimRows.rows);
        final packed = [
          for (final lane in widget.lanes)
            (lane: lane, pack: packTimelineRows<TimelineLaneItem>(lane.items, (i) => (i.start, i.end), 0.05)),
        ];
        final laneTops = <double>[];
        var top = markersH + trimsH;
        for (final l in packed) {
          laneTops.add(top);
          top += timelineLaneHeight(l.pack.rows);
        }
        _lanesHeight = top;
        final content = _rulerHeight + _lanesHeight;

        // The blocks, in the order they are drawn (the selected mark last, on top).
        final sel = widget.selectedMark;
        final blocks = <_Block>[];
        void addMarks(List<_Block> list) {
          blocks
            ..addAll(list.where((b) => !b.selected))
            ..addAll(list.where((b) => b.selected));
        }

        addMarks([
          for (final p in markerRows.placed)
            _Block(
              Rect.fromLTWH(
                _x(p.item.start) - 5,
                4 + p.row * markRow,
                10 + (names ? 4 + _nameWidth(p.item.name) : 0),
                markRow - 2,
              ),
              TimelineHit.mark(p.item),
              p.item.id == sel,
            ),
        ]);
        addMarks([
          for (final p in trimRows.placed)
            _Block(
              Rect.fromLTWH(
                _x(p.item.start),
                markersH + 3 + p.row * trimRow,
                math.max(4, _x(p.item.end) - _x(p.item.start)),
                trimRow - 4,
              ),
              TimelineHit.mark(p.item),
              p.item.id == sel,
            ),
        ]);
        final win = _window;
        for (final (i, l) in packed.indexed) {
          for (final p in l.pack.placed) {
            if (p.item.end < win.from || p.item.start > win.to) continue;
            blocks.add(
              _Block(
                Rect.fromLTWH(
                  _x(p.item.start),
                  laneTops[i] + 4 + p.row * _laneRow,
                  math.max(4, _x(p.item.end) - _x(p.item.start)),
                  _laneRow - 2,
                ),
                TimelineHit.item(l.lane, p.item),
                false,
              ),
            );
          }
        }
        _blocks = blocks;

        // Height: fit the lanes (up to 45 % of the column), or what the top edge was dragged to.
        final natural = 1 + _header + content + 16;
        final parent = _parent;
        var height = widget.compact
            ? math.min(100.0, 25 + content)
            : _height != null
            ? _height!.clamp(_minHeight, math.max(_minHeight, parent - 96)).toDouble()
            : math.min(natural, math.max(_minHeight, parent * 0.45)).toDouble();
        if (box.hasBoundedHeight) height = math.min(height, box.maxHeight);

        final pointer = _pointer;
        final hovered = pointer == null || pointer.dy < _rulerHeight ? null : _hitsAt(_lanesAt(pointer)).firstOrNull;
        final cursor = pointer != null && pointer.dy >= _rulerHeight && _handleAt(pointer.dx) != _Drag.none
            ? SystemMouseCursors.resizeLeftRight
            : SystemMouseCursors.click;

        final lanes = SizedBox(
          width: width,
          height: _lanesHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // In / out range.
              if (inP != null)
                Positioned(
                  left: _x(inP),
                  width: outP != null && outP > inP ? _x(outP) - _x(inP) : 0,
                  top: 0,
                  bottom: 0,
                  child: ColoredBox(color: c.cued.withValues(alpha: 0.12)),
                ),
              for (final (i, _) in packed.indexed)
                Positioned(
                  left: 0,
                  right: 0,
                  top: laneTops[i],
                  height: 1,
                  child: ColoredBox(color: c.line),
                ),
              for (final b in blocks) _block(b, hovered == b.hit, names),
              if (inP != null) _handle(isIn: true, at: _x(inP)),
              if (inP != null && outP != null && outP > inP) _handle(isIn: false, at: _x(outP)),
              // Hover position
              if (_hover != null)
                Positioned(
                  left: _x(_hover!),
                  top: 0,
                  bottom: 0,
                  width: 1,
                  child: IgnorePointer(child: ColoredBox(color: c.fg.withValues(alpha: 0.25))),
                ),
              // Playhead
              ValueListenableBuilder<double>(
                valueListenable: widget.time,
                builder: (context, t, _) => Positioned(
                  left: _x(t) - 0.5,
                  top: 0,
                  bottom: 0,
                  width: 1,
                  child: IgnorePointer(child: ColoredBox(color: c.onair)),
                ),
              ),
            ],
          ),
        );

        final ruler = SizedBox(
          width: width,
          height: _rulerHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _RulerPainter(
                      pps: pps,
                      step: timelineTickStep(pps),
                      total: _total,
                      fps: fps,
                      from: win.from,
                      to: win.to,
                      colors: c,
                    ),
                  ),
                ),
              ),
              if (_hover != null)
                Positioned(
                  left: _x(_hover!),
                  top: 0,
                  child: IgnorePointer(
                    child: FractionalTranslation(
                      translation: const Offset(-0.5, 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: c.surface4,
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: c.shadowPop,
                        ),
                        child: Text(
                          toTimecode(_hover!, fps),
                          style: MamType.mono(size: MamType.xs2, color: c.fg),
                        ),
                      ),
                    ),
                  ),
                ),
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

        final area = Listener(
          onPointerSignal: _onSignal,
          onPointerPanZoomStart: (_) => _pinchFrom = _zoom,
          onPointerPanZoomUpdate: (e) {
            if (e.scale != 1) _zoomTo(_pinchFrom * e.scale, e.localPosition.dx - (_h.hasClients ? _h.offset : 0));
          },
          child: MouseRegion(
            cursor: cursor,
            onHover: (e) => _hoverAt(e.localPosition),
            onExit: (_) => setState(() {
              _hover = null;
              _pointer = null;
            }),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: _tapDown,
              onTapUp: _tapUp,
              onHorizontalDragStart: _dragStart,
              onHorizontalDragUpdate: _dragUpdate,
              onHorizontalDragEnd: (_) => _drag = _Drag.none,
              onSecondaryTapUp: (d) => _openMenu(d.localPosition, d.globalPosition),
              onLongPressStart: isDesktopPlatform ? null : (d) => _openMenu(d.localPosition, d.globalPosition),
              child: SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The ruler (with the playhead and hover times) stays on top while the
                    // lanes scroll.
                    ruler,
                    Expanded(
                      child: SingleChildScrollView(controller: _v, child: lanes),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        // Lane names stay put while the lanes scroll sideways, and follow them up and down.
        final caps = TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: c.fgFaint, letterSpacing: 0);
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
                height: _rulerHeight,
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
              ),
              Expanded(
                child: Listener(
                  onPointerSignal: (e) {
                    if (e is! PointerScrollEvent || !_v.hasClients) return;
                    final keys = HardwareKeyboard.instance;
                    if (keys.isControlPressed || keys.isMetaPressed) return;
                    _v.jumpTo((_v.offset + e.scrollDelta.dy).clamp(0.0, _v.position.maxScrollExtent));
                  },
                  child: SingleChildScrollView(
                    controller: _gutterV,
                    physics: const NeverScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          height: markersH,
                          padding: const EdgeInsets.fromLTRB(8, 9, 8, 0),
                          alignment: Alignment.topLeft,
                          child: Text(l10n.timelineMarkers, style: caps, maxLines: 1),
                        ),
                        Container(
                          height: trimsH,
                          padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                          alignment: Alignment.topLeft,
                          child: Text(l10n.timelineTrims, style: caps, maxLines: 1),
                        ),
                        for (final l in packed)
                          Container(
                            height: timelineLaneHeight(l.pack.rows),
                            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                            alignment: Alignment.topLeft,
                            decoration: BoxDecoration(
                              border: Border(top: BorderSide(color: c.line)),
                            ),
                            child: Text(l.lane.label, style: caps, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        // Room for the lanes' horizontal scrollbar, so both reach the same bottom.
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        return SizedBox(
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.surface1,
              border: Border(top: BorderSide(color: c.line)),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          gutter,
                          Expanded(
                            child: SingleChildScrollView(controller: _h, scrollDirection: Axis.horizontal, child: area),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (!widget.compact) Positioned(left: 0, right: 0, top: 0, child: _resizeEdge(height)),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Top edge: drag to resize, arrows nudge, double-click fits the lanes again.
  Widget _resizeEdge(double current) {
    final c = context.mam;
    final l10n = context.l10n;
    final touch = _touch;
    final lit = _resizeHover || _resizeFocus.hasFocus || _drag == _Drag.resize;
    return PlayerTip(
      message: l10n.timelineResizeTip,
      child: Semantics(
        label: l10n.timelineResize,
        slider: true,
        child: Focus(
          focusNode: _resizeFocus,
          onFocusChange: (_) => setState(() {}),
          onKeyEvent: (_, e) {
            if (e is KeyUpEvent) return KeyEventResult.ignored;
            if (e.logicalKey == LogicalKeyboardKey.arrowUp || e.logicalKey == LogicalKeyboardKey.arrowDown) {
              _nudgeHeight(e.logicalKey == LogicalKeyboardKey.arrowUp ? 24 : -24, current);
              return KeyEventResult.handled;
            }
            if (e.logicalKey == LogicalKeyboardKey.enter) {
              _setHeight(null);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeRow,
            onEnter: (_) => setState(() => _resizeHover = true),
            onExit: (_) => setState(() => _resizeHover = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: () => _setHeight(null),
              onVerticalDragStart: (d) {
                _drag = _Drag.resize;
                _resizeFrom = d.globalPosition.dy;
                _resizeStart = current;
              },
              onVerticalDragUpdate: (d) {
                final max = math.max(_minHeight, _parent - 120);
                _setHeight((_resizeStart + _resizeFrom - d.globalPosition.dy).clamp(_minHeight, max).roundToDouble());
              },
              onVerticalDragEnd: (_) {
                _drag = _Drag.none;
                _setHeight(_height, save: true);
              },
              child: SizedBox(
                height: touch ? 12 : 5,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    margin: EdgeInsets.only(top: touch ? 4 : 1),
                    width: 48,
                    height: 3,
                    decoration: BoxDecoration(
                      color: lit ? c.accent : c.lineStrong.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _block(_Block b, bool hover, bool names) {
    final h = b.hit;
    final m = h.mark;
    final fps = widget.fps;
    final Widget body;
    final String tip;
    if (m != null && m.marker) {
      tip = '${m.name} · ${toTimecode(m.start, fps)}';
      body = _MarkerView(mark: m, selected: b.selected, hover: hover, names: names);
    } else if (m != null) {
      tip = '${m.name} · ${toTimecode(m.start, fps)} – ${toTimecode(m.end, fps)}';
      body = _TrimView(mark: m, selected: b.selected, hover: hover, width: b.rect.width, fps: fps);
    } else {
      final item = h.item!;
      tip = item.title ?? '${item.label} · ${toTimecode(item.start, fps)} – ${toTimecode(item.end, fps)}';
      body = _LaneItemView(item: item, hover: hover, width: b.rect.width);
    }
    return Positioned.fromRect(
      rect: b.rect,
      child: Tooltip(
        message: tip,
        waitDuration: MamMotion.tooltip,
        // Hover only: the timeline handles every press itself.
        triggerMode: TooltipTriggerMode.manual,
        excludeFromSemantics: true,
        child: body,
      ),
    );
  }

  Widget _handle({required bool isIn, required double at}) {
    final c = context.mam;
    final touch = _touch;
    // Wider under a finger; the mark stays on the point.
    final half = touch ? 16.0 : 6.0;
    return Positioned(
      left: at - half,
      top: 0,
      bottom: 0,
      width: half * 2,
      child: Semantics(
        label: isIn ? context.l10n.timelineDragIn : context.l10n.timelineDragOut,
        child: IgnorePointer(
          child: _HandleBody(isIn: isIn, color: c.cued, half: half, touch: touch, hover: _pointerOn(isIn)),
        ),
      ),
    );
  }

  bool _pointerOn(bool isIn) {
    final p = _pointer;
    if (p == null || p.dy < _rulerHeight) return _drag == (isIn ? _Drag.inHandle : _Drag.outHandle);
    return _handleAt(p.dx) == (isIn ? _Drag.inHandle : _Drag.outHandle);
  }
}

class _MarkerView extends StatelessWidget {
  const _MarkerView({required this.mark, required this.selected, required this.hover, required this.names});
  final CloudMark mark;
  final bool selected;
  final bool hover;
  final bool names;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Row(
      children: [
        SizedBox(
          width: 10,
          child: Center(
            child: Transform.rotate(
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
          ),
        ),
        if (names) ...[
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              mark.name,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: MamType.xs2, color: selected ? c.fg : c.fgMuted),
            ),
          ),
        ],
      ],
    );
  }
}

class _TrimView extends StatelessWidget {
  const _TrimView({
    required this.mark,
    required this.selected,
    required this.hover,
    required this.width,
    required this.fps,
  });
  final CloudMark mark;
  final bool selected;
  final bool hover;
  final double width;
  final double fps;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final w = width;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: w > 12 ? 6 : 0),
      decoration: BoxDecoration(
        color: selected ? c.typeVideo : c.typeVideo.withValues(alpha: hover ? 0.75 : 0.5),
        border: Border.all(color: selected ? Colors.white : c.typeVideo.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: ClipRect(
        child: Row(
          children: [
            if (w > 40)
              Flexible(
                child: Text(
                  mark.name,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.xs2, fontWeight: FontWeight.w500, color: Colors.white),
                ),
              ),
            if (w > 140) ...[
              const Spacer(),
              const SizedBox(width: 6),
              Text(
                toTimecode(mark.end - mark.start, fps),
                style: MamType.mono(size: MamType.xs2, color: const Color(0xB3FFFFFF)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LaneItemView extends StatelessWidget {
  const _LaneItemView({required this.item, required this.hover, required this.width});
  final TimelineLaneItem item;
  final bool hover;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: width > 8 ? 4 : 0),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: hover ? Color.lerp(item.color, Colors.white, 0.1) : item.color,
      borderRadius: BorderRadius.circular(3),
    ),
    child: width > 44
        ? Text(
            item.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, height: 1.2, fontWeight: FontWeight.w500, color: Color(0xD9000000)),
          )
        : null,
  );
}

/// An amber in / out handle: the 2 px line, and the flag at its top (wider on hover).
class _HandleBody extends StatelessWidget {
  const _HandleBody({
    required this.isIn,
    required this.color,
    required this.half,
    required this.touch,
    required this.hover,
  });
  final bool isIn;
  final Color color;
  final double half;
  final bool touch;
  final bool hover;

  @override
  Widget build(BuildContext context) {
    final flag = touch ? 12.0 : (hover ? 10.0 : 8.0);
    final flagH = touch ? 16.0 : 12.0;
    const r = Radius.circular(6);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: isIn ? half : half - 2,
          top: 0,
          bottom: 0,
          width: 2,
          child: ColoredBox(color: color),
        ),
        Positioned(
          left: isIn ? half : half - flag,
          top: 0,
          width: flag,
          height: flagH,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: isIn
                  ? const BorderRadius.only(topRight: r, bottomRight: r)
                  : const BorderRadius.only(topLeft: r, bottomLeft: r),
            ),
          ),
        ),
      ],
    );
  }
}

/// Ruler: labelled ticks with four minor ticks between them (only those near the view).
class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.pps,
    required this.step,
    required this.total,
    required this.fps,
    required this.from,
    required this.to,
    required this.colors,
  });
  final double pps;
  final double step;
  final double total;
  final double fps;
  final double from;
  final double to;
  final MamColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = colors;
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = c.surface2)
      ..drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), Paint()..color = c.line);
    final major = Paint()..color = c.lineStrong;
    final minor = Paint()..color = c.line;
    final style = MamType.mono(size: MamType.xs2, color: c.fgFaint);
    final first = math.max(0, (from / step).floor()) * step;
    var n = 0;
    for (var s = first; s <= math.min(total, to) + 1e-6 && n < 2000; s += step, n++) {
      final x = (s * pps).floorToDouble();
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
      old.pps != pps ||
      old.step != step ||
      old.total != total ||
      old.fps != fps ||
      old.from != from ||
      old.to != to ||
      old.colors != colors;
}

/// The on-air playhead's head: 11 × 9 on the ruler, with its 1 px line.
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
            size: MamType.xs,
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
