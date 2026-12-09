import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../layout/breakpoints.dart';
import '../layout/compact_panel.dart';
import 'lucide_icons.dart';

/// One entry of a menu, as the web's `MenuEntry` (`components/ui/overlay.tsx`): an item, a
/// separator, a caption, or a submenu.
sealed class MamMenuEntry {
  const MamMenuEntry();
}

/// A command: [label] with an [icon] in the icon column, a [shortcut] hint on the right, a
/// check mark when [checked], red when [danger]. [swatch] draws a colour dot before the label
/// (folder colours).
class MamMenuItem extends MamMenuEntry {
  const MamMenuItem({
    required this.label,
    this.icon,
    this.shortcut,
    this.onSelect,
    this.disabled = false,
    this.danger = false,
    this.checked = false,
    this.title,
    this.swatch,
  });

  final String label;
  final IconData? icon;
  final String? shortcut;
  final VoidCallback? onSelect;
  final bool disabled;
  final bool danger;
  final bool checked;

  /// Why it is disabled, or what it does (a tooltip).
  final String? title;
  final Color? swatch;
}

class MamMenuSeparator extends MamMenuEntry {
  const MamMenuSeparator();
}

/// A caption over the entries that follow ("3 assets selected").
class MamMenuLabel extends MamMenuEntry {
  const MamMenuLabel(this.label);
  final String label;
}

class MamSubmenu extends MamMenuEntry {
  const MamSubmenu({required this.label, required this.items, this.icon, this.disabled = false});

  final String label;
  final IconData? icon;
  final List<MamMenuEntry> items;
  final bool disabled;
}

/// Drops separators at the ends and doubled ones (entries left out conditionally).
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

/// A shortcut as the platform writes it: "Ctrl+X" becomes "⌘X" on Apple platforms, "Del"
/// becomes "⌫" (the web writes them the Windows way).
String platformShortcut(String s) {
  if (!isApplePlatform) return s;
  return switch (s) {
    'Del' => '⌫',
    'Enter' => '↩',
    'Esc' => '⎋',
    'Space' => 'Space',
    _ => s.replaceAll('Ctrl+', '⌘').replaceAll('Shift+', '⇧').replaceAll('Alt+', '⌥'),
  };
}

/// Shows [entries] at [position] (global): the web's menu on desktops (compact rows that fill
/// with the accent colour, submenus to the side), an action sheet on iPhone and iPad.
Future<void> showMamMenu(
  BuildContext context, {
  required Offset position,
  required List<MamMenuEntry> entries,
  String? title,
}) async {
  final list = tidyMenu(entries);
  if (list.isEmpty) return;
  if (!NativeMenuStyle.desktop) return _showSheet(context, list, title: title);
  final overlay = Overlay.of(context, rootOverlay: true);
  final box = overlay.context.findRenderObject()! as RenderBox;
  final done = Completer<void>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _MenuHost(
      entries: list,
      position: box.globalToLocal(position),
      onClosed: () {
        if (done.isCompleted) return;
        entry.remove();
        done.complete();
      },
    ),
  );
  overlay.insert(entry);
  return done.future;
}

/// Shows [entries] under [anchor] (a button's context).
Future<void> showMamMenuAt(
  BuildContext anchor, {
  required List<MamMenuEntry> entries,
  String? title,
  bool alignEnd = false,
}) {
  final box = anchor.findRenderObject()! as RenderBox;
  final corner = box.localToGlobal(Offset(alignEnd ? box.size.width : 0, box.size.height + 2));
  return showMamMenu(anchor, position: corner, entries: entries, title: title);
}

/// The look of the menus (the web's Apple skin).
abstract final class NativeMenuStyle {
  static bool get desktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
    _ => false,
  };

  static MenuStyle panel(MamColors c, {Size? compactViewport}) => MenuStyle(
    backgroundColor: WidgetStatePropertyAll(c.isDark ? const Color(0xFF2A2A2C) : const Color(0xFFF6F6F6)),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: c.isDark ? 0.5 : 0.18)),
    elevation: const WidgetStatePropertyAll(10),
    padding: WidgetStatePropertyAll(EdgeInsets.all(compactViewport != null ? 3 : 5)),
    minimumSize: WidgetStatePropertyAll(Size(compactViewport != null ? 140 : 192, 0)),
    maximumSize: compactViewport == null
        ? null
        : WidgetStatePropertyAll(Size((compactViewport.width * .48).clamp(150, 218), compactViewport.height * .72)),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MamRadius.menu),
        side: BorderSide(color: c.hairline, width: 0.5),
      ),
    ),
    visualDensity: VisualDensity.compact,
  );

  static ButtonStyle item(MamColors c, {bool danger = false, bool compact = false}) => ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, compact ? 19 : 22)),
    maximumSize: WidgetStatePropertyAll(Size(double.infinity, compact ? 19 : 22)),
    fixedSize: WidgetStatePropertyAll(Size.fromHeight(compact ? 19 : 22)),
    padding: const WidgetStatePropertyAll(EdgeInsetsDirectional.only(end: 8)),
    visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamRadius.menuItem))),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
    backgroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled)
          ? Colors.transparent
          : s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)
          ? (danger ? c.danger : c.accent)
          : Colors.transparent,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled)
          ? c.fg.withValues(alpha: 0.4)
          : s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)
          ? Colors.white
          : danger
          ? c.danger
          : c.fg,
    ),
    iconColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled)
          ? c.fg.withValues(alpha: 0.4)
          : s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)
          ? Colors.white
          : danger
          ? c.danger
          : c.fg,
    ),
    iconSize: WidgetStatePropertyAll(compact ? 12 : 14),
    textStyle: WidgetStatePropertyAll(
      TextStyle(
        fontFamily: MamType.family,
        fontSize: compact ? 11 : MamType.sm,
        fontWeight: FontWeight.w400,
        height: 1.2,
      ),
    ),
    mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.basic),
  );
}

