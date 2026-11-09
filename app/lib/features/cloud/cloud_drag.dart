import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../shared/ui/ui.dart';

/// Cloud files and folders being dragged in the cloud browser (onto a folder: moved
/// there; with ⌥ held when dropped: copied).
@immutable
class CloudDragItems {
  const CloudDragItems({this.assets = const [], this.bins = const []});

  final List<int> assets;
  final List<int> bins;

  int get count => assets.length + bins.length;

  /// A drop as a copy (⌥ / Alt held), as Finder does.
  static bool get copying => HardwareKeyboard.instance.isAltPressed;
}

/// Lets a tile be dragged onto cloud folders (desktops; touch screens keep their long press
/// for the menu). The page rebuilds when a click changes the selection, so [items] already
/// follows it when the drag starts.
class CloudDraggable extends StatelessWidget {
  const CloudDraggable({super.key, required this.items, required this.child, this.enabled = true});

  final CloudDragItems items;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return Draggable<CloudDragItems>(
      data: items,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: _DragBadge(count: items.count),
      child: child,
    );
  }
}

class _DragBadge extends StatelessWidget {
  const _DragBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Transform.translate(
      offset: const Offset(10, 10),
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: c.accent,
            borderRadius: BorderRadius.circular(MamRadius.capsule),
            boxShadow: c.shadowPop,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.files, size: 14, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                context.l10n.cloudDragCount(count),
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A cloud folder things can be dropped on: lit while a drag is over it. [accepts] says
/// whether these items may go there (not a folder into itself; a folder the user can
/// write to).
class CloudDropTarget extends StatelessWidget {
  const CloudDropTarget({super.key, required this.onDrop, required this.child, this.accepts, this.radius});

  final void Function(CloudDragItems items, bool copy) onDrop;
  final bool Function(CloudDragItems items)? accepts;
  final Widget child;
  final double? radius;

  @override
  Widget build(BuildContext context) => DragTarget<CloudDragItems>(
    onWillAcceptWithDetails: (d) => d.data.count > 0 && (accepts?.call(d.data) ?? true),
    onAcceptWithDetails: (d) => onDrop(d.data, CloudDragItems.copying),
    builder: (context, candidates, _) {
      if (candidates.isEmpty) return child;
      final c = context.mam;
      return Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(radius ?? MamRadius.card),
                  border: Border.all(color: c.accent, width: 2),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
