import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../layout/breakpoints.dart';

/// Shows [items] as a menu at the pointer when [child] is right-clicked, or touched and
/// held on phones and tablets. The innermost region wins.
class ContextMenuRegion<T> extends StatelessWidget {
  const ContextMenuRegion({super.key, required this.items, required this.onSelected, required this.child});

  /// Built when the menu opens, so it reflects the current state.
  final List<PopupMenuEntry<T>> Function(BuildContext context) items;
  final void Function(T value) onSelected;
  final Widget child;

  Future<void> _open(BuildContext context, Offset position) async {
    final entries = items(context);
    if (entries.isEmpty) return;
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final local = overlay.globalToLocal(position);
    final value = await showMenu<T>(
      context: context,
      position: RelativeRect.fromRect(local & const Size(1, 1), Offset.zero & overlay.size),
      items: entries,
    );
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
