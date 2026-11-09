import 'dart:io';

import 'package:flutter/material.dart';

import '../../cloud/widgets/cloud_widgets.dart' show CloudBadge;
import '../../../domain/entities/app_settings.dart' show FileLayout;
import '../../../shared/widgets/file_layout.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/video_item.dart';
import '../../../shared/widgets/context_menu.dart';
import '../../../shared/widgets/pill.dart';
import '../analysis_error.dart';
import '../library_controller.dart';
import '../media_import.dart';
import '../../../shared/widgets/native_menu.dart';

enum ImageAction {
  open,
  favorite,
  unfavorite,
  reveal,
  analyzeQuick,
  analyzeStandard,
  analyzeDeep,
  cancelAnalysis,
  viewActivity,
  remove,
  openWith,
  copyPath,
  uploadToCloud,
  showInCloud,
}

/// A still image in the library grid: poster, size and what the analysis found.
class ImageCard extends StatelessWidget {
  const ImageCard({
    super.key,
    required this.image,
    required this.analysisState,
    required this.onOpen,
    required this.onAction,
    this.analysisProgress,
    this.error,
    this.inCloud = false,
    this.favorite = false,
    this.layout = FileLayout.large,
  });

  /// Large icons (this card), small icons or a list row.
  final FileLayout layout;

  final VideoItem image;
  final AnalysisState analysisState;
  final IndexProgress? analysisProgress;
  final String? error;

  /// The file has a copy in Easy MAM Cloud (its menu offers to show it, not upload it).
  final bool inCloud;

