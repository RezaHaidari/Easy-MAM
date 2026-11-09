import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/ui/strings.dart';

import '../../../app/theme.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/inline_name.dart';
import '../../../shared/ui/ui.dart';
import '../cloud_drag.dart';
import '../cloud_folder.dart';
import 'library_dialogs.dart' show parseHexColor;

/// The library's folder tree (`library/folder-tree.tsx`), as a desktop file browser's
/// sidebar: at most one folder is open per level, so opening one closes its open sibling;
/// a click selects and opens a folder, a click on the open selected one closes it, the
/// chevron opens or closes without selecting. Folders load when first opened.
class LibraryTree extends ConsumerStatefulWidget {
  const LibraryTree({
    super.key,
    required this.selected,
    required this.onSelect,
    this.expanded,
    this.menu,
    this.renaming,
    this.onRename,
    this.onCancelRename,
    this.accepts,
    this.onDrop,
    this.padding = const EdgeInsets.symmetric(vertical: 4),
  });

  /// The open folder.
  final int? selected;

  /// The folder (and its path from the top) a click opened.
  final void Function(CloudBin bin) onSelect;

  /// The ancestors of [selected], top first: the tree follows them (null while loading).
  final List<int>? expanded;
  final List<MamMenuEntry> Function(CloudBin bin)? menu;

  /// The folder named in place here.
  final int? renaming;
  final void Function(CloudBin bin, String name)? onRename;
  final VoidCallback? onCancelRename;
  final bool Function(CloudBin bin, CloudDragItems items)? accepts;
  final void Function(CloudBin bin, CloudDragItems items, bool copy)? onDrop;
  final EdgeInsets padding;

  @override
  ConsumerState<LibraryTree> createState() => _LibraryTreeState();
}

class _LibraryTreeState extends ConsumerState<LibraryTree> {
  /// Parent (0: the top) → its open child.
  var _open = <int, int>{};
  String _synced = '';

  static Map<int, int> _chain(List<int> ids) {
    final open = <int, int>{};
    var parent = 0;
    for (final id in ids) {
      open[parent] = id;
      parent = id;
    }
    return open;
  }

  void _forget(Map<int, int> open, int id) {
    for (int? at = id; at != null;) {
      final child = open.remove(at);
      at = child;
    }
  }

  void _expand(int parent, int id) => setState(() {
    final next = {..._open};
    final sibling = next[parent];
    if (sibling != null && sibling != id) _forget(next, sibling);
    next[parent] = id;
    _open = next;
  });

  void _collapse(int parent, int id) => setState(() {
    if (_open[parent] != id) return;
    final next = {..._open}..remove(parent);
    _forget(next, id);
    _open = next;
  });

  @override
  Widget build(BuildContext context) {
    // Follow the open folder once its path is known.
    final expanded = widget.expanded;
    if (expanded != null) {
      final key = '${expanded.join(',')}>${widget.selected ?? ''}';
      if (key != _synced) {
        _synced = key;
        _open = _chain([...expanded, ?widget.selected]);
      }
    }
    final rows = <Widget>[];
    _level(rows, null, 0);
    return ListView(padding: widget.padding, children: rows);
  }

