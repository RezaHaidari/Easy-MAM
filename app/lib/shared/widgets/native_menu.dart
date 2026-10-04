import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Menus as the system draws them: compact rows (about 28 pt on desktops, 44 pt on phones
/// and tablets), an icon column, the shortcut on the right, destructive actions in red.
abstract final class NativeMenu {
  static bool get desktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
    _ => false,
  };

  static double get itemHeight => desktop ? 28 : 44;
  static EdgeInsets get itemPadding => EdgeInsets.symmetric(horizontal: desktop ? 10 : 14);

  /// The theme of every popup and context menu.
  static PopupMenuThemeData theme(ColorScheme scheme, TextTheme text) => PopupMenuThemeData(
    color: scheme.surfaceContainerHigh,
    surfaceTintColor: Colors.transparent,
    elevation: 10,
    shadowColor: Colors.black54,
    menuPadding: EdgeInsets.symmetric(vertical: desktop ? 4 : 6),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(desktop ? 8 : 12),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5), width: 0.5),
    ),
    textStyle: text.bodyMedium?.copyWith(fontSize: desktop ? 13 : 15),
    labelTextStyle: WidgetStatePropertyAll(text.bodyMedium?.copyWith(fontSize: desktop ? 13 : 15)),
  );

  static const divider = PopupMenuDivider(height: 9);
}

/// One menu row: [label] (or [child]), with an [icon], a [shortcut] hint, and red when
/// [destructive].
class NativeMenuItem<T> extends PopupMenuItem<T> {
  NativeMenuItem({
    super.key,
    super.value,
    super.enabled,
    Widget? child,
    String? label,
    IconData? icon,
    String? shortcut,
    bool destructive = false,
  }) : super(
         height: NativeMenu.itemHeight,
         padding: NativeMenu.itemPadding,
         child: _MenuRow(label: label, icon: icon, shortcut: shortcut, destructive: destructive, child: child),
       );
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({this.label, this.icon, this.shortcut, this.destructive = false, this.child});

  final String? label;
  final IconData? icon;
  final String? shortcut;
  final bool destructive;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = destructive ? theme.colorScheme.error : null;
    final size = NativeMenu.desktop ? 15.0 : 20.0;
    final content = child ?? Text(label ?? '', maxLines: 1, overflow: TextOverflow.ellipsis);
    return IconTheme.merge(
      data: IconThemeData(size: size, color: color ?? theme.colorScheme.onSurfaceVariant),
      child: DefaultTextStyle.merge(
        style: color == null ? null : TextStyle(color: color),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon), SizedBox(width: NativeMenu.desktop ? 8 : 12)],
            Flexible(child: content),
            if (shortcut != null) ...[
              const SizedBox(width: 24),
              const Spacer(),
              Text(shortcut!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ],
        ),
      ),
    );
  }
}
