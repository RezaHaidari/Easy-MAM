import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../widgets/native_menu.dart';
import 'lucide_icons.dart';

/// An entry of a menu built from data (the web's `MenuEntry`): an item, a separator, a
/// heading label or a submenu.
sealed class MamMenuEntry {
  const MamMenuEntry();
}

class MamMenuItem extends MamMenuEntry {
  const MamMenuItem(
    this.label, {
    this.icon,
    this.shortcut,
    this.onSelect,
    this.enabled = true,
    this.danger = false,
    this.checked = false,
  });

  final String label;
  final IconData? icon;
  final String? shortcut;
  final VoidCallback? onSelect;
  final bool enabled;
  final bool danger;
  final bool checked;
}

class MamMenuSeparator extends MamMenuEntry {
  const MamMenuSeparator();
}

/// A heading inside a menu (the web's `label-caps` row).
class MamMenuLabel extends MamMenuEntry {
  const MamMenuLabel(this.label);
  final String label;
}

/// A submenu: choosing it opens [items] beside it.
class MamSubmenu extends MamMenuEntry {
  const MamSubmenu(this.label, {this.icon, required this.items, this.enabled = true});

  final String label;
  final IconData? icon;
  final List<MamMenuEntry> items;
  final bool enabled;
}

/// Drops leading, trailing and doubled separators.
List<MamMenuEntry> tidyMenu(List<MamMenuEntry> entries) {
  final out = <MamMenuEntry>[];
  for (final e in entries) {
    if (e is MamMenuSeparator && (out.isEmpty || out.last is MamMenuSeparator)) continue;
    out.add(e);
  }
  while (out.isNotEmpty && out.last is MamMenuSeparator) {
    out.removeLast();
  }
  return out;
}

/// Shows [entries] at [position] (global) as the app's menus do (a popup on desktops, an
/// action sheet on iOS) and runs the chosen item. A submenu opens where the menu was.
Future<void> showMamMenu(BuildContext context, {required Offset position, required List<MamMenuEntry> entries, String? title}) async {
  final list = tidyMenu(entries);
  if (list.isEmpty) return;
  final picked = await NativeMenu.show<int>(
    context,
    position: position,
    title: title,
    entries: [
      for (final (i, e) in list.indexed)
        switch (e) {
          MamMenuItem() => NativeMenuItem<int>(
            value: i,
            enabled: e.enabled && e.onSelect != null,
            label: e.label,
            icon: e.icon,
            shortcut: e.shortcut,
            destructive: e.danger,
            checked: e.checked,
          ),
          MamSubmenu() => NativeMenuItem<int>(
            value: i,
            enabled: e.enabled,
            icon: e.icon,
            child: Row(
              children: [
                Expanded(child: Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                const Icon(LucideIcons.chevronRight, size: 12),
              ],
            ),
          ),
          MamMenuLabel() => _MenuHeading<int>(e.label),
          MamMenuSeparator() => NativeMenu.divider,
        },
    ],
  );
  if (picked == null || !context.mounted) return;
  switch (list[picked]) {
    case MamMenuItem(:final onSelect):
      onSelect?.call();
    case MamSubmenu(:final items, :final label):
      await showMamMenu(context, position: position + const Offset(12, 0), entries: items, title: label);
    default:
  }
}

/// Shows [entries] under the widget of [anchor].
Future<void> showMamMenuAt(BuildContext anchor, {required List<MamMenuEntry> entries, String? title, bool alignEnd = false}) {
  final box = anchor.findRenderObject()! as RenderBox;
  final corner = box.localToGlobal(Offset(alignEnd ? box.size.width : 0, box.size.height + 2));
  return showMamMenu(anchor, position: corner, entries: entries, title: title);
}

class _MenuHeading<T> extends PopupMenuEntry<T> {
  const _MenuHeading(this.label);
  final String label;

  @override
  double get height => 22;

  @override
  bool represents(T? value) => false;

  @override
  State<_MenuHeading<T>> createState() => _MenuHeadingState<T>();
}

class _MenuHeadingState<T> extends State<_MenuHeading<T>> {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
    child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: MamType.label(context)),
  );
}

/// Opens [entries] on a right-click (or a long press on touch screens) over [child].
class MamContextMenu extends StatelessWidget {
  const MamContextMenu({super.key, required this.entries, required this.child, this.title, this.onOpen});

  /// Built when the menu opens, so it reflects the state at that moment.
  final List<MamMenuEntry> Function() entries;
  final Widget child;
  final String? title;

  /// Called before the menu opens (e.g. to select the row under the pointer).
  final VoidCallback? onOpen;

  void _open(BuildContext context, Offset at) {
    onOpen?.call();
    unawaited(showMamMenu(context, position: at, entries: entries(), title: title));
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onSecondaryTapUp: (d) => _open(context, d.globalPosition),
    onLongPressStart: isDesktopPlatform ? null : (d) => _open(context, d.globalPosition),
    child: child,
  );
}