  /// Among the user's favourites (a star on the picture; the menu offers to remove it).
  final bool favorite;
  final VoidCallback onOpen;
  final void Function(ImageAction) onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (layout != FileLayout.large) return _compact(context);
    final card = Card(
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
                  _ImagePoster(path: image.posterPath, original: image.path),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (favorite) const FavoriteStar(),
                        if (favorite) const SizedBox(width: 4),
                        CloudBadge(itemId: image.id),
                      ],
                    ),
                  ),
                  Positioned(top: 8, left: 8, child: FileFlags(flags: _flags(context))),
                  if (image.format.isNotEmpty) Positioned(left: 8, bottom: 8, child: ThumbLabel(text: image.format)),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.image_outlined, size: 13, color: Colors.white),
                          if (image.width > 0) ...[
                            const SizedBox(width: 4),
                            Text(
                              '${image.width}×${image.height}',
                              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  // Only the image being worked on shows a bar; waiting ones just say "Queued".
                  if (analysisState == AnalysisState.analyzing)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(value: analysisProgress?.fraction, minHeight: 3),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.xs, Gap.md),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          image.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        _status(context),
                      ],
                    ),
                  ),
                  PopupMenuButton<ImageAction>(
                    tooltip: l10n.moreActions,
                    icon: Icon(Icons.more_horiz, color: scheme.onSurfaceVariant),
                    onSelected: onAction,
                    itemBuilder: _menu,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return ContextMenuRegion<ImageAction>(items: _menu, onSelected: onAction, child: card);
  }

  /// T thumbnail, D described: green when ready, red when not.
  List<FileFlag> _flags(BuildContext context) {
    final l10n = context.l10n;
    return [
      FileFlag(
        'T',
        ok: image.posterPath != null,
        tooltip: image.posterPath != null ? l10n.flagThumbnailReady : l10n.flagThumbnailMissing,
      ),
      FileFlag(
        'D',
        ok: image.analyzedDepth != null,
        tooltip: image.analyzedDepth != null ? l10n.flagDescribed : l10n.flagNotDescribed,
      ),
    ];
  }

  /// Small icon or list row.
  Widget _compact(BuildContext context) {
    final list = layout == FileLayout.list;
    return ContextMenuRegion<ImageAction>(
      items: _menu,
      onSelected: onAction,
      child: CompactFileTile(
        layout: layout,
        thumbnail: _ImagePoster(path: image.posterPath, original: image.path),
        title: image.name,
        details: list
            ? [
                if (image.format.isNotEmpty) image.format,
                if (image.width > 0) '${image.width}×${image.height}',
                if (image.size > 0) formatBytes(image.size),
                MaterialLocalizations.of(context).formatMediumDate(image.addedAt),
              ].join(' · ')
            : null,
        status: list ? _status(context) : null,
        badge: CloudBadge(itemId: image.id),
        flags: _flags(context),
        format: image.format.isEmpty ? null : image.format,
        progress: analysisState == AnalysisState.analyzing ? analysisProgress?.fraction ?? double.nan : null,
        onOpen: onOpen,
        menu: list
            ? PopupMenuButton<ImageAction>(
                tooltip: context.l10n.moreActions,
                icon: const Icon(Icons.more_horiz),
                onSelected: onAction,
                itemBuilder: _menu,
              )
            : null,
      ),
    );
  }

  bool get _running => analysisState == AnalysisState.analyzing || analysisState == AnalysisState.queued;

  /// The "…" button and the right-click menu.
  List<PopupMenuEntry<ImageAction>> _menu(BuildContext context) {
    final l10n = context.l10n;
    final running = _running;
    return [
      NativeMenuItem(value: ImageAction.open, icon: Icons.open_in_new_rounded, label: l10n.openItem),
      NativeMenuItem(value: ImageAction.openWith, icon: Icons.launch_rounded, label: l10n.openWithDefaultApp),
      NativeMenuItem(value: ImageAction.reveal, icon: Icons.folder_open_outlined, label: revealLabel(context)),
      NativeMenuItem(value: ImageAction.copyPath, icon: Icons.content_copy_rounded, label: l10n.copyPath),
      if (favorite)
        NativeMenuItem(value: ImageAction.unfavorite, icon: Icons.star_rounded, label: l10n.removeFromFavorites)
      else
        NativeMenuItem(value: ImageAction.favorite, icon: Icons.star_border_rounded, label: l10n.addToFavorites),
      NativeMenu.divider,
      if (inCloud)
        NativeMenuItem(value: ImageAction.showInCloud, icon: Icons.cloud_outlined, label: l10n.cloudShowInCloud)
      else
        NativeMenuItem(
          value: ImageAction.uploadToCloud,
          icon: Icons.cloud_upload_outlined,
          label: l10n.cloudUploadToCloudChoose,
        ),
      NativeMenu.divider,
      if (running)
        NativeMenuItem(value: ImageAction.cancelAnalysis, icon: Icons.stop_circle_outlined, label: l10n.cancelAnalysis)
      else ...[
        NativeMenuItem(
          value: ImageAction.analyzeQuick,
          icon: Icons.bolt_rounded,
          label: l10n.analyzeImageWith(l10n.depthQuick),
        ),
        NativeMenuItem(
          value: ImageAction.analyzeStandard,
          icon: Icons.auto_awesome_outlined,
          label: l10n.analyzeImageWith(l10n.depthStandard),
        ),
        NativeMenuItem(
          value: ImageAction.analyzeDeep,
          icon: Icons.travel_explore_rounded,
          label: l10n.analyzeImageWith(l10n.depthDeep),
        ),
      ],
      NativeMenu.divider,
      NativeMenuItem(value: ImageAction.viewActivity, icon: Icons.history_rounded, label: l10n.activityViewForVideo),
      NativeMenuItem(
        value: ImageAction.remove,
        icon: Icons.delete_outline_rounded,
        destructive: true,
        label: l10n.removeFromLibrary,
      ),
    ];
  }

  Widget _status(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    const violet = AnnotationPalette.scene;
    final pill = switch (analysisState) {
      AnalysisState.analyzing => Pill(
        label: l10n.statusImageAnalyzing(formatPercent(analysisProgress?.fraction ?? 0)),
        color: violet,
        icon: Icons.auto_awesome_rounded,
        filled: true,
      ),
      AnalysisState.queued => Pill(label: l10n.statusImageQueued, color: violet, icon: Icons.auto_awesome_rounded),
      AnalysisState.analyzed => Pill(
        label: image.objectCount > 0 ? l10n.statusObjects(image.objectCount) : l10n.statusDescribed,
        color: violet,
        icon: image.objectCount > 0 ? Icons.select_all_rounded : Icons.subject_rounded,
      ),
      AnalysisState.failed => Pill(label: l10n.statusAnalysisFailed, color: scheme.error, icon: Icons.error_outline),
      AnalysisState.notAnalyzed => Pill(label: l10n.statusNotAnalyzed),
    };
    final raw = error ?? image.lastError;
    final message = raw == null ? null : analysisErrorText(context, raw);
    return message != null && analysisState == AnalysisState.failed ? Tooltip(message: message, child: pill) : pill;
  }
}

class _ImagePoster extends StatelessWidget {
  const _ImagePoster({required this.path, required this.original});
  final String? path;

  /// Shown (decoded small) until the poster exists.
  final String original;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      color: scheme.surfaceContainerHigh,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: scheme.onSurfaceVariant.withValues(alpha: 0.5), size: 32),
    );
    var p = path;
    if (p == null || !File(p).existsSync()) p = original;
    if (!File(p).existsSync()) return placeholder;
    return ColoredBox(
      color: scheme.surfaceContainerHigh,
      child: Image.file(File(p), fit: BoxFit.cover, cacheWidth: 640, errorBuilder: (_, _, _) => placeholder),
    );
  }
}
