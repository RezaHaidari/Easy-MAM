import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';


import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../platform/export_file.dart';
import '../../../shared/ui/lucide_icons.dart';
import '../cloud_asset_tabs.dart';
import '../../../shared/widgets/menu_entries.dart';

/// A column of [AssetGrid].
class GridColumn<T> {
  const GridColumn({
    required this.id,
    required this.header,
    required this.width,
    required this.text,
    this.cell,
    this.mono = false,
    this.alignEnd = false,
  });
  final String id;
  final String header;
  final double width;

  /// The cell as text (filtering, CSV); [cell] draws it when given.
  final String Function(T row) text;
  final Widget Function(BuildContext context, T row)? cell;
  final bool mono;
  final bool alignEnd;
}

/// The side panels' table, as the web's `DataGrid` there: a toolbar (the panel's buttons, a
/// "Filter rows" field, the row count, CSV), a 24 px header in label caps, zebra rows with
/// the accent outline when selected; a click selects, a double-click (or Enter) opens, the
/// right-click menu acts, Delete removes.
class AssetGrid<T> extends StatefulWidget {
  const AssetGrid({
    super.key,
    required this.rows,
    required this.columns,
    required this.rowId,
    this.rowHeight = 28,
    this.toolbarStart = const [],
    this.selected,
    this.onSelect,
    this.onActivate,
    this.rowMenu,
    this.onDelete,
    this.empty,
    this.loading = false,
    this.exportName,
    this.highlight,
  });

  final List<T> rows;
  final List<GridColumn<T>> columns;
  final String Function(T row) rowId;
  final double rowHeight;
  final List<Widget> toolbarStart;
  final String? selected;
  final ValueChanged<T>? onSelect;
  final ValueChanged<T>? onActivate;
  final List<MenuEntry> Function(T row)? rowMenu;
  final ValueChanged<T>? onDelete;
  final Widget? empty;
  final bool loading;

  /// The CSV's file name (without the extension); no CSV button when null.
  final String? exportName;

  /// Rows drawn with the "hit" fill (the caption line playing).
  final bool Function(T row)? highlight;

  @override
  State<AssetGrid<T>> createState() => _AssetGridState<T>();
}

class _AssetGridState<T> extends State<AssetGrid<T>> {
  final _filter = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _rowScroll = ScrollController();