class _MenuHost extends StatefulWidget {
  const _MenuHost({required this.entries, required this.position, required this.onClosed});

  final List<MamMenuEntry> entries;
  final Offset position;
  final VoidCallback onClosed;

  @override
  State<_MenuHost> createState() => _MenuHostState();
}

class _MenuHostState extends State<_MenuHost> {
  final _controller = MenuController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (CompactPanelHost.active(context)) FocusManager.instance.addEarlyKeyEventHandler(_dismissOnEscape);
      _controller.open(position: widget.position);
    });
  }

  // Escape also dismisses a tray menu opened by right-click before any item receives focus.
  KeyEventResult _dismissOnEscape(KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape && _controller.isOpen) {
      _controller.close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_dismissOnEscape);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final compact = CompactPanelHost.active(context);
    return Positioned.fill(
      child: MenuAnchor(
        controller: _controller,
        style: NativeMenuStyle.panel(c, compactViewport: compact ? MediaQuery.sizeOf(context) : null),
        onClose: () => WidgetsBinding.instance.addPostFrameCallback((_) => widget.onClosed()),
        menuChildren: buildMamMenuChildren(context, widget.entries),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// [entries] as the children of a [MenuAnchor].
List<Widget> buildMamMenuChildren(BuildContext context, List<MamMenuEntry> entries) {
  final c = context.mam;
  final compact = CompactPanelHost.active(context);
  return [
    for (final e in tidyMenu(entries))
      switch (e) {
        MamMenuSeparator() => Container(
          height: 1,
          margin: EdgeInsets.symmetric(vertical: compact ? 2 : 4, horizontal: 8),
          color: c.hairline,
        ),
        MamMenuLabel(:final label) => Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
          child: Text(label, style: MamType.label(context)),
        ),
        MamSubmenu() => SubmenuButton(
          style: NativeMenuStyle.item(c, compact: compact),
          menuStyle: NativeMenuStyle.panel(c, compactViewport: compact ? MediaQuery.sizeOf(context) : null),
          alignmentOffset: compact ? Offset.zero : const Offset(2, -5),
          submenuIcon: const WidgetStatePropertyAll(Icon(LucideIcons.chevronRight, size: 12)),
          menuChildren: e.disabled ? const [] : buildMamMenuChildren(context, e.items),
          child: _ItemLabel(icon: e.icon, label: e.label),
        ),
        MamMenuItem() => _item(context, e),
      },
  ];
}

Widget _item(BuildContext context, MamMenuItem e) {
  final c = context.mam;
  final compact = CompactPanelHost.active(context);
  Widget w = MenuItemButton(
    style: NativeMenuStyle.item(c, danger: e.danger, compact: compact),
    onPressed: e.disabled || e.onSelect == null ? null : e.onSelect,
    trailingIcon: e.checked || e.shortcut != null
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (e.checked) const Icon(LucideIcons.check, size: 12),
              if (e.shortcut != null)
                Padding(
                  padding: EdgeInsetsDirectional.only(start: compact ? 8 : 20),
                  child: Builder(
                    builder: (context) => Text(
                      platformShortcut(e.shortcut!),
                      style: TextStyle(
                        fontSize: compact ? 10 : MamType.xs,
                        color: DefaultTextStyle.of(context).style.color?.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
            ],
          )
        : null,
    child: _ItemLabel(icon: e.icon, label: e.label, swatch: e.swatch),
  );
  if (e.title != null) w = Tooltip(message: e.title!, waitDuration: MamMotion.tooltip, child: w);
  return w;
}

/// The icon column (24 pt, the icon 6 pt in) and the label.
class _ItemLabel extends StatelessWidget {
  const _ItemLabel({required this.label, this.icon, this.swatch});

  final String label;
  final IconData? icon;
  final Color? swatch;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: CompactPanelHost.active(context) ? 20 : 24,
        child: icon == null
            ? null
            : Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: CompactPanelHost.active(context) ? 4 : 6),
                  child: Icon(icon),
                ),
              ),
      ),
      if (swatch != null) ...[
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: swatch,
            shape: BoxShape.circle,
            border: Border.all(color: context.mam.lineStrong),
          ),
        ),
        const SizedBox(width: 8),
      ],
      Flexible(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: CompactPanelHost.active(context) ? 152 : 320),
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    ],
  );
}

