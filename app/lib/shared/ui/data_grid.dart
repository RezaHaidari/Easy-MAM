import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/ui/strings.dart';

import '../../app/theme.dart';
import '../../core/json.dart';
import 'lucide_icons.dart';
import 'mam_menu.dart';
import 'results/workspace.dart';

/// One column of a [MamDataGrid].
class GridColumn<T> {
  const GridColumn({
    required this.id,
    required this.header,
    required this.width,
    this.label,
    this.cell,
    this.text,
    this.sortValue,
    this.align = TextAlign.start,
    this.mono = false,
    this.sortable = true,
    this.resizable = true,
  });

  final String id;

  /// The header ('' for none).
  final String header;

  /// The name in the column menus when [header] is empty.
  final String? label;
  final double width;

  /// The cell (by default [text]).
  final Widget Function(BuildContext context, T row)? cell;

  /// The cell as text (copying, the default cell).
  final String Function(T row)? text;
  final Comparable<Object?>? Function(T row)? sortValue;
  final TextAlign align;
  final bool mono;
  final bool sortable;
  final bool resizable;

  String get name => header.isNotEmpty ? header : (label ?? id);
}

/// The web's `DataGrid` (`components/ui/data-grid.tsx`): a dense list with sortable,
/// resizable and reorderable columns (remembered per [storageKey]), row selection with
/// click / ⌘ / ⇧, the keyboard, and right-click menus (the row's own, Copy, Table).
class MamDataGrid<T> extends ConsumerStatefulWidget {
  const MamDataGrid({
    super.key,
    required this.rows,
    required this.columns,
    required this.rowId,
    required this.storageKey,
    this.selection = const {},
    this.onSelectionChange,
    this.onActivate,
    this.onRowClick,
    this.rowMenu,
    this.rowHeight = 24,
    this.onEndReached,
    this.onExtraKey,
    this.focusNode,
    this.rowWrapper,
    this.empty,
  });

  final List<T> rows;
  final List<GridColumn<T>> columns;
  final String Function(T row) rowId;
  final String storageKey;
  final Set<String> selection;
  final ValueChanged<List<String>>? onSelectionChange;
  final ValueChanged<T>? onActivate;
  final ValueChanged<T>? onRowClick;
  final List<MamMenuEntry> Function(T row, List<T> selected)? rowMenu;
  final double rowHeight;
  final VoidCallback? onEndReached;

  /// Keys the grid leaves to its page (Space for quick look); true when handled.
  final bool Function(KeyEvent e, T? row)? onExtraKey;
  final FocusNode? focusNode;

  /// Wraps each row (a drag source).
  final Widget Function(T row, Widget child)? rowWrapper;
  final Widget? empty;

  @override
  ConsumerState<MamDataGrid<T>> createState() => _MamDataGridState<T>();
}

class _MamDataGridState<T> extends ConsumerState<MamDataGrid<T>> {
  final _scroll = ScrollController();
  final _hscroll = ScrollController();
  late final FocusNode _focus = widget.focusNode ?? FocusNode(debugLabel: 'grid');
  String? _sortBy;
  var _desc = false;
  int _cursor = -1;
  int _anchor = -1;
  String? _lastClick;
  DateTime _lastClickAt = DateTime(0);
  final _sizing = <String, double>{};

  JsonMap get _prefs => asJsonMap(asJsonMap(ref.read(workspaceProvider).json['grids'])[widget.storageKey]);

  @override
  void initState() {
    super.initState();
    _sizing.addAll({for (final e in asJsonMap(_prefs['sizing']).entries) e.key: (e.value as num).toDouble()});
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < widget.rowHeight * 4) widget.onEndReached?.call();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _hscroll.dispose();
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  List<String> get _hidden => [for (final h in asJsonList(_prefs['hidden'])) '$h'];
  List<String> get _order => [for (final h in asJsonList(_prefs['order'])) '$h'];

