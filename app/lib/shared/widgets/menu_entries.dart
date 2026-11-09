import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../ui/lucide_icons.dart';
import 'native_menu.dart';

/// A menu described as data, as the web's `MenuEntry[]`: items, separators, a heading
/// (`type: "label"`) and submenus. Shown with [showMenuEntries] (a context menu at the
/// pointer, or under a button with [showMenuEntriesAt]).
sealed class MenuEntry {
  const MenuEntry();
}

class MenuItem extends MenuEntry {
  const MenuItem({
    required this.label,
    this.icon,
    this.shortcut,
    this.checked = false,
    this.enabled = true,
    this.danger = false,
    this.onSelect,
  });
  final String label;
  final IconData? icon;
  final String? shortcut;
  final bool checked;
  final bool enabled;
  final bool danger;
  final VoidCallback? onSelect;
}

class MenuSeparator extends MenuEntry {
  const MenuSeparator();
}

/// A heading over the entries after it (a timecode, a name).
class MenuHeading extends MenuEntry {
  const MenuHeading(this.label);
  final String label;
}

class MenuSub extends MenuEntry {
  const MenuSub({required this.label, required this.items, this.icon, this.enabled = true});
  final String label;
  final IconData? icon;
  final List<MenuEntry> items;
  final bool enabled;
}

/// Drops separators at the ends and doubled ones (entries that come and go leave them).
List<MenuEntry> tidyMenu(List<MenuEntry> entries) {
  final out = <MenuEntry>[];
  for (final e in entries) {
    if (e is MenuSeparator && (out.isEmpty || out.last is MenuSeparator || out.last is MenuHeading)) continue;
    out.add(e);
  }
  while (out.isNotEmpty && out.last is MenuSeparator) {
    out.removeLast();
  }
  return out;
}

/// Shows [entries] at [position] (global); the chosen item's `onSelect` runs once it closes.
Future<void> showMenuEntries(BuildContext context, Offset position, List<MenuEntry> entries) async {
  final list = tidyMenu(entries);
  if (list.isEmpty) return;
  final ios = defaultTargetPlatform == TargetPlatform.iOS;
  final title = ios && list.first is MenuHeading ? (list.first as MenuHeading).label : null;
  final popup = <PopupMenuEntry<int>>[];
  for (final (i, e) in list.indexed) {
    switch (e) {
      case MenuItem():
        popup.add(
          NativeMenuItem<int>(
            value: i,
            enabled: e.enabled,
            icon: e.icon,
            label: e.label,
            shortcut: ios ? null : e.shortcut,
            checked: e.checked,
            destructive: e.danger,
          ),
        );
      case MenuSeparator():
        popup.add(NativeMenu.divider);
      case MenuHeading():
        if (!ios) popup.add(_Heading(e.label));
      case MenuSub():
        popup.add(
          NativeMenuItem<int>(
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
        );
    }
  }
  final picked = await NativeMenu.show<int>(context, position: position, entries: popup, title: title);
  if (picked == null) return;
  final e = list[picked];
  if (e is MenuItem) {
    e.onSelect?.call();
  } else if (e is MenuSub && context.mounted) {
    // The submenu opens where its row was (a sheet of its own on iOS).
    await showMenuEntries(context, position + const Offset(12, 0), [MenuHeading(e.label), ...e.items]);
  }
}

/// Shows [entries] under the widget of [anchor] (a menu button).
Future<void> showMenuEntriesAt(BuildContext anchor, List<MenuEntry> entries, {bool above = false, bool alignEnd = false}) {
  final box = anchor.findRenderObject()! as RenderBox;
  final at = box.localToGlobal(Offset(alignEnd ? box.size.width : 0, above ? 0 : box.size.height + 2));
  return showMenuEntries(anchor, at, entries);
}

class _Heading extends PopupMenuEntry<int> {
  const _Heading(this.label);
  final String label;

  @override
  double get height => 22;
  @override
  bool represents(int? value) => false;
  @override
  State<_Heading> createState() => _HeadingState();
}

class _HeadingState extends State<_Heading> {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
    child: Text(
      widget.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: MamType.label(context),
    ),
  );
}

/// A region whose right-click (or long press on touch) opens the menu [entries] builds.
class MenuEntriesRegion extends StatelessWidget {
  const MenuEntriesRegion({super.key, required this.entries, required this.child, this.onOpen});
  final List<MenuEntry> Function() entries;

  /// Called with the local position first (the timeline notes the time there).
  final ValueChanged<Offset>? onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    void open(Offset local, Offset global) {
      onOpen?.call(local);
      unawaited(showMenuEntries(context, global, entries()));
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapUp: (d) => open(d.localPosition, d.globalPosition),
      onLongPressStart: isDesktopPlatform ? null : (d) => open(d.localPosition, d.globalPosition),
      child: child,
    );
  }
}