  @override
  void dispose() {
    _filter.dispose();
    _focus.dispose();
    _scroll.dispose();
    _rowScroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.selected != null) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(widget.selected!));
  }

  @override
  void didUpdateWidget(AssetGrid<T> old) {
    super.didUpdateWidget(old);
    // A newly selected row out of view is scrolled to (picked elsewhere, as the web's DataGrid).
    if (widget.selected != null && widget.selected != old.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(widget.selected!));
    }
  }

  void _reveal(String id) {
    if (!mounted || !_rowScroll.hasClients) return;
    final i = _shown.indexWhere((r) => widget.rowId(r) == id);
    if (i < 0) return;
    final p = _rowScroll.position;
    final top = i * widget.rowHeight, bottom = top + widget.rowHeight;
    if (top < p.pixels) {
      _rowScroll.jumpTo(top.clamp(p.minScrollExtent, p.maxScrollExtent));
    } else if (bottom > p.pixels + p.viewportDimension) {
      _rowScroll.jumpTo((bottom - p.viewportDimension).clamp(p.minScrollExtent, p.maxScrollExtent));
    }
  }

  List<T> get _shown {
    final q = AssetTabTools.visibleOf(context) ? _filter.text.trim().toLowerCase() : '';
    if (q.isEmpty) return widget.rows;
    return [
      for (final r in widget.rows)
        if (widget.columns.any((c) => c.text(r).toLowerCase().contains(q))) r,
    ];
  }

  Future<void> _csv() async {
    String cell(String v) => RegExp(r'[",\n]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;
    final lines = [
      widget.columns.map((c) => cell(c.header)).join(','),
      for (final r in _shown) widget.columns.map((c) => cell(c.text(r))).join(','),
    ];
    await exportTextFile(context, '${widget.exportName}.csv', '${lines.join('\n')}\n');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final rows = _shown;
    final total = widget.columns.fold(0.0, (n, col) => n + col.width);
    final toolbar = Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: c.surface1,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          for (final w in widget.toolbarStart) ...[w, const SizedBox(width: 6)],
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 112, maxWidth: 224),
              child: SizedBox(
                height: 24,
                child: ListenableBuilder(
                  listenable: _filter,
                  builder: (context, _) => TextField(
                    controller: _filter,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(fontSize: 12, color: c.fg),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: c.surface3,
                      hintText: l10n.gridFilterRows,
                      hintStyle: TextStyle(fontSize: 12, color: c.fgFaint),
                      contentPadding: const EdgeInsets.symmetric(vertical: 5),
                      prefixIcon: Icon(LucideIcons.search, size: 12, color: c.fgFaint),
                      prefixIconConstraints: const BoxConstraints(minWidth: 24),
                      suffixIcon: _filter.text.isEmpty
                          ? null
                          : GestureDetector(
                              onTap: () => setState(_filter.clear),
                              child: Icon(LucideIcons.x, size: 12, color: c.fgFaint),
                            ),
                      suffixIconConstraints: const BoxConstraints(minWidth: 20),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: c.lineStrong),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: c.accent),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Phones leave out the row count: the rows are right there.
          if (!assetPhone(context)) ...[
            const SizedBox(width: 6),
            Text(
              _filter.text.trim().isEmpty
                  ? l10n.gridRows('${rows.length}')
                  : l10n.gridRowsOf('${rows.length}', '${widget.rows.length}'),
              style: MamType.mono(size: 11, color: c.fgFaint),
            ),
          ],
          const Spacer(),
          if (widget.exportName != null)
            _ToolbarText(
              icon: LucideIcons.download,
              label: 'CSV',
              onTap: rows.isEmpty ? null : () => unawaited(_csv()),
            ),
        ],
      ),
    );

    final header = Container(
      height: 24,
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border(bottom: BorderSide(color: c.lineStrong)),
      ),
      child: Row(
        children: [
          for (final (i, col) in widget.columns.indexed)
            _cellBox(
              col,
              i == widget.columns.length - 1,
              Text(
                col.header,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: MamType.label(context).copyWith(color: c.fgMuted),
              ),
              border: c.line,
            ),
        ],
      ),
    );

    Widget row(int index, T r) {
      final id = widget.rowId(r);
      final selected = widget.selected == id;
      final hit = widget.highlight?.call(r) ?? false;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _focus.requestFocus();
          widget.onSelect?.call(r);
        },
        onDoubleTap: widget.onActivate == null ? null : () => widget.onActivate!(r),
        onSecondaryTapUp: widget.rowMenu == null
            ? null
            : (d) {
                widget.onSelect?.call(r);
                unawaited(showMenuEntries(context, d.globalPosition, widget.rowMenu!(r)));
              },
        onLongPressStart: widget.rowMenu == null || isDesktopPlatform
            ? null
            : (d) => unawaited(showMenuEntries(context, d.globalPosition, widget.rowMenu!(r))),
        child: Container(
          height: widget.rowHeight,
          foregroundDecoration: selected ? BoxDecoration(border: Border.all(color: c.accent, width: 2)) : null,
          decoration: BoxDecoration(
            color: hit
                ? c.hit
                : index.isOdd
                ? c.surface2.withValues(alpha: 0.35)
                : null,
            border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
          ),
          child: Row(
            children: [
              for (final (i, col) in widget.columns.indexed)
                _cellBox(
                  col,
                  i == widget.columns.length - 1,
                  col.cell?.call(context, r) ??
                      Text(
                        col.text(r),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: col.mono ? MamType.mono(size: 12, color: c.fg) : TextStyle(fontSize: 12, color: c.fg),
                      ),
                  border: c.line.withValues(alpha: 0.4),
                ),
            ],
          ),
        ),
      );
    }

    void moveSelection(int by) {
      if (rows.isEmpty) return;
      final at = rows.indexWhere((r) => widget.rowId(r) == widget.selected);
      final next = (at < 0 ? 0 : at + by).clamp(0, rows.length - 1);
      widget.onSelect?.call(rows[next]);
    }

    T? current() => rows.where((r) => widget.rowId(r) == widget.selected).firstOrNull;

    return Focus(
      focusNode: _focus,
      onKeyEvent: (_, e) {
        if (e is KeyUpEvent) return KeyEventResult.ignored;
        final k = e.logicalKey;
        if (k == LogicalKeyboardKey.arrowDown) {
          moveSelection(1);
        } else if (k == LogicalKeyboardKey.arrowUp) {
          moveSelection(-1);
        } else if (k == LogicalKeyboardKey.enter && current() != null && widget.onActivate != null) {
          widget.onActivate!(current() as T);
        } else if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) &&
            current() != null &&
            widget.onDelete != null) {
          widget.onDelete!(current() as T);
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: ColoredBox(
        color: c.surface1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (AssetTabTools.visibleOf(context)) toolbar,
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = math.max(total, box.maxWidth);
                  return Scrollbar(
                    controller: _scroll,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            header,
                            Expanded(
                              child: widget.loading && rows.isEmpty
                                  ? const Center(child: CircularProgressIndicator.adaptive())
                                  : rows.isEmpty
                                  ? SizedBox(width: box.maxWidth, child: widget.empty ?? const SizedBox.shrink())
                                  : ListView.builder(
                                      controller: _rowScroll,
                                      itemExtent: widget.rowHeight,
                                      itemCount: rows.length,
                                      itemBuilder: (context, i) => row(i, rows[i]),
                                    ),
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
      ),
    );
  }

  Widget _cellBox(GridColumn<T> col, bool last, Widget child, {required Color border}) {
    final box = Container(
      width: last ? null : col.width,
      constraints: last ? BoxConstraints(minWidth: col.width) : null,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: col.alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(right: BorderSide(color: border)),
            ),
      child: child,
    );
    return last ? Expanded(child: box) : box;
  }
}

class _ToolbarText extends StatefulWidget {
  const _ToolbarText({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  State<_ToolbarText> createState() => _ToolbarTextState();
}

class _ToolbarTextState extends State<_ToolbarText> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = _hover && widget.onTap != null;
    return Opacity(
      opacity: widget.onTap == null ? 0.4 : 1,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(color: on ? c.surface4 : null, borderRadius: BorderRadius.circular(6)),
            child: Row(
              children: [
                Icon(widget.icon, size: 14, color: on ? c.fg : c.fgMuted),
                const SizedBox(width: 4),
                Text(widget.label, style: TextStyle(fontSize: 11, color: on ? c.fg : c.fgMuted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The web's `Empty` pane message: a slashed circle, a title and a line under it.
class GridEmpty extends StatelessWidget {
  const GridEmpty({super.key, required this.title, this.text});
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.circleSlash, size: 24, color: c.fgFaint),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.fgMuted),
            ),
            if (text != null) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: Text(
                  text!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: c.fgFaint),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
