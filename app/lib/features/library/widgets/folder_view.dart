import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/context_menu.dart';
import '../folder_tree.dart';

enum FolderAction { open, analyzeAll, stopWatching }

/// A folder in the library's folders view: its cover, name and how much is in it.
class FolderTile extends StatelessWidget {
  const FolderTile({super.key, required this.folder, required this.onOpen, required this.onAction});

  final FolderNode folder;
  final VoidCallback onOpen;
  final ValueChanged<FolderAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final poster = folder.cover?.posterPath;
    final icon = switch (folder.kind) {
      FolderKind.photos => Icons.photo_library_rounded,
      FolderKind.album => Icons.photo_album_outlined,
      _ => Icons.folder_rounded,
    };
    return ContextMenuRegion<FolderAction>(
      items: (context) => [
        PopupMenuItem(value: FolderAction.open, child: Text(l10n.open)),
        PopupMenuItem(value: FolderAction.analyzeAll, child: Text(l10n.folderAnalyzeAll)),
        if (folder.source != null) PopupMenuItem(value: FolderAction.stopWatching, child: Text(l10n.sourceRemove)),
      ],
      onSelected: onAction,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (poster != null)
                      Image.file(
                        File(poster),
                        fit: BoxFit.cover,
                        cacheWidth: 480,
                        errorBuilder: (_, _, _) => ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
                      )
                    else
                      ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
                    // A soft fade so the folder mark reads on any picture.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0x99000000)],
                        ),
                      ),
                    ),
                    Positioned(
                      left: Gap.sm,
                      bottom: Gap.sm,
                      child: Icon(icon, color: Colors.white, size: 28),
                    ),
                    if (folder.source != null)
                      Positioned(
                        right: Gap.sm,
                        top: Gap.sm,
                        child: Tooltip(
                          message: l10n.folderWatched,
                          child: const Icon(Icons.sync_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      folder.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      l10n.folderItems(folder.total),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the folders view is: "Folders › Photos › Holiday", each part tappable.
class FolderBreadcrumbs extends StatelessWidget {
  const FolderBreadcrumbs({super.key, required this.path, required this.onOpen});

  /// From the root (whose name is empty) to the current folder.
  final List<FolderNode> path;
  final ValueChanged<String?> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true, // the current folder stays in view
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.folderUp,
            icon: const Icon(Icons.arrow_upward_rounded),
            onPressed: () => onOpen(path.length > 2 ? path[path.length - 2].id : null),
          ),
          for (final (i, f) in path.indexed) ...[
            if (i > 0) Icon(Icons.chevron_right_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
            TextButton(
              onPressed: i == path.length - 1 ? null : () => onOpen(i == 0 ? null : f.id),
              child: Text(
                i == 0 ? l10n.folderRoot : f.name,
                style: i == path.length - 1 ? const TextStyle(fontWeight: FontWeight.w600) : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
