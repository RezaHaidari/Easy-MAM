import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'feedback.dart';
import 'lucide_icons.dart';
import 'mam_form.dart';
import 'mam_menu.dart';

/// One column of a [MamPageGrid].
class MamGridColumn<T> {
  const MamGridColumn({
    required this.id,
    required this.header,
    this.width = 120,
    this.minWidth = 40,
    this.value,
    this.cell,
    this.sortable = true,
    this.resizable = true,
    this.align = TextAlign.start,
    this.mono = false,
    this.label,
  });

  final String id;
  final String header;
  final double width;
  final double minWidth;

  /// What the column holds: sorted, filtered, copied and exported by it.
  final Object? Function(T row)? value;

  /// How a cell looks (the value as text when not given).
  final Widget Function(BuildContext context, T row)? cell;
  final bool sortable;
  final bool resizable;
  final TextAlign align;

  /// Monospaced, tabular figures (times, sizes, IDs).
  final bool mono;

  /// Names the column in the column menus when [header] is empty.
  final String? label;

  String get name => header.isNotEmpty ? header : (label ?? id);
  bool get canSort => sortable && value != null;
}

/// Shown, ordered and sized columns, remembered per grid for this run of the app.
class _Prefs {
  final hidden = <String>{};
  List<String> order = [];
  final widths = <String, double>{};
}

final _prefs = <String, _Prefs>{};

/// The web's `DataGrid`: a dense list with sortable, resizable columns, a filter bar with the
/// row count and CSV export, row selection (click, ⌘-click, ⇧-click), keyboard navigation and
/// right-click menus (the screen's own items, then Copy and Table).
class MamPageGrid<T> extends StatefulWidget {
  const MamPageGrid({
    super.key,
    required this.data,
    required this.columns,
    required this.rowId,
    this.selection,
    this.onSelectionChanged,
    this.multiSelect = true,
    this.onActivate,
    this.onDeleteKey,
    this.rowMenu,
    this.emptyMenu,
    this.rowHeight = 24,
    this.loading = false,
    this.empty,
    this.toolbar = true,
    this.toolbarStart,
    this.toolbarBuilder,
    this.footer,
    this.storageKey,
    this.exportName = 'table',
    this.onEndReached,
    this.rowColor,
  });

  final List<T> data;
  final List<MamGridColumn<T>> columns;
  final String Function(T row) rowId;

  /// The selected rows' ids (kept by the grid when null).
  final Set<String>? selection;
  final ValueChanged<Set<String>>? onSelectionChanged;
  final bool multiSelect;
  final ValueChanged<T>? onActivate;
  final ValueChanged<List<T>>? onDeleteKey;

  /// The screen's own items for a right-click on [row] ([selected]: the rows it acts on).
  final List<MamMenuEntry> Function(T row, List<T> selected)? rowMenu;

  /// Items for a right-click on empty space.
  final List<MamMenuEntry> Function()? emptyMenu;
  final double rowHeight;
  final bool loading;
  final Widget? empty;

  /// The slim bar above the header: filter, row count, Columns and CSV.
  final bool toolbar;
  final Widget? toolbarStart;
  final Widget Function(Widget filter, List<MamMenuEntry> Function() options)? toolbarBuilder;
  final Widget? footer;

  /// Remembers column visibility, order and widths under this key.
  final String? storageKey;

  /// File name (without .csv) of Export CSV.
  final String exportName;

  /// Called when the last rows come into view (to load the next page).
  final VoidCallback? onEndReached;

  /// A tint for particular rows.
  final Color? Function(T row)? rowColor;

  @override
  State<MamPageGrid<T>> createState() => _MamPageGridState<T>();
}

class _MamPageGridState<T> extends State<MamPageGrid<T>> {
  final _focus = FocusNode(debugLabel: 'grid');
  final _filterFocus = FocusNode(debugLabel: 'grid filter');
  final _filter = TextEditingController();
  final _v = ScrollController();
  final _h = ScrollController();
  late _Prefs _p = widget.storageKey == null ? _Prefs() : (_prefs[widget.storageKey!] ??= _Prefs());
  String? _sortBy;
  var _descending = false;
  var _own = <String>{};
  var _cursor = -1;
  var _anchor = -1;
  String? _resizing;

