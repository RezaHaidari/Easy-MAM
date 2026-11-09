import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';

/// Menus as the system draws them. On desktops: compact rows (24 pt) that fill with the
/// accent colour under the pointer, an icon column, the shortcut on the right, destructive
/// actions in red, as on the web. On iPhone and iPad the same entries open as an action sheet.
abstract final class NativeMenu {
  static bool get desktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
    _ => false,
  };

  static double get itemHeight => desktop ? 24 : 44;
  static EdgeInsets get itemPadding => EdgeInsets.zero;

  static const divider = PopupMenuDivider(height: 9);

  /// Shows [entries] as a menu at [position] (global): a popup menu on desktops, an action
  /// sheet on iOS when every entry is a [NativeMenuItem] or a divider.
  static Future<T?> show<T>(
    BuildContext context, {
    required Offset position,
    required List<PopupMenuEntry<T>> entries,
    String? title,
  }) async {
    if (entries.isEmpty) return null;
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        entries.every((e) => e is NativeMenuItem<T> || e is PopupMenuDivider)) {
      return showSheet<T>(context, entries: entries, title: title);
    }
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final local = overlay.globalToLocal(position);
    return showMenu<T>(
      context: context,
      position: RelativeRect.fromRect(local & const Size(1, 1), Offset.zero & overlay.size),
      items: entries,
    );
  }

  /// Shows [entries] under (or beside) the widget of [anchor].
  static Future<T?> showAt<T>(BuildContext anchor, {required List<PopupMenuEntry<T>> entries, String? title}) {
    final box = anchor.findRenderObject()! as RenderBox;
    final corner = box.localToGlobal(Offset(0, box.size.height + 2));
    return show<T>(anchor, position: corner, entries: entries, title: title);
  }

  /// The iOS action sheet of [entries] (dividers are dropped; disabled items hide).
  static Future<T?> showSheet<T>(BuildContext context, {required List<PopupMenuEntry<T>> entries, String? title}) {
    unawaited(HapticFeedback.selectionClick());
    final items = [
      for (final e in entries)
        if (e is NativeMenuItem<T> && e.enabled) e,
    ];
    return showCupertinoModalPopup<T>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: title == null ? null : Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        actions: [
          for (final item in items)
            CupertinoActionSheetAction(
              isDestructiveAction: item.destructive,
              onPressed: () => Navigator.pop(sheet, item.value),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (item.icon != null) ...[Icon(item.icon, size: 20), const SizedBox(width: 10)],
                  Flexible(
                    child: item.label != null
                        ? Text(item.label!, maxLines: 1, overflow: TextOverflow.ellipsis)
                        : DefaultTextStyle.merge(
                            style: const TextStyle(fontSize: 18),
                            child: item.content ?? const SizedBox(),
                          ),
                  ),
                  if (item.checked) ...[const SizedBox(width: 8), const Icon(CupertinoIcons.check_mark, size: 18)],
                ],
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: Text(MaterialLocalizations.of(sheet).cancelButtonLabel),
        ),
      ),
    );
  }
}

/// One menu row: [label] (or [child]), with an [icon], a [shortcut] hint, a check mark when
/// [checked], and red when [destructive].
class NativeMenuItem<T> extends PopupMenuItem<T> {
  NativeMenuItem({
    super.key,
    super.value,
    super.enabled,
    Widget? child,
    this.label,
    this.icon,
    this.shortcut,
    this.destructive = false,
    this.checked = false,
  }) : content = child,
       super(
         height: NativeMenu.itemHeight,
         padding: NativeMenu.itemPadding,
         child: _MenuRow(
           label: label,
           icon: icon,
           shortcut: shortcut,
           destructive: destructive,
           checked: checked,
           enabled: enabled,
           child: child,
         ),
       );

  final String? label;
  final IconData? icon;
  final String? shortcut;
  final bool destructive;
  final bool checked;

  /// The custom content given instead of a [label].
  final Widget? content;
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({
    this.label,
    this.icon,
    this.shortcut,
    this.destructive = false,
    this.checked = false,
    this.enabled = true,
    this.child,
  });

  final String? label;
  final IconData? icon;
  final String? shortcut;
  final bool destructive;
  final bool checked;
  final bool enabled;
  final Widget? child;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final desktop = NativeMenu.desktop;
    final lit = desktop && _hover && widget.enabled;
    final base = widget.destructive ? c.danger : c.fg;
    final color = !widget.enabled
        ? c.fgFaint
        : lit
        ? Colors.white
        : base;
    final size = desktop ? 14.0 : 20.0;
    final content = widget.child ?? Text(widget.label ?? '', maxLines: 1, overflow: TextOverflow.ellipsis);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        constraints: BoxConstraints(minHeight: NativeMenu.itemHeight),
        padding: EdgeInsets.symmetric(horizontal: desktop ? 8 : 14),
        decoration: BoxDecoration(
          color: lit ? (widget.destructive ? c.danger : c.accent) : Colors.transparent,
          borderRadius: BorderRadius.circular(MamRadius.menuItem),
        ),
        child: IconTheme.merge(
          data: IconThemeData(size: size, color: lit ? Colors.white : (widget.destructive ? c.danger : c.fgMuted)),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: color, fontSize: desktop ? 13 : 16),
            child: Row(
              children: [
                if (widget.icon != null) ...[Icon(widget.icon), SizedBox(width: desktop ? 7 : 12)],
                // The label takes the room before the shortcut (a Flexible beside a Spacer would
                // get only half of it and cut the label short).
                if (widget.checked || widget.shortcut != null) Expanded(child: content) else Flexible(child: content),
                if (widget.shortcut != null) ...[
                  const SizedBox(width: 24),
                  Text(
                    widget.shortcut!,
                    style: TextStyle(color: color.withValues(alpha: 0.6), fontSize: desktop ? 12 : 14),
                  ),
                ],
                if (widget.checked) ...[
                  const SizedBox(width: 12),
                  Icon(Icons.check_rounded, size: desktop ? 13 : 18, color: lit ? Colors.white : c.accent),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A button that opens a menu of [itemBuilder]'s entries: a popup on desktops, an action
/// sheet on iOS (see [NativeMenu.show]).
class MamMenuButton<T> extends StatelessWidget {
  const MamMenuButton({
    super.key,
    required this.itemBuilder,
    required this.onSelected,
    this.icon,
    this.tooltip,
    this.child,
    this.title,
    this.enabled = true,
  });

  final List<PopupMenuEntry<T>> Function(BuildContext context) itemBuilder;
  final ValueChanged<T> onSelected;
  final Widget? icon;
  final String? tooltip;

  /// Shown instead of an icon button; tapping it opens the menu.
  final Widget? child;

  /// Heading of the iOS action sheet.
  final String? title;
  final bool enabled;

  Future<void> _open(BuildContext anchor) async {
    final picked = await NativeMenu.showAt<T>(anchor, entries: itemBuilder(anchor), title: title);
    if (picked != null) onSelected(picked);
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (anchor) {
      if (child != null) {
        final c = InkWell(
          borderRadius: BorderRadius.circular(MamRadius.button),
          onTap: enabled ? () => _open(anchor) : null,
          child: child,
        );
        return tooltip == null ? c : Tooltip(message: tooltip!, child: c);
      }
      return IconButton(
        tooltip: tooltip,
        onPressed: enabled ? () => _open(anchor) : null,
        icon: icon ?? Icon(Icons.adaptive.more_rounded),
      );
    },
  );
}