/// iPhone and iPad: the entries as an action sheet; a submenu opens its own sheet.
Future<void> _showSheet(BuildContext context, List<MamMenuEntry> entries, {String? title}) async {
  unawaited(HapticFeedback.selectionClick());
  final caption = [
    ?title,
    for (final e in entries)
      if (e is MamMenuLabel) e.label,
  ].join('\n');
  final picked = await showCupertinoModalPopup<MamMenuEntry>(
    context: context,
    builder: (sheet) => CupertinoActionSheet(
      title: caption.isEmpty ? null : Text(caption, maxLines: 3, overflow: TextOverflow.ellipsis),
      actions: [
        for (final e in entries)
          if (e is MamMenuItem && !e.disabled && e.onSelect != null)
            CupertinoActionSheetAction(
              isDestructiveAction: e.danger,
              onPressed: () => Navigator.pop(sheet, e),
              child: _SheetRow(icon: e.icon, label: e.label, checked: e.checked, swatch: e.swatch),
            )
          else if (e is MamSubmenu && !e.disabled)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheet, e),
              child: _SheetRow(icon: e.icon, label: e.label, more: true),
            ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(sheet),
        child: Text(MaterialLocalizations.of(sheet).cancelButtonLabel),
      ),
    ),
  );
  if (!context.mounted) return;
  switch (picked) {
    case MamMenuItem(:final onSelect):
      onSelect?.call();
    case MamSubmenu(:final items, :final label):
      await _showSheet(context, tidyMenu(items), title: label);
    default:
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({required this.label, this.icon, this.checked = false, this.more = false, this.swatch});
  final String label;
  final IconData? icon;
  final bool checked;
  final bool more;
  final Color? swatch;

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
    // Smaller than the sheet's 20-pt default, and up to two lines: long names read whole.
    style: const TextStyle(fontSize: 17, height: 1.25),
    textAlign: TextAlign.center,
    child: _row(),
  );

  Widget _row() => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 10)],
      if (swatch != null) ...[
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(color: swatch, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
      ],
      Flexible(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis)),
      if (checked) ...[const SizedBox(width: 8), const Icon(CupertinoIcons.check_mark, size: 18)],
      if (more) ...[const SizedBox(width: 6), const Icon(CupertinoIcons.chevron_right, size: 16)],
    ],
  );
}

/// Shows [items] as a menu when [child] is right-clicked (or touched and held on phones and
/// tablets). [items] is built when the menu opens, so it reflects the state at that moment;
/// [onOpen] runs first (a right-click also selects the item). The innermost region wins.
class MamContextMenu extends StatelessWidget {
  const MamContextMenu({
    super.key,
    required this.items,
    required this.child,
    this.onOpen,
    this.title,
    this.enabled = true,
  });

  final List<MamMenuEntry> Function() items;
  final Widget child;
  final VoidCallback? onOpen;
  final String? title;
  final bool enabled;

  void _open(BuildContext context, Offset at) {
    onOpen?.call();
    unawaited(showMamMenu(context, position: at, entries: items(), title: title));
  }

  @override
  Widget build(BuildContext context) => !enabled
      ? child
      : GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapUp: (d) => _open(context, d.globalPosition),
          onLongPressStart: isTouchPlatform(context)
              ? (d) {
                  unawaited(HapticFeedback.mediumImpact());
                  _open(context, d.globalPosition);
                }
              : null,
          child: child,
        );
}

/// The web's Select: a 24-pt field with the chosen label and a chevron; the options open
/// as a menu with a check at the chosen one.
class MamSelect<T> extends StatelessWidget {
  const MamSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.width,
    this.tooltip,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final double? width;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final label = options.where((o) => o.$1 == value).firstOrNull?.$2 ?? '';
    Widget w = Builder(
      builder: (anchor) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(
          showMamMenuAt(
            anchor,
            entries: [
              for (final (v, l) in options) MamMenuItem(label: l, checked: v == value, onSelect: () => onChanged(v)),
            ],
          ),
        ),
        child: Container(
          width: width,
          height: MamSize.control,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: c.surface3,
            borderRadius: BorderRadius.circular(MamRadius.control),
            border: Border.all(color: c.lineStrong),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.sm, color: c.fg),
                ),
              ),
              const SizedBox(width: 4),
              Icon(LucideIcons.chevronDown, size: 12, color: c.fgFaint),
            ],
          ),
        ),
      ),
    );
    if (tooltip != null) w = Tooltip(message: tooltip!, waitDuration: MamMotion.tooltip, child: w);
    return Semantics(button: true, label: tooltip, value: label, child: w);
  }
}