  Future<void> _save({List<String>? hidden, List<String>? order}) {
    final p = _prefs;
    return ref.setWorkspace({
      'grids': {
        ...asJsonMap(ref.read(workspaceProvider).json['grids']),
        widget.storageKey: {
          'sizing': {..._sizing},
          'hidden': hidden ?? asJsonList(p['hidden']),
          'order': order ?? asJsonList(p['order']),
        },
      },
    });
  }

  /// All columns in their order (hidden ones too).
  List<GridColumn<T>> get _ordered {
    final order = _order;
    final cols = [...widget.columns];
    if (order.isEmpty) return cols;
    cols.sort((a, b) {
      final i = order.indexOf(a.id), j = order.indexOf(b.id);
      return (i < 0 ? 999 : i).compareTo(j < 0 ? 999 : j);
    });
    return cols;
  }

  List<GridColumn<T>> get _visible => [
    for (final c in _ordered)
      if (!_hidden.contains(c.id)) c,
  ];

  double _w(GridColumn<T> c) => _sizing[c.id] ?? c.width;

  List<T> get _rows {
    final col = widget.columns.where((c) => c.id == _sortBy).firstOrNull;
    if (col == null) return widget.rows;
    Comparable<Object?>? key(T r) => col.sortValue?.call(r) ?? col.text?.call(r);
    final list = [...widget.rows];
    list.sort((a, b) {
      final x = key(a), y = key(b);
      final c = x == null ? (y == null ? 0 : -1) : (y == null ? 1 : x.compareTo(y));
      return _desc ? -c : c;
    });
    return list;
  }

  void _setSel(List<String> ids) => widget.onSelectionChange?.call(ids);

  void _select(List<T> rows, int i, {required bool toggle, required bool range}) {
    final id = widget.rowId(rows[i]);
    if (range && _anchor >= 0) {
      final (a, b) = (math.min(_anchor, i), math.max(_anchor, i));
      _setSel([for (var k = a; k <= b; k++) widget.rowId(rows[k])]);
    } else if (toggle) {
      final sel = [...widget.selection];
      sel.contains(id) ? sel.remove(id) : sel.add(id);
      _setSel(sel);
      _anchor = i;
    } else {
      _setSel([id]);
      _anchor = i;
    }
    setState(() => _cursor = i);
  }

  void _click(List<T> rows, int i) {
    _focus.requestFocus();
    final keys = HardwareKeyboard.instance;
    final toggle = keys.isMetaPressed || keys.isControlPressed;
    final range = keys.isShiftPressed;
    final id = widget.rowId(rows[i]);
    final now = DateTime.now();
    final double =
        !toggle && !range && _lastClick == id && now.difference(_lastClickAt) < const Duration(milliseconds: 400);
    _lastClick = id;
    _lastClickAt = double ? DateTime(0) : now;
    _select(rows, i, toggle: toggle, range: range);
    widget.onRowClick?.call(rows[i]);
    if (double) widget.onActivate?.call(rows[i]);
  }