  Set<String> get _sel => widget.selection ?? _own;

  void _setSel(Set<String> ids) {
    if (widget.onSelectionChanged != null) {
      widget.onSelectionChanged!(ids);
    } else {
      setState(() => _own = ids);
    }
  }

  @override
  void initState() {
    super.initState();
    _v.addListener(_scrolled);
  }

  @override
  void didUpdateWidget(MamPageGrid<T> old) {
    super.didUpdateWidget(old);
    if (old.storageKey != widget.storageKey) {
      _p = widget.storageKey == null ? _Prefs() : (_prefs[widget.storageKey!] ??= _Prefs());
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _filterFocus.dispose();
    _filter.dispose();
    _v.dispose();
    _h.dispose();
    super.dispose();
  }

  void _scrolled() {
    if (widget.onEndReached != null && _v.position.extentAfter < widget.rowHeight * 8) widget.onEndReached!();
  }

  // ---------------------------------------------------------------- columns

  List<MamGridColumn<T>> get _ordered {
    final byId = {for (final c in widget.columns) c.id: c};
    final ids = [
      for (final id in _p.order)
        if (byId.containsKey(id)) id,
      for (final c in widget.columns)
        if (!_p.order.contains(c.id)) c.id,
    ];
    return [for (final id in ids) byId[id]!];
  }

  List<MamGridColumn<T>> get _visible => [
    for (final c in _ordered)
      if (!_p.hidden.contains(c.id)) c,
  ];

  double _width(MamGridColumn<T> c) => _p.widths[c.id] ?? c.width;

  void _move(String id, int delta) {
    final ids = _ordered.map((c) => c.id).toList();
    final i = ids.indexOf(id), j = i + delta;
    if (i < 0 || j < 0 || j >= ids.length) return;
    final t = ids[i];
    ids[i] = ids[j];
    ids[j] = t;
    setState(() => _p.order = ids);
  }

  void _toggleColumn(String id) => setState(() {
    if (!_p.hidden.remove(id) && _visible.length > 1) _p.hidden.add(id);
  });

  void _resetColumns() => setState(() {
    _p.hidden.clear();
    _p.order = [];
    _p.widths.clear();
  });

  // ---------------------------------------------------------------- rows

  static String _text(Object? v) => switch (v) {
    null => '',
    final DateTime d => d.toIso8601String(),
    _ => '$v',
  };

  static int _compare(Object? a, Object? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    if (a is num && b is num) return a.compareTo(b);
    if (a is DateTime && b is DateTime) return a.compareTo(b);
    if (a is bool && b is bool) return a == b ? 0 : (a ? -1 : 1);
    return _text(a).toLowerCase().compareTo(_text(b).toLowerCase());
  }

  List<T> get _rows {
    final q = _filter.text.trim().toLowerCase();
    var rows = widget.data;
    if (q.isNotEmpty) {
      rows = [
        for (final r in rows)
          if (widget.columns.any((c) => c.value != null && _text(c.value!(r)).toLowerCase().contains(q))) r,
      ];
    }
    final by = widget.columns.where((c) => c.id == _sortBy && c.value != null).firstOrNull;
    if (by != null) {
      rows = [...rows]
        ..sort((a, b) => _descending ? _compare(by.value!(b), by.value!(a)) : _compare(by.value!(a), by.value!(b)));
    }
    return rows;
  }

  void _sort(String id, {bool? descending}) => setState(() {
    if (descending != null) {
      _sortBy = id;
      _descending = descending;
    } else if (_sortBy != id) {
      _sortBy = id;
      _descending = false;
    } else if (!_descending) {
      _descending = true;
    } else {
      _sortBy = null;
    }
  });

  void _select(List<T> rows, int i, {bool toggle = false, bool range = false}) {
    if (i < 0 || i >= rows.length) return;
    final id = widget.rowId(rows[i]);
    if (toggle && widget.multiSelect) {
      final next = {..._sel};
      if (!next.remove(id)) next.add(id);
      _anchor = i;
      _setSel(next);
    } else if (range && widget.multiSelect && _anchor >= 0) {
      final a = math.min(_anchor, i), b = math.max(_anchor, i);
      _setSel({for (final r in rows.sublist(a, b + 1)) widget.rowId(r)});
    } else {
      _anchor = i;
      _setSel({id});
    }
    setState(() => _cursor = i);
  }

  void _reveal(int i) {
    if (!_v.hasClients) return;
    final top = i * widget.rowHeight;
    final view = _v.position.viewportDimension;
    if (top < _v.offset) {
      _v.jumpTo(top);
    } else if (top + widget.rowHeight > _v.offset + view) {
      _v.jumpTo(top + widget.rowHeight - view);
    }
  }

  List<T> _selected(List<T> rows) => [
    for (final r in rows)
      if (_sel.contains(widget.rowId(r))) r,
  ];

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final command = keys.isMetaPressed || keys.isControlPressed;
    final k = e.logicalKey;
    if (widget.toolbar && command && k == LogicalKeyboardKey.keyF) {
      _filterFocus.requestFocus();
      return KeyEventResult.handled;
    }
    final rows = _rows;
    if (rows.isEmpty) return KeyEventResult.ignored;
    final page = math.max(1, ((_v.hasClients ? _v.position.viewportDimension : 240) / widget.rowHeight).floor() - 1);
    final at = _cursor < 0 ? -1 : _cursor;
    KeyEventResult move(int to) {
      final i = to.clamp(0, rows.length - 1);
      _select(rows, i, range: keys.isShiftPressed);
      _reveal(i);
      return KeyEventResult.handled;
    }

    if (k == LogicalKeyboardKey.arrowDown) return move(at + 1);
    if (k == LogicalKeyboardKey.arrowUp) return move(at - 1);
    if (k == LogicalKeyboardKey.pageDown) return move(at + page);
    if (k == LogicalKeyboardKey.pageUp) return move(at - page);
    if (k == LogicalKeyboardKey.home) return move(0);
    if (k == LogicalKeyboardKey.end) return move(rows.length - 1);
    if (k == LogicalKeyboardKey.enter && at >= 0 && widget.onActivate != null) {
      widget.onActivate!(rows[at]);
      return KeyEventResult.handled;
    }
    if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) && widget.onDeleteKey != null) {
      final sel = _selected(rows);
      if (sel.isEmpty) return KeyEventResult.ignored;
      widget.onDeleteKey!(sel);
      return KeyEventResult.handled;
    }
    if (command && k == LogicalKeyboardKey.keyA && widget.multiSelect) {
      _setSel({for (final r in rows) widget.rowId(r)});
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape && _sel.isNotEmpty) {
      _setSel({});
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------- export and copy

  String _rowValues(T r) => [
    for (final c in _visible)
      if (c.value != null) _text(c.value!(r)),
  ].join('\t');

  Future<void> _exportCsv() async {
    final cols = [
      for (final c in _visible)
        if (c.value != null) c,
    ];
    String cell(Object? v) {
      final text = _text(v);
      return RegExp(r'[",\n;]').hasMatch(text) ? '"${text.replaceAll('"', '""')}"' : text;
    }

    final lines = [
      cols.map((c) => cell(c.name)).join(','),
      for (final r in _rows) cols.map((c) => cell(c.value!(r))).join(','),
    ];
    final name = '${widget.exportName.replaceAll(RegExp(r'[^\w.-]+'), '-').toLowerCase()}.csv';
    final location = await getSaveLocation(suggestedName: name);
    if (location == null) return;
    await File(location.path).writeAsString('﻿${lines.join('\r\n')}');
  }

  // ---------------------------------------------------------------- menus

  List<MamMenuEntry> _tableMenu(BuildContext context) {
    final l10n = context.l10n;
    return [
      if (widget.toolbar)
        MamMenuItem(
          label: l10n.pgGridFilterRows,
          icon: LucideIcons.search,
          shortcut: '⌘F',
          onSelect: _filterFocus.requestFocus,
        ),
      MamMenuItem(label: l10n.pgGridArrange, icon: LucideIcons.columns, onSelect: () => _arrange(context, null)),
      MamMenuItem(
        label: l10n.pgGridExport,
        icon: LucideIcons.download,
        onSelect: _rows.isEmpty ? null : () => unawaited(_exportCsv()),
      ),
      MamMenuItem(label: l10n.pgGridReset, icon: LucideIcons.rotateCcw, onSelect: _resetColumns),
    ];
  }

  List<MamMenuEntry> _headerMenu(BuildContext context, MamGridColumn<T> col, Offset at) {
    final l10n = context.l10n;
    final ordered = _ordered;
    final i = ordered.indexOf(col);
    final visible = _visible.length;
    return [
      MamMenuLabel(col.name),
      if (col.canSort) ...[
        MamMenuItem(
          label: l10n.pgGridSortAsc,
          icon: LucideIcons.arrowUpNarrowWide,
          checked: _sortBy == col.id && !_descending,
          onSelect: () => _sort(col.id, descending: false),
        ),
        MamMenuItem(
          label: l10n.pgGridSortDesc,
          icon: LucideIcons.arrowDownWideNarrow,
          checked: _sortBy == col.id && _descending,
          onSelect: () => _sort(col.id, descending: true),
        ),
        if (_sortBy == col.id)
          MamMenuItem(label: l10n.pgGridClearSort, icon: LucideIcons.x, onSelect: () => setState(() => _sortBy = null)),
        const MamMenuSeparator(),
      ],
      MamMenuItem(
        label: l10n.pgGridMoveLeft,
        icon: LucideIcons.chevronLeft,
        onSelect: i <= 0 ? null : () => _move(col.id, -1),
      ),
      MamMenuItem(
        label: l10n.pgGridMoveRight,
        icon: LucideIcons.chevronRight,
        onSelect: i >= ordered.length - 1 ? null : () => _move(col.id, 1),
      ),
      MamMenuItem(
        label: l10n.pgGridHide(col.name),
        icon: LucideIcons.eyeOff,
        onSelect: visible <= 1 ? null : () => _toggleColumn(col.id),
      ),
      const MamMenuSeparator(),
      MamSubmenu(
        label: l10n.pgGridShowColumns,
        icon: LucideIcons.eye,
        items: [
          for (final c in ordered)
            MamMenuItem(
              label: c.name,
              icon: _p.hidden.contains(c.id) ? LucideIcons.eyeOff : LucideIcons.eye,
              checked: !_p.hidden.contains(c.id),
              onSelect: !_p.hidden.contains(c.id) && visible <= 1 ? null : () => _toggleColumn(c.id),
            ),
        ],
      ),
      MamMenuItem(label: l10n.pgGridArrange, icon: LucideIcons.columns, onSelect: () => _arrange(context, at)),
      MamMenuItem(label: l10n.pgGridReset, icon: LucideIcons.rotateCcw, onSelect: _resetColumns),
      const MamMenuSeparator(),
      MamMenuItem(
        label: l10n.pgGridExport,
        icon: LucideIcons.download,
        onSelect: _rows.isEmpty ? null : () => unawaited(_exportCsv()),
      ),
    ];
  }

  void _rowMenu(BuildContext context, List<T> rows, int i, Offset at, String cellText) {
    final l10n = context.l10n;
    final row = rows[i];
    if (!_sel.contains(widget.rowId(row))) _select(rows, i);
    final selected = _sel.contains(widget.rowId(row)) ? _selected(rows) : [row];
    final own = widget.rowMenu?.call(row, selected.isEmpty ? [row] : selected) ?? const [];
    final count = selected.length;
    unawaited(
      showMamMenu(
        context,
        position: at,
        entries: [
          ...own,
          if (own.isNotEmpty) const MamMenuSeparator(),
          MamSubmenu(
            label: l10n.pgGridCopy,
            icon: LucideIcons.copy,
            items: [
              MamMenuItem(
                label: l10n.pgGridCopyCell,
                onSelect: cellText.isEmpty ? null : () => unawaited(Clipboard.setData(ClipboardData(text: cellText))),
              ),
              MamMenuItem(
                label: count > 1 ? l10n.pgGridCopyRows(count) : l10n.pgGridCopyRow,
                onSelect: () => unawaited(
                  Clipboard.setData(
                    ClipboardData(text: count > 1 ? selected.map(_rowValues).join('\n') : _rowValues(row)),
                  ),
                ),
              ),
            ],
          ),
          MamSubmenu(label: l10n.pgGridTable, icon: LucideIcons.columns, items: _tableMenu(context)),
        ],
      ),
    );
  }

  Future<void> _arrange(BuildContext context, Offset? at) async {
    final box = context.findRenderObject() as RenderBox?;
    final point = at ?? box?.localToGlobal(const Offset(8, 32)) ?? Offset.zero;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (dialog, _, _) {
        final size = MediaQuery.sizeOf(dialog);
        return Stack(
          children: [
            Positioned(
              left: point.dx.clamp(8, math.max(8, size.width - 264)),
              top: (point.dy + 4).clamp(8, math.max(8, size.height - 380)),
              child: StatefulBuilder(builder: (context, rebuild) => _arrangePanel(dialog, () => rebuild(() {}))),
            ),
          ],
        );
      },
    );
  }

  Widget _arrangePanel(BuildContext context, VoidCallback rebuild) {
    final c = context.mam;
    final l10n = context.l10n;
    final cols = _ordered;
    final visible = _visible.length;
    Widget arrow(IconData icon, VoidCallback? onTap) => GestureDetector(
      onTap: onTap == null
          ? null
          : () {
              onTap();
              rebuild();
            },
      child: SizedBox(
        width: 20,
        height: 20,
        child: Icon(icon, size: 14, color: onTap == null ? c.fgMuted.withValues(alpha: 0.3) : c.fgMuted),
      ),
    );
    return Material(
      color: c.material,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MamRadius.popover),
        side: BorderSide(color: c.hairline, width: 0.5),
      ),
      child: Container(
        width: 256,
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.pgGridColumns, style: MamType.label(context)),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final (i, col) in cols.indexed)
                    SizedBox(
                      height: 28,
                      child: Row(
                        children: [
                          const SizedBox(width: 4),
                          Expanded(
                            child: MamCheckbox(
                              value: !_p.hidden.contains(col.id),
                              label: col.name,
                              onChanged: !_p.hidden.contains(col.id) && visible <= 1
                                  ? null
                                  : (_) {
                                      _toggleColumn(col.id);
                                      rebuild();
                                    },
                            ),
                          ),
                          arrow(LucideIcons.chevronUp, i == 0 ? null : () => _move(col.id, -1)),
                          arrow(LucideIcons.chevronDown, i == cols.length - 1 ? null : () => _move(col.id, 1)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      _resetColumns();
                      rebuild();
                    },
                    child: Row(
                      children: [
                        Icon(LucideIcons.rotateCcw, size: 12, color: c.fgFaint),
                        const SizedBox(width: 4),
                        Text(
                          l10n.pgGridResetDefault,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      height: 24,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.controlBg,
                        borderRadius: BorderRadius.circular(MamRadius.button),
                        boxShadow: c.controlEdge,
                      ),
                      child: Text(
                        l10n.pgGridDone,
                        style: TextStyle(fontSize: MamType.xs, color: c.controlFg),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final rows = _rows;
    final cols = _visible;
    final total = cols.fold<double>(0, (n, col) => n + _width(col));
    final selectedCount = _sel.length;

    final filterInput = MamInput(
      controller: _filter,
      focusNode: _filterFocus,
      icon: LucideIcons.search,
      placeholder: l10n.pgGridFilterRows,
      semanticLabel: l10n.pgGridFilterRows,
      clearable: true,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _focus.requestFocus(),
    );
    final toolbar =
        widget.toolbarBuilder?.call(filterInput, () => _tableMenu(context)) ??
        Container(
          height: usesDesktopSizes ? 32 : 44,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: c.surface1,
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              if (widget.toolbarStart != null) ...[widget.toolbarStart!, const SizedBox(width: 6)],
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 112, maxWidth: 224),
                  child: filterInput,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                [
                  _filter.text.isNotEmpty
                      ? l10n.pgGridRowsOf(rows.length, widget.data.length)
                      : l10n.pgGridRowCount(rows.length),
                  if (selectedCount > 0) l10n.pgGridSelected(selectedCount),
                ].join(' · '),
                style: MamType.mono(size: MamType.xs, color: c.fgFaint),
              ),
              const Spacer(),
              Builder(
                builder: (anchor) => _ToolbarLink(
                  icon: LucideIcons.columns,
                  label: l10n.pgGridColumns,
                  tooltip: l10n.pgGridColumnsTip,
                  onTap: () {
                    final box = anchor.findRenderObject()! as RenderBox;
                    unawaited(_arrange(context, box.localToGlobal(Offset(0, box.size.height))));
                  },
                ),
              ),
              _ToolbarLink(
                icon: LucideIcons.download,
                label: l10n.pgGridCsv,
                tooltip: l10n.pgGridCsvTip,
                onTap: rows.isEmpty ? null : () => unawaited(_exportCsv()),
              ),
            ],
          ),
        );

    final body = LayoutBuilder(
      builder: (context, box) {
        final width = math.max(total, box.maxWidth);
        final extra = width - total;
        double w(int i) => _width(cols[i]) + (i == cols.length - 1 ? extra : 0);
        final header = Container(
          height: 24,
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border(bottom: BorderSide(color: c.lineStrong)),
          ),
          child: Row(
            children: [for (var i = 0; i < cols.length; i++) _header(context, cols[i], w(i), i == cols.length - 1)],
          ),
        );
        Widget list;
        if (rows.isEmpty) {
          list = widget.loading ? const MamLoading() : (widget.empty ?? MamEmpty(title: l10n.pgGridNothing));
        } else {
          list = Scrollbar(
            controller: _v,
            child: ListView.builder(
              controller: _v,
              itemCount: rows.length,
              itemExtent: widget.rowHeight,
              itemBuilder: (context, i) => _row(context, rows, i, cols, w),
            ),
          );
        }
        final grid = SizedBox(
          width: width,
          child: Column(
            children: [
              header,
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onSecondaryTapUp: (d) => unawaited(
                    showMamMenu(
                      context,
                      position: d.globalPosition,
                      entries: [
                        ...?widget.emptyMenu?.call(),
                        if (widget.emptyMenu != null) const MamMenuSeparator(),
                        ..._tableMenu(context),
                      ],
                    ),
                  ),
                  child: list,
                ),
              ),
            ],
          ),
        );
        if (total <= box.maxWidth) return grid;
        return Scrollbar(
          controller: _h,
          child: SingleChildScrollView(controller: _h, scrollDirection: Axis.horizontal, child: grid),
        );
      },
    );

    return Focus(
      focusNode: _focus,
      onKeyEvent: _key,
      child: ColoredBox(
        color: c.surface1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.toolbar) toolbar,
            Expanded(child: body),
            if (widget.footer != null)
              Container(
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                  child: Row(children: [widget.footer!]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, MamGridColumn<T> col, double width, bool last) {
    final c = context.mam;
    final sorted = _sortBy == col.id;
    final align = switch (col.align) {
      TextAlign.right || TextAlign.end => MainAxisAlignment.end,
      TextAlign.center => MainAxisAlignment.center,
      _ => MainAxisAlignment.start,
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: col.canSort ? () => _sort(col.id) : null,
      onSecondaryTapUp: (d) => unawaited(
        showMamMenu(context, position: d.globalPosition, entries: _headerMenu(context, col, d.globalPosition)),
      ),
      child: Tooltip(
        message: context.l10n.pgGridHeaderTip,
        waitDuration: MamMotion.tooltip,
        child: Container(
          width: width,
          decoration: BoxDecoration(
            border: last ? null : Border(right: BorderSide(color: c.line)),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: align,
                  children: [
                    Flexible(
                      child: Text(
                        col.header,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MamType.label(context).copyWith(color: c.fgMuted),
                      ),
                    ),
                    if (sorted) ...[
                      const SizedBox(width: 4),
                      Text(_descending ? '▼' : '▲', style: TextStyle(fontSize: 8, color: c.accent)),
                    ],
                  ],
                ),
              ),
              if (col.resizable)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: -4,
                  width: 8,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeColumn,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) => setState(() => _resizing = col.id),
                      onHorizontalDragUpdate: (d) =>
                          setState(() => _p.widths[col.id] = math.max(col.minWidth, _width(col) + d.delta.dx)),
                      onHorizontalDragEnd: (_) => setState(() => _resizing = null),
                      onDoubleTap: () => setState(() => _p.widths.remove(col.id)),
                      child: ColoredBox(
                        color: _resizing == col.id ? c.accent.withValues(alpha: 0.5) : Colors.transparent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, List<T> rows, int i, List<MamGridColumn<T>> cols, double Function(int) w) {
    final c = context.mam;
    final row = rows[i];
    final selected = _sel.contains(widget.rowId(row));
    final focused = i == _cursor && _focus.hasFocus;
    String cellAt(double x) {
      var left = 0.0;
      for (var j = 0; j < cols.length; j++) {
        left += w(j);
        if (x < left) return cols[j].value == null ? '' : _text(cols[j].value!(row));
      }
      return '';
    }

    final tint = widget.rowColor?.call(row);
    final background = tint ?? (i.isOdd ? c.surface2.withValues(alpha: 0.35) : Colors.transparent);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        _focus.requestFocus();
        final keys = HardwareKeyboard.instance;
        if (keys.isShiftPressed) {
          _select(rows, i, range: true);
        } else if (keys.isMetaPressed || keys.isControlPressed) {
          _select(rows, i, toggle: true);
        } else if (!selected || _sel.length > 1) {
          _select(rows, i);
        } else {
          setState(() => _cursor = i);
        }
      },
      onDoubleTap: widget.onActivate == null ? null : () => widget.onActivate!(row),
      onSecondaryTapUp: (d) => _rowMenu(context, rows, i, d.globalPosition, cellAt(d.localPosition.dx)),
      onLongPressStart: isDesktopPlatform
          ? null
          : (d) => _rowMenu(context, rows, i, d.globalPosition, cellAt(d.localPosition.dx)),
      child: Container(
        decoration: BoxDecoration(
          color: background,
          border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
        ),
        foregroundDecoration: selected
            ? BoxDecoration(border: Border.all(color: c.accent, width: 2))
            : focused
            ? BoxDecoration(border: Border.all(color: c.accent))
            : null,
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: MamType.sm, color: c.fg),
          child: Row(
            children: [
              for (var j = 0; j < cols.length; j++)
                Container(
                  width: w(j),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: j == cols.length - 1
                      ? null
                      : BoxDecoration(
                          border: Border(right: BorderSide(color: c.line.withValues(alpha: 0.4))),
                        ),
                  alignment: switch (cols[j].align) {
                    TextAlign.right || TextAlign.end => Alignment.centerRight,
                    TextAlign.center => Alignment.center,
                    _ => Alignment.centerLeft,
                  },
                  child: ClipRect(child: _cell(context, cols[j], row)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, MamGridColumn<T> col, T row) {
    if (col.cell != null) return col.cell!(context, row);
    final text = col.value == null ? '' : _text(col.value!(row));
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: col.align,
      style: col.mono ? MamType.mono(size: MamType.sm, color: context.mam.fg) : null,
    );
  }
}

class _ToolbarLink extends StatefulWidget {
  const _ToolbarLink({required this.icon, required this.label, required this.tooltip, required this.onTap});

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  State<_ToolbarLink> createState() => _ToolbarLinkState();
}

class _ToolbarLinkState extends State<_ToolbarLink> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = _hover && widget.onTap != null;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Opacity(
            opacity: widget.onTap == null ? 0.4 : 1,
            child: Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: on ? c.surface4 : Colors.transparent,
                borderRadius: BorderRadius.circular(MamRadius.button),
              ),
              child: Row(
                children: [
                  Icon(widget.icon, size: 14, color: on ? c.fg : c.fgMuted),
                  const SizedBox(width: 4),
                  Text(
                    widget.label,
                    style: TextStyle(fontSize: MamType.xs, color: on ? c.fg : c.fgMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
