import 'dart:collection' show UnmodifiableSetView;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';

/// The selected items of a results view, as Finder and the web app select: a click picks
/// one, ⌘ (Ctrl) adds or removes, ⇧ picks the range from the last click, a double click
/// opens. On touch screens a tap opens, unless [selecting] (iOS "Select" mode) is on.
class SelectionController extends ChangeNotifier {
  final _ids = <String>{}; // insertion-ordered
  int? _anchor;
  bool _selecting = false;

  // The last click, to tell a double click.
  String? _lastClick;
  DateTime _lastClickAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const doubleClick = Duration(milliseconds: 400);

  Set<String> get ids => UnmodifiableSetView(_ids);
  int get count => _ids.length;
  bool get isEmpty => _ids.isEmpty;
  bool get isNotEmpty => _ids.isNotEmpty;
  bool contains(String id) => _ids.contains(id);

  /// The one selected item (null when none or several).
  String? get single => _ids.length == 1 ? _ids.first : null;

  /// iOS select mode: taps pick items instead of opening them.
  bool get selecting => _selecting;
  set selecting(bool on) {
    if (on == _selecting) return;
    _selecting = on;
    if (!on) _ids.clear();
    notifyListeners();
  }

  int? get anchor => _anchor;

  /// A click (desktop) on the item at [index]. Returns true when it was a double click
  /// (the caller opens the item).
  bool click(String id, int index, {required String? Function(int) idAt, bool? toggle, bool? range}) {
    final keys = HardwareKeyboard.instance;
    toggle ??= keys.isMetaPressed || keys.isControlPressed;
    range ??= keys.isShiftPressed;
    final now = DateTime.now();
    final double = !toggle && !range && _lastClick == id && now.difference(_lastClickAt) < doubleClick;
    _lastClick = id;
    _lastClickAt = double ? DateTime.fromMillisecondsSinceEpoch(0) : now;
    if (range && _anchor != null) {
      final (a, b) = (math.min(_anchor!, index), math.max(_anchor!, index));
      if (!toggle) _ids.clear();
      for (var i = a; i <= b; i++) {
        final other = idAt(i);
        if (other != null) _ids.add(other);
      }
    } else if (toggle) {
      if (!_ids.remove(id)) _ids.add(id);
      _anchor = index;
    } else {
      _ids
        ..clear()
        ..add(id);
      _anchor = index;
    }
    notifyListeners();
    return double;
  }

  /// A tap in select mode (touch): adds or removes the item.
  void toggle(String id, int index) {
    if (!_ids.remove(id)) _ids.add(id);
    _anchor = index;
    notifyListeners();
  }

  void select(Iterable<String> ids, {bool add = false, int? anchor}) {
    if (!add) _ids.clear();
    _ids.addAll(ids);
    if (anchor != null) _anchor = anchor;
    notifyListeners();
  }

  void replace(Set<String> ids) {
    if (setEquals(ids, _ids)) return;
    _ids
      ..clear()
      ..addAll(ids);
    notifyListeners();
  }

  void clear() {
    if (_ids.isEmpty && !_selecting) return;
    _ids.clear();
    _selecting = false;
    notifyListeners();
  }

  /// Drops ids that are no longer shown (removed from the library).
  void retain(bool Function(String id) keep) {
    final before = _ids.length;
    _ids.removeWhere((id) => !keep(id));
    if (_ids.length != before) notifyListeners();
  }
}

/// Registers the tiles of a results view with their boxes, for the rubber band.
class TileRegistry {
  final _boxes = <String, RenderBox>{};

  void _add(String id, RenderBox box) => _boxes[id] = box;
  void _remove(String id, RenderBox box) {
    if (identical(_boxes[id], box)) _boxes.remove(id);
  }

  /// The tiles on screen, by their rectangles in global coordinates.
  Iterable<(String, Rect)> visible() sync* {
    for (final MapEntry(key: id, value: box) in _boxes.entries) {
      if (!box.attached || !box.hasSize) continue;
      yield (id, box.localToGlobal(Offset.zero) & box.size);
    }
  }

  bool hits(Offset global) => visible().any((t) => t.$2.contains(global));
}

/// One tile of a results view: drawn selected (accent edge and tint) and known to the
/// rubber band.
class SelectableTile extends StatefulWidget {
  const SelectableTile({
    super.key,
    required this.id,
    required this.registry,
    required this.selected,
    required this.child,
    this.radius = MamRadius.card,
    this.showSelection = true,
  });

  final String id;
  final TileRegistry registry;
  final bool selected;
  final Widget child;
  final double radius;

  /// Draws the selection over the tile (off when the tile draws its own).
  final bool showSelection;

  @override
  State<SelectableTile> createState() => _SelectableTileState();
}

class _SelectableTileState extends State<SelectableTile> {
  RenderBox? _box;

  void _register() {
    final box = context.findRenderObject();
    if (box is RenderBox && !identical(box, _box)) {
      if (_box != null) widget.registry._remove(widget.id, _box!);
      _box = box;
      widget.registry._add(widget.id, box);
    }
  }

