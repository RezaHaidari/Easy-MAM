import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/widgets/context_menu.dart';
import '../cloud_drag.dart';
import '../cloud_folder.dart';
import '../../../shared/widgets/native_menu.dart';

enum CloudTreeAction { open, uploadHere, newFolder, share }

/// The cloud library's folders as a tree (the sidebar on wide screens): the project at the
/// top, folders opened with their arrow (their folders are read then), the open one lit.
class CloudFolderTree extends ConsumerStatefulWidget {
  const CloudFolderTree({
    super.key,
    required this.rootName,
    required this.selected,
    required this.onSelect,
    this.onAction,
    this.onDrop,
    this.accepts,
  });

  final String rootName;

  /// The folders from the top to the open one (empty: the top).
  final List<CloudBin> selected;
  final ValueChanged<List<CloudBin>> onSelect;
  final void Function(List<CloudBin> path, CloudTreeAction action)? onAction;

  /// Cloud items dragged onto a folder (⌥ held: [copy]); [accepts] says whether they may go.
  final void Function(List<CloudBin> path, CloudDragItems items, bool copy)? onDrop;
  final bool Function(List<CloudBin> path, CloudDragItems items)? accepts;

  Widget _dropOn(List<CloudBin> path, Widget row) => onDrop == null
      ? row
      : CloudDropTarget(
          radius: 8,
          accepts: (items) => accepts?.call(path, items) ?? true,
          onDrop: (items, copy) => onDrop!(path, items, copy),
          child: row,
        );

  @override
  ConsumerState<CloudFolderTree> createState() => _CloudFolderTreeState();
}

class _CloudFolderTreeState extends ConsumerState<CloudFolderTree> {
  final _expanded = <int>{};

  @override
  void initState() {
    super.initState();
    _expanded.addAll(widget.selected.map((b) => b.id));
  }

  @override
  void didUpdateWidget(CloudFolderTree old) {
    super.didUpdateWidget(old);
    // Opened from the files side: its folder shows open here too.
    if (widget.selected.length > 1) {
      _expanded.addAll(widget.selected.take(widget.selected.length - 1).map((b) => b.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      widget._dropOn(
        const [],
        _Row(
          depth: 0,
          icon: Icons.cloud_rounded,
          name: widget.rootName,
          selected: widget.selected.isEmpty,
          expanded: null,
          onTap: () => widget.onSelect(const []),
          onAction: widget.onAction == null ? null : (a) => widget.onAction!(const [], a),
        ),
      ),
    ];
    _addChildren(rows, null, const [], 1);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: Gap.sm),
      children: rows,
    );
  }

  /// The folders in [parent] (each followed by its own when expanded).
  void _addChildren(List<Widget> rows, int? parent, List<CloudBin> path, int depth) {
    final bins = ref.watch(cloudBinsProvider(parent));
    switch (bins) {
      case AsyncData(:final value):
        for (final bin in value) {
          final here = [...path, bin];
          final open = _expanded.contains(bin.id);
          rows.add(
            widget._dropOn(
              here,
              _Row(
                depth: depth,
                icon: open ? Icons.folder_open_rounded : Icons.folder_rounded,
                name: bin.name,
                locked: !bin.canWrite,
                selected: widget.selected.isNotEmpty && widget.selected.last.id == bin.id,
                expanded: open,
                onToggle: () => setState(() => open ? _expanded.remove(bin.id) : _expanded.add(bin.id)),
                onTap: () {
                  setState(() => _expanded.add(bin.id));
                  widget.onSelect(here);
                },
                onAction: widget.onAction == null ? null : (a) => widget.onAction!(here, a),
              ),
            ),
          );
          if (open) _addChildren(rows, bin.id, here, depth + 1);
        }
      case AsyncError():
        rows.add(_Note(depth: depth, text: context.l10n.cloudFoldersUnavailable, error: true));
      default:
        rows.add(_Note(depth: depth, loading: true));
    }
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.depth,
    required this.icon,
    required this.name,
    required this.selected,
    required this.expanded,
    required this.onTap,
    this.onToggle,
    this.onAction,
    this.locked = false,
  });

  final int depth;
  final IconData icon;
  final String name;
  final bool selected;

  /// Null: cannot be folded (the top).
  final bool? expanded;
  final VoidCallback onTap;
  final VoidCallback? onToggle;
  final ValueChanged<CloudTreeAction>? onAction;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 1),
      child: Material(
        color: selected ? scheme.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: SizedBox(
            height: 34,
            child: Row(
              children: [
                SizedBox(width: 12.0 * depth),
                SizedBox(
                  width: 24,
                  child: expanded == null
                      ? null
                      : InkResponse(
                          radius: 14,
                          onTap: onToggle,
                          child: Icon(
                            expanded! ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                ),
                Icon(icon, size: 18, color: selected ? scheme.onSecondaryContainer : scheme.primary),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? scheme.onSecondaryContainer : null,
                    ),
                  ),
                ),
                if (locked) Icon(Icons.lock_outline_rounded, size: 14, color: scheme.onSurfaceVariant),
                const SizedBox(width: Gap.sm),
              ],
            ),
          ),
        ),
      ),
    );
    if (onAction == null) return row;
    return ContextMenuRegion<CloudTreeAction>(
      items: (context) => [
        NativeMenuItem(value: CloudTreeAction.open, icon: Icons.open_in_new_rounded, label: l10n.open),
        if (!locked) ...[
          NativeMenuItem(
            value: CloudTreeAction.uploadHere,
            icon: Icons.cloud_upload_outlined,
            label: l10n.cloudUploadFilesHere,
          ),
          NativeMenuItem(
            value: CloudTreeAction.newFolder,
            icon: Icons.create_new_folder_outlined,
            label: l10n.cloudNewFolder,
          ),
        ],
        if (expanded != null) ...[
          NativeMenu.divider,
          NativeMenuItem(value: CloudTreeAction.share, icon: Icons.ios_share_rounded, label: l10n.shareLink),
        ],
      ],
      onSelected: onAction!,
      child: row,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.depth, this.text, this.loading = false, this.error = false});
  final int depth;
  final String? text;
  final bool loading;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(Gap.sm + 12.0 * depth + 28, 6, Gap.sm, 6),
      child: loading
          ? const Align(
              alignment: Alignment.centerLeft,
              child: SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          : Text(
              text ?? '',
              style: theme.textTheme.bodySmall?.copyWith(
                color: error ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
              ),
            ),
    );
  }
}
