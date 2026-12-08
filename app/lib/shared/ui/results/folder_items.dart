import 'package:flutter/material.dart';

import '../../../shared/ui/strings.dart';

import '../inline_name.dart';
import '../mam_menu.dart';
import 'result_cards.dart';
import 'selection.dart' show SelectionController;

/// A folder among results (the library's folders, before its assets).
class FolderEntry {
  const FolderEntry({
    required this.id,
    required this.name,
    this.color,
    this.locked = false,
    this.watching = false,
    this.parent = 0,
  });

  final int id;
  final String name;
  final Color? color;
  final bool locked;
  final bool watching;
  final int parent;
}

/// The selection key of a folder.
String folderKey(int id) => 'b$id';

/// A new folder waiting for its name, shown first.
class FolderDraft {
  const FolderDraft({required this.name, required this.onCommit, required this.onCancel});
  final String name;
  final ValueChanged<String> onCommit;
  final VoidCallback onCancel;
}

/// What a result view needs to show folders before the assets (`FolderItems`).
class FolderItems {
  const FolderItems({
    required this.folders,
    required this.onOpen,
    required this.menu,
    this.renaming,
    this.onRename,
    this.onCancelRename,
    this.draft,
    this.onDeleteSelected,
    this.dropTarget,
    this.draggable,
    this.openOnDoubleClick = false,
  });

  final List<FolderEntry> folders;

  /// One click (or Enter) opens a folder; a double-click under [openOnDoubleClick].
  final ValueChanged<FolderEntry> onOpen;

  /// One click selects a folder and a double-click opens it, like a desktop (Library options).
  final bool openOnDoubleClick;
  final List<MamMenuEntry> Function(FolderEntry f) menu;

  /// The folder whose name is being typed in place.
  final int? renaming;
  final void Function(FolderEntry f, String name)? onRename;
  final VoidCallback? onCancelRename;
  final FolderDraft? draft;

  /// Delete pressed with folders selected.
  final ValueChanged<List<FolderEntry>>? onDeleteSelected;

  /// Makes a folder card accept dropped assets: [card] is built with whether something
  /// acceptable is over it.
  final Widget Function(FolderEntry f, Widget Function(bool over) card)? dropTarget;

  /// Makes a folder card draggable.
  final Widget Function(FolderEntry f, Widget child)? draggable;
}

/// A folder card with its menu, click and drop target (`FolderCard`).
class FolderTile extends StatelessWidget {
  const FolderTile({
    super.key,
    required FolderEntry this.folder,
    required this.items,
    required this.compact,
    required this.selected,
    required this.onSelect,
  }) : isDraft = false;

  const FolderTile.draft({super.key, required this.items, required this.compact})
    : folder = null,
      selected = false,
      onSelect = null,
      isDraft = true;

  final FolderEntry? folder;
  final FolderItems items;
  final bool compact;
  final bool selected;
  final VoidCallback? onSelect;
  final bool isDraft;

  /// The last folder clicked and when, to tell a double-click.
  static (int, DateTime)? _lastClick;

  /// One click opens [f], or selects it when folders open with a double-click.
  void _click(FolderEntry f) {
    if (!items.openOnDoubleClick) return items.onOpen(f);
    final now = DateTime.now();
    final last = _lastClick;
    final twice = last != null && last.$1 == f.id && now.difference(last.$2) < SelectionController.doubleClick;
    _lastClick = twice ? null : (f.id, now);
    if (twice) {
      items.onOpen(f);
    } else {
      onSelect?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = items.draft;
    if (isDraft && draft != null) {
      return FolderCardView(
        name: draft.name,
        selected: false,
        compact: compact,
        nameField: InlineFolderName(
          initial: draft.name,
          onCommit: (n) => draft.onCommit(n.isEmpty ? draft.name : n),
          onCancel: draft.onCancel,
        ),
      );
    }
    final f = folder!;
    final editing = items.renaming == f.id;
    Widget card(bool over) => FolderCardView(
      name: f.name,
      color: f.color,
      selected: selected,
      compact: compact,
      locked: f.locked,
      watching: f.watching,
      over: over,
      nameField: editing
          ? InlineFolderName(
              initial: f.name,
              onCommit: (n) => items.onRename?.call(f, n),
              onCancel: () => items.onCancelRename?.call(),
            )
          : null,
    );
    Widget w = items.dropTarget == null ? card(false) : items.dropTarget!(f, card);
    if (items.draggable != null && !editing) w = items.draggable!(f, w);
    return Semantics(
      label: tr.libFolderN(f.name),
      selected: selected,
      child: MamContextMenu(
        enabled: !editing,
        onOpen: onSelect,
        title: f.name,
        items: () => items.menu(f),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: editing ? null : () => _click(f),
          child: w,
        ),
      ),
    );
  }
}