  @override
  void didUpdateWidget(SelectableTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id && _box != null) {
      oldWidget.registry._remove(oldWidget.id, _box!);
      _box = null;
    }
  }

  @override
  void dispose() {
    if (_box != null) widget.registry._remove(widget.id, _box!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _register();
    });
    if (!widget.showSelection) return widget.child;
    final c = context.mam;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (widget.selected)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(widget.radius),
                  border: Border.all(color: c.accent, width: 2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Drag on empty space to select the tiles a rectangle touches (mouse only; ⇧ or ⌘ adds
/// to the selection). A click on empty space clears it. Near the top or bottom edge the
/// view scrolls along.
class MarqueeSelector extends StatefulWidget {
  const MarqueeSelector({
    super.key,
    required this.selection,
    required this.registry,
    required this.child,
    this.scroll,
    this.enabled = true,
    this.onEmptyClick,
    this.onBegin,
    this.skip,
  });

  /// A press that belongs to something else (the second half of a double-click that began
  /// on a tile): no rubber band, no clearing.
  final bool Function(PointerDownEvent e)? skip;

  /// A click on empty space (it clears the selection unless ⇧ or ⌘ was held).
  final VoidCallback? onEmptyClick;

  /// A rubber band started.
  final VoidCallback? onBegin;

  final SelectionController selection;
  final TileRegistry registry;
  final ScrollController? scroll;
  final bool enabled;
  final Widget child;

  @override
  State<MarqueeSelector> createState() => _MarqueeSelectorState();
}

class _MarqueeSelectorState extends State<MarqueeSelector> {
  Offset? _start; // global
  Offset? _now;
  bool _dragging = false;
  Set<String> _base = const {};
  final _hits = <String>{};

  Rect? get _rect => _start == null || _now == null || !_dragging ? null : Rect.fromPoints(_start!, _now!);

  /// [_rect] in this widget's coordinates (for painting).
  Rect? _local;

  void _down(PointerDownEvent e) {
    if (!widget.enabled || e.kind != PointerDeviceKind.mouse || e.buttons != kPrimaryButton) return;
    if (widget.skip?.call(e) ?? false) return;
    if (widget.registry.hits(e.position)) return; // on a tile: its own click
    _start = e.position;
    _now = e.position;
    _dragging = false;
    final keys = HardwareKeyboard.instance;
    final add = keys.isShiftPressed || keys.isMetaPressed || keys.isControlPressed;
    _base = add ? widget.selection.ids.toSet() : const {};
    _hits.clear();
  }

  void _move(PointerMoveEvent e) {
    if (_start == null) return;
    _now = e.position;
    if (!_dragging && (_now! - _start!).distance < 4) return;
    if (!_dragging) widget.onBegin?.call();
    _dragging = true;
    _autoScroll(e.position);
    final rect = _rect!;
    for (final (id, r) in widget.registry.visible()) {
      if (r.overlaps(rect)) {
        _hits.add(id);
      } else {
        _hits.remove(id);
      }
    }
    widget.selection.replace({..._base, ..._hits});
    final box = context.findRenderObject() as RenderBox?;
    setState(() => _local = box == null ? null : rect.shift(-box.localToGlobal(Offset.zero)));
  }

  void _autoScroll(Offset global) {
    final scroll = widget.scroll;
    final box = context.findRenderObject() as RenderBox?;
    if (scroll == null || !scroll.hasClients || box == null) return;
    final local = box.globalToLocal(global);
    const edge = 48.0;
    double delta = 0;
    if (local.dy < edge) delta = -(edge - local.dy).clamp(0.0, 36.0);
    if (local.dy > box.size.height - edge) delta = (local.dy - (box.size.height - edge)).clamp(0.0, 36.0);
    if (delta == 0) return;
    final p = scroll.position;
    final to = (p.pixels + delta).clamp(p.minScrollExtent, p.maxScrollExtent).toDouble();
    final moved = to - p.pixels;
    if (moved != 0) {
      scroll.jumpTo(to);
      // The start point moves with the content.
      _start = _start!.translate(0, -moved);
    }
  }

  void _up(PointerEvent e) {
    if (_start != null && !_dragging && _base.isEmpty) {
      // A click on empty space.
      widget.selection.clear();
      widget.onEmptyClick?.call();
    }
    _start = _now = null;
    if (_dragging) {
      setState(() {
        _dragging = false;
        _local = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rect = _dragging ? _local : null;
    final c = context.mam;
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: Stack(
        children: [
          widget.child,
          if (rect != null)
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _MarqueePainter(rect, c.accent))),
            ),
        ],
      ),
    );
  }
}

class _MarqueePainter extends CustomPainter {
  _MarqueePainter(this.rect, this.color);
  final Rect rect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(rect, Paint()..color = color.withValues(alpha: 0.15))
      ..drawRect(
        rect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
  }

  @override
  bool shouldRepaint(_MarqueePainter old) => old.rect != rect || old.color != color;
}