  void _level(List<Widget> rows, int? parent, int depth) {
    final c = context.mam;
    final indent = 6.0 + depth * 14;
    switch (ref.watch(cloudBinsProvider(parent))) {
      case AsyncData(:final value):
        if (value.isEmpty && depth == 0) {
          rows.add(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                tr.libNoFolders,
                style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
              ),
            ),
          );
        }
        for (final bin in value) {
          final p = parent ?? 0;
          final open = _open[p] == bin.id;
          rows.add(
            _Node(
              key: ValueKey(bin.id),
              bin: bin,
              depth: depth,
              open: open,
              active: widget.selected == bin.id,
              editing: widget.renaming == bin.id,
              onToggle: () => open ? _collapse(p, bin.id) : _expand(p, bin.id),
              onTap: () {
                if (widget.selected == bin.id && open) return _collapse(p, bin.id);
                _expand(p, bin.id);
                if (widget.selected != bin.id) widget.onSelect(bin);
              },
              menu: widget.menu,
              onRename: widget.onRename,
              onCancelRename: widget.onCancelRename,
              accepts: widget.accepts,
              onDrop: widget.onDrop,
            ),
          );
          if (open) _level(rows, bin.id, depth + 1);
        }
      case AsyncError():
        rows.add(
          GestureDetector(
            onTap: () => ref.invalidate(cloudBinsProvider(parent)),
            child: Container(
              height: 28,
              padding: EdgeInsetsDirectional.only(start: indent),
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                tr.libCouldNotLoadFoldersRetry,
                style: TextStyle(fontSize: MamType.xs, color: c.danger),
              ),
            ),
          ),
        );
      default:
        rows.add(
          Container(
            height: 28,
            padding: EdgeInsetsDirectional.only(start: indent),
            child: Row(
              children: [
                const SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
                const SizedBox(width: 8),
                Text(
                  tr.libLoading,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                ),
              ],
            ),
          ),
        );
    }
  }
}

class _Node extends StatefulWidget {
  const _Node({
    super.key,
    required this.bin,
    required this.depth,
    required this.open,
    required this.active,
    required this.editing,
    required this.onToggle,
    required this.onTap,
    this.menu,
    this.onRename,
    this.onCancelRename,
    this.accepts,
    this.onDrop,
  });

  final CloudBin bin;
  final int depth;
  final bool open;
  final bool active;
  final bool editing;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final List<MamMenuEntry> Function(CloudBin bin)? menu;
  final void Function(CloudBin bin, String name)? onRename;
  final VoidCallback? onCancelRename;
  final bool Function(CloudBin bin, CloudDragItems items)? accepts;
  final void Function(CloudBin bin, CloudDragItems items, bool copy)? onDrop;

  @override
  State<_Node> createState() => _NodeState();
}

class _NodeState extends State<_Node> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final b = widget.bin;
    final color = parseHexColor(b.color) ?? c.warn.withValues(alpha: 0.8);
    final fg = widget.active || _hover ? c.fg : c.fgMuted;
    Widget row(bool over) => MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.editing ? null : widget.onTap,
        child: Container(
          height: 28,
          padding: EdgeInsetsDirectional.only(start: 4.0 + widget.depth * 14, end: 8),
          decoration: BoxDecoration(
            color: widget.active ? c.surfaceSel : (_hover ? c.surface4 : null),
            border: over ? Border.all(color: c.accent, width: 2) : null,
          ),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onToggle,
                child: SizedBox.square(
                  dimension: 20,
                  child: AnimatedRotation(
                    turns: widget.open ? 0.25 : 0,
                    duration: MamMotion.of(context, MamMotion.fast),
                    child: Icon(LucideIcons.chevronRight, size: 14, color: c.fgFaint),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(widget.open ? LucideIcons.folderOpen : LucideIcons.folder, size: 16, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: widget.editing
                    ? InlineFolderName(
                        initial: b.name,
                        onCommit: (n) => widget.onRename?.call(b, n),
                        onCancel: () => widget.onCancelRename?.call(),
                      )
                    : Text(
                        b.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, color: fg),
                      ),
              ),
              if (b.locked || !b.canWrite) ...[
                const SizedBox(width: 4),
                Icon(LucideIcons.lock, size: 12, color: c.fgFaint),
              ],
            ],
          ),
        ),
      ),
    );
    final target = widget.onDrop == null
        ? row(false)
        : DragTarget<CloudDragItems>(
            onWillAcceptWithDetails: (d) => widget.accepts?.call(b, d.data) ?? true,
            onAcceptWithDetails: (d) => widget.onDrop!(b, d.data, CloudDragItems.copying),
            builder: (context, candidates, _) => row(candidates.isNotEmpty),
          );
    return Semantics(
      label: b.name,
      selected: widget.active,
      expanded: widget.open,
      child: MamContextMenu(
        enabled: widget.menu != null && !widget.editing,
        title: b.name,
        items: () => widget.menu!(b),
        child: target,
      ),
    );
  }
}
