import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../layout/breakpoints.dart';
import 'native_menu.dart';

/// Shows [items] as a menu at the pointer when [child] is right-clicked, or touched and
/// held on phones and tablets (an action sheet on iOS). The innermost region wins.
class ContextMenuRegion<T> extends StatelessWidget {
  const ContextMenuRegion({super.key, required this.items, required this.onSelected, required this.child, this.title});

  /// Built when the menu opens, so it reflects the current state.
  final List<PopupMenuEntry<T>> Function(BuildContext context) items;
  final void Function(T value) onSelected;
  final Widget child;

  /// Heading of the action sheet the menu becomes on iOS (the item's name).
  final String? title;

  Future<void> _open(BuildContext context, Offset position) async {
    final value = await NativeMenu.show<T>(context, position: position, entries: items(context), title: title);
    if (value != null) onSelected(value);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onSecondaryTapUp: (d) => _open(context, d.globalPosition),
    onLongPressStart: isTouchPlatform(context)
        ? (d) {
            unawaited(HapticFeedback.mediumImpact());
            unawaited(_open(context, d.globalPosition));
          }
        : null,
    child: child,
  );
}
