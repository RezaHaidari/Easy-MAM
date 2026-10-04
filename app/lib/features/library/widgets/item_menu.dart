import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../domain/entities/video_item.dart';
import '../../../shared/widgets/context_menu.dart';
import '../../cloud/cloud_actions.dart';
import '../media_import.dart';
import '../../../shared/widgets/native_menu.dart';

enum _ItemAction { open, openWith, reveal, copyPath, uploadToCloud, showInCloud }

/// Right-click (or touch and hold) on anything that stands for a library file, outside the
/// library grid: search results, activity rows, the video and image pages.
class ItemContextMenu extends ConsumerWidget {
  const ItemContextMenu({super.key, required this.item, required this.child, this.onOpen});

  final VideoItem? item;
  final Widget child;

  /// Shown first when set (pages that are the item itself leave it out).
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = item;
    if (v == null) return child;
    return ContextMenuRegion<_ItemAction>(
      items: (context) {
        final l10n = context.l10n;
        final inCloud = isInCloud(ref, v);
        return [
          if (onOpen != null)
            NativeMenuItem(value: _ItemAction.open, icon: Icons.open_in_new_rounded, label: l10n.openItem),
          NativeMenuItem(value: _ItemAction.openWith, icon: Icons.launch_rounded, label: l10n.openWithDefaultApp),
          NativeMenuItem(value: _ItemAction.reveal, icon: Icons.folder_open_outlined, label: revealLabel(context)),
          if (!v.isPhotosAsset)
            NativeMenuItem(value: _ItemAction.copyPath, icon: Icons.content_copy_rounded, label: l10n.copyPath),
          NativeMenu.divider,
          if (inCloud)
            NativeMenuItem(value: _ItemAction.showInCloud, icon: Icons.cloud_outlined, label: l10n.cloudShowInCloud)
          else
            NativeMenuItem(
              value: _ItemAction.uploadToCloud,
              icon: Icons.cloud_upload_outlined,
              label: l10n.cloudUploadToCloudChoose,
            ),
        ];
      },
      onSelected: (a) => switch (a) {
        _ItemAction.open => onOpen?.call(),
        _ItemAction.openWith => unawaited(openWithDefaultApp(ref, v)),
        _ItemAction.reveal => unawaited(revealOrShare(context, v)),
        _ItemAction.copyPath => unawaited(copyText(context, v.path)),
        _ItemAction.uploadToCloud => unawaited(uploadItemsToCloud(context, ref, [v], choose: true)),
        _ItemAction.showInCloud => showItemInCloud(context, ref, v),
      },
      child: child,
    );
  }
}