  void _reveal(int i) {
    if (!_scroll.hasClients) return;
    final top = i * widget.rowHeight;
    final p = _scroll.position;
    if (top < p.pixels) {
      _scroll.jumpTo(top);
    } else if (top + widget.rowHeight > p.pixels + p.viewportDimension) {
      _scroll.jumpTo(math.min(p.maxScrollExtent, top + widget.rowHeight - p.viewportDimension));
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final rows = _rows;
    final row = _cursor >= 0 && _cursor < rows.length ? rows[_cursor] : null;
    if (widget.onExtraKey?.call(e, row) ?? false) return KeyEventResult.handled;
    final keys = HardwareKeyboard.instance;
    final ctrl = keys.isMetaPressed || keys.isControlPressed;
    final page = _scroll.hasClients
        ? math.max(1, (_scroll.position.viewportDimension / widget.rowHeight).floor() - 1)
        : 10;
    int? to;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        to = _cursor + 1;
      case LogicalKeyboardKey.arrowUp:
        to = _cursor - 1;
      case LogicalKeyboardKey.pageDown:
        to = _cursor + page;
      case LogicalKeyboardKey.pageUp:
        to = _cursor - page;
      case LogicalKeyboardKey.home:
        to = 0;
      case LogicalKeyboardKey.end:
        to = rows.length - 1;
      case LogicalKeyboardKey.enter:
        if (row != null) widget.onActivate?.call(row);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        if (widget.selection.isEmpty) return KeyEventResult.ignored;
        _setSel(const []);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.keyA when ctrl:
        _setSel([for (final r in rows) widget.rowId(r)]);
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
    if (rows.isEmpty) return KeyEventResult.handled;
    final i = to.clamp(0, rows.length - 1);
    _select(rows, i, toggle: false, range: keys.isShiftPressed);
    widget.onRowClick?.call(rows[i]);
    _reveal(i);
    return KeyEventResult.handled;
  }

  void _moveColumn(String id, int by) {
    final ids = [for (final c in _ordered) c.id];
    final i = ids.indexOf(id);
    final j = (i + by).clamp(0, ids.length - 1);
    ids
      ..removeAt(i)
      ..insert(j, id);
    unawaited(_save(order: ids));
    setState(() {});
  }

  void _toggleColumn(String id) {
    final hidden = _hidden;
    hidden.contains(id) ? hidden.remove(id) : hidden.add(id);
    unawaited(_save(hidden: hidden));
    setState(() {});
  }

  void _resetColumns() {
    _sizing.clear();
    unawaited(_save(hidden: const [], order: const []));
    setState(() {});
  }

  List<MamMenuEntry> _gridMenu() => [
    MamSubmenu(
      label: tr.libShowColumns,
      icon: LucideIcons.eye,
      items: [
        for (final c in _ordered)
          MamMenuItem(
            label: c.name,
            icon: _hidden.contains(c.id) ? LucideIcons.eyeOff : LucideIcons.eye,
            checked: !_hidden.contains(c.id),
            disabled: !_hidden.contains(c.id) && _visible.length <= 1,
            onSelect: () => _toggleColumn(c.id),
          ),
      ],
    ),
    MamMenuItem(label: tr.libResetColumns, icon: LucideIcons.rotateCcw, onSelect: _resetColumns),
  ];

  List<MamMenuEntry> _headerMenu(GridColumn<T> c) {
    final vis = _visible;
    final at = vis.indexOf(c);
    return [
      if (c.sortable) ...[
        MamMenuItem(
          label: tr.libSortAscending,
          icon: LucideIcons.arrowUpNarrowWide,
          checked: _sortBy == c.id && !_desc,
          onSelect: () => setState(() {
            _sortBy = c.id;
            _desc = false;
          }),
        ),
        MamMenuItem(
          label: tr.libSortDescending,
          icon: LucideIcons.arrowDownWideNarrow,
          checked: _sortBy == c.id && _desc,
          onSelect: () => setState(() {
            _sortBy = c.id;
            _desc = true;
          }),
        ),
        if (_sortBy == c.id)
          MamMenuItem(label: tr.libClearSort, icon: LucideIcons.x, onSelect: () => setState(() => _sortBy = null)),
        const MamMenuSeparator(),
      ],
      MamMenuItem(
        label: tr.libMoveLeft,
        icon: LucideIcons.chevronLeft,
        disabled: at <= 0,
        onSelect: () => _moveColumn(c.id, -1),
      ),
      MamMenuItem(
        label: tr.libMoveRight,
        icon: LucideIcons.chevronRight,
        disabled: at >= vis.length - 1,
        onSelect: () => _moveColumn(c.id, 1),
      ),
      MamMenuItem(
        label: tr.libHideN(c.name),
        icon: LucideIcons.eyeOff,
        disabled: vis.length <= 1,
        title: vis.length <= 1 ? tr.libAtLeastOneColumnStaysVisible : null,
        onSelect: () => _toggleColumn(c.id),
      ),
      const MamMenuSeparator(),
      ..._gridMenu(),
    ];
  }

  String _cellText(GridColumn<T> c, T row) => c.text?.call(row) ?? '';

  List<MamMenuEntry> _rowMenu(List<T> rows, int i, GridColumn<T>? col) {
    final row = rows[i];
    final selected = [
      for (final r in rows)
        if (widget.selection.contains(widget.rowId(r))) r,
    ];
    final own = widget.rowMenu?.call(row, selected) ?? const <MamMenuEntry>[];
    final count = selected.contains(row) ? selected.length : 1;
    String rowText(T r) => [for (final c in _visible) _cellText(c, r)].join('\t');
    final cell = col == null ? '' : _cellText(col, row);
    return [
      ...own,
      if (own.isNotEmpty) const MamMenuSeparator(),
      MamSubmenu(
        label: tr.libCopy,
        icon: LucideIcons.copy,
        items: [
          MamMenuItem(
            label: tr.libCopyCell,
            disabled: cell.isEmpty,
            onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: cell))),
          ),
          MamMenuItem(
            label: count > 1 ? tr.libCopyNRows(count) : tr.libCopyRow,
            onSelect: () => unawaited(
              Clipboard.setData(ClipboardData(text: count > 1 ? selected.map(rowText).join('\n') : rowText(row))),
            ),
          ),
        ],
      ),
      MamSubmenu(label: tr.libTable, icon: LucideIcons.columns, items: _gridMenu()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final rows = _rows;
    final cols = _visible;
    final total = cols.fold<double>(0, (s, col) => s + _w(col));
    return Focus(
      focusNode: _focus,
      onKeyEvent: _key,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = math.max(total, box.maxWidth);
          double last(GridColumn<T> col) => col == cols.last ? _w(col) + (width - total) : _w(col);
          final header = Container(
            height: 24,
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.lineStrong)),
            ),
            child: Row(
              children: [
                for (final col in cols)
                  _HeaderCell(
                    width: last(col),
                    column: col,
                    sorted: _sortBy == col.id ? (_desc ? -1 : 1) : 0,
                    onSort: col.sortable
                        ? () => setState(() {
                            if (_sortBy != col.id) {
                              _sortBy = col.id;
                              _desc = false;
                            } else if (!_desc) {
                              _desc = true;
                            } else {
                              _sortBy = null;
                            }
                          })
                        : null,
                    onMenu: (at) => unawaited(showMamMenu(context, position: at, entries: _headerMenu(col))),
                    onResize: col.resizable
                        ? (dx) => setState(() => _sizing[col.id] = math.max(40, _w(col) + dx))
                        : null,
                    onResizeEnd: () => unawaited(_save()),
                    onResetSize: () {
                      setState(() => _sizing.remove(col.id));
                      unawaited(_save());
                    },
                    last: col == cols.last,
                  ),
              ],
            ),
          );
          final body = rows.isEmpty
              ? (widget.empty ?? const SizedBox.shrink())
              : ListView.builder(
                  controller: _scroll,
                  itemExtent: widget.rowHeight,
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final row = rows[i];
                    final on = widget.selection.contains(widget.rowId(row));
                    Widget r = _GridRow(
                      height: widget.rowHeight,
                      odd: i.isOdd,
                      selected: on,
                      focused: i == _cursor && _focus.hasFocus,
                      onDown: () => _click(rows, i),
                      onMenu: (at, x) {
                        if (!on) _select(rows, i, toggle: false, range: false);
                        var acc = 0.0;
                        GridColumn<T>? col;
                        for (final k in cols) {
                          acc += last(k);
                          if (x < acc) {
                            col = k;
                            break;
                          }
                        }
                        unawaited(showMamMenu(context, position: at, entries: _rowMenu(rows, i, col)));
                      },
                      cells: [
                        for (final col in cols)
                          Container(
                            width: last(col),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: switch (col.align) {
                              TextAlign.end || TextAlign.right => AlignmentDirectional.centerEnd,
                              TextAlign.center => Alignment.center,
                              _ => AlignmentDirectional.centerStart,
                            },
                            decoration: col == cols.last
                                ? null
                                : BoxDecoration(
                                    border: BorderDirectional(end: BorderSide(color: c.line.withValues(alpha: 0.4))),
                                  ),
                            child: DefaultTextStyle.merge(
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: col.mono
                                  ? MamType.mono(size: MamType.sm, color: c.fg)
                                  : TextStyle(fontSize: MamType.sm, color: c.fg),
                              child: col.cell?.call(context, row) ?? Text(_cellText(col, row)),
                            ),
                          ),
                      ],
                    );
                    if (widget.rowWrapper != null) r = widget.rowWrapper!(row, r);
                    return r;
                  },
                );
          return ColoredBox(
            color: c.surface1,
            child: Scrollbar(
              controller: _hscroll,
              notificationPredicate: (n) => n.depth == 0 && n.metrics.axis == Axis.horizontal,
              child: SingleChildScrollView(
                controller: _hscroll,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  height: box.maxHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      Expanded(child: body),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HeaderCell<T> extends StatefulWidget {
  const _HeaderCell({
    required this.width,
    required this.column,
    required this.sorted,
    required this.onSort,
    required this.onMenu,
    required this.onResize,
    required this.onResizeEnd,
    required this.onResetSize,
    required this.last,
  });

  final double width;
  final GridColumn<T> column;
  final int sorted;
  final VoidCallback? onSort;
  final ValueChanged<Offset> onMenu;
  final ValueChanged<double>? onResize;
  final VoidCallback onResizeEnd;
  final VoidCallback onResetSize;
  final bool last;

  @override
  State<_HeaderCell<T>> createState() => _HeaderCellState<T>();
}

class _HeaderCellState<T> extends State<_HeaderCell<T>> {
  var _resizing = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final col = widget.column;
    final align = col.align == TextAlign.end || col.align == TextAlign.right
        ? MainAxisAlignment.end
        : col.align == TextAlign.center
        ? MainAxisAlignment.center
        : MainAxisAlignment.start;
    return SizedBox(
      width: widget.width,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onSort,
              onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
              child: Tooltip(
                message: col.sortable ? tr.libClickToSortRightClickFor : tr.libRightClickForColumns,
                waitDuration: const Duration(milliseconds: 900),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: widget.last
                      ? null
                      : BoxDecoration(
                          border: BorderDirectional(end: BorderSide(color: c.line)),
                        ),
                  child: Row(
                    mainAxisAlignment: align,
                    children: [
                      Flexible(
                        child: Text(
                          col.header,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.fgMuted),
                        ),
                      ),
                      if (widget.sorted != 0) ...[
                        const SizedBox(width: 4),
                        Text(widget.sorted > 0 ? '▲' : '▼', style: TextStyle(fontSize: 9, color: c.accent)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (widget.onResize != null)
            PositionedDirectional(
              top: 0,
              bottom: 0,
              end: -4,
              width: 8,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onHorizontalDragStart: (_) => setState(() => _resizing = true),
                  onHorizontalDragUpdate: (d) => widget.onResize!(d.delta.dx),
                  onHorizontalDragEnd: (_) {
                    setState(() => _resizing = false);
                    widget.onResizeEnd();
                  },
                  onDoubleTap: widget.onResetSize,
                  child: ColoredBox(color: _resizing ? c.accent.withValues(alpha: 0.5) : Colors.transparent),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GridRow extends StatelessWidget {
  const _GridRow({
    required this.height,
    required this.odd,
    required this.selected,
    required this.focused,
    required this.onDown,
    required this.onMenu,
    required this.cells,
  });

  final double height;
  final bool odd;
  final bool selected;
  final bool focused;
  final VoidCallback onDown;
  final void Function(Offset global, double localX) onMenu;
  final List<Widget> cells;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onDown(),
      onSecondaryTapUp: (d) => onMenu(d.globalPosition, d.localPosition.dx),
      child: Container(
        height: height,
        foregroundDecoration: selected
            ? BoxDecoration(border: Border.all(color: c.accent, width: 2))
            : focused
            ? BoxDecoration(border: Border.all(color: c.accent))
            : null,
        decoration: BoxDecoration(
          color: odd ? c.surface2.withValues(alpha: 0.35) : null,
          border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells),
      ),
    );
  }
}
