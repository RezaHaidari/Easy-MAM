import 'dart:io';

import 'package:flutter/material.dart';

import '../../cloud/widgets/cloud_widgets.dart' show CloudBadge;
import '../../../domain/entities/app_settings.dart' show FileLayout;
import '../../../shared/widgets/file_layout.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/video_item.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/context_menu.dart';
import '../../../shared/widgets/pill.dart';
import '../library_controller.dart';
import '../media_import.dart';
import '../../../shared/widgets/native_menu.dart';

enum VideoAction {
  open,
  favorite,
  unfavorite,
  reveal,
  indexNow,
  reindex,
  cancel,
  analyzeQuick,
  analyzeStandard,
  analyzeDeep,
  cancelAnalysis,
  rebuildProxy,
  deleteProxy,
  viewActivity,
  remove,
  openWith,
  copyPath,
  uploadToCloud,
  showInCloud,
}

class VideoCard extends StatelessWidget {
  const VideoCard({
    super.key,
    required this.video,
    required this.state,
    required this.progress,
    required this.onOpen,
    required this.onAction,
    this.error,
    this.inCloud = false,
    this.favorite = false,
    this.analysisState = AnalysisState.notAnalyzed,
    this.analysisProgress,
    this.layout = FileLayout.large,
  });

  /// Large icons (this card), small icons or a list row.
  final FileLayout layout;

  final VideoItem video;
  final IndexState state;
  final IndexProgress? progress;
  final String? error;

  /// The file has a copy in Easy MAM Cloud (its menu offers to show it, not upload it).
  final bool inCloud;

  /// Among the user's favourites (a star on the picture; the menu offers to remove it).
  final bool favorite;
  final VoidCallback onOpen;
  final void Function(VideoAction) onAction;
  final AnalysisState analysisState;
  final IndexProgress? analysisProgress;

  @override
  Widget build(BuildContext context) {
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
                  _Poster(path: video.posterPath),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (favorite) const FavoriteStar(),
                        if (favorite) const SizedBox(width: 4),
                        CloudBadge(itemId: video.id),
                      ],
                    ),
                  ),
                  Positioned(top: 8, left: 8, child: FileFlags(flags: _flags(context))),
                  if (video.format.isNotEmpty) Positioned(left: 8, bottom: 8, child: ThumbLabel(text: video.format)),
                  if (video.durationSec > 0)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          formatClock(video.durationSec),
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  // Only the file being worked on shows a bar; waiting ones just say "Queued".
                  if (state == IndexState.indexing || analysisState == AnalysisState.analyzing)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: state == IndexState.indexing ? progress?.fraction : analysisProgress?.fraction,
                        minHeight: 3,
                      ),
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
                          video.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        // Once indexed, the script status is the more useful one.
                        switch ((state, _scriptPill(context))) {
                          (IndexState.ready, final Widget script) => script,
                          // Narrow cards (phones) have room for one: the step that runs now.
                          (_, final Widget script) when WindowSize.of(context).isCompact =>
                            state == IndexState.indexing || state == IndexState.queued || state == IndexState.failed
                                ? _StatusPill(state: state, progress: progress, error: error ?? video.lastError)
                                : script,
                          // (Both shrink in a narrow card, so neither is squeezed to nothing.)
                          (_, final Widget script) => Row(
                            children: [
                              Flexible(
                                child: _StatusPill(state: state, progress: progress, error: error ?? video.lastError),
                              ),
                              const SizedBox(width: 6),
                              Flexible(child: script),
                            ],
                          ),
                          _ => _StatusPill(state: state, progress: progress, error: error ?? video.lastError),
                        },
                      ],
                    ),
                  ),
                  PopupMenuButton<VideoAction>(
                    tooltip: context.l10n.moreActions,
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
    return ContextMenuRegion<VideoAction>(items: _menu, onSelected: onAction, child: card);
  }

  /// T thumbnail, P proxy, D described: green when ready, red when not.
  List<FileFlag> _flags(BuildContext context) {
    final l10n = context.l10n;
    return [
      FileFlag(
        'T',
        ok: video.posterPath != null,
        tooltip: video.posterPath != null ? l10n.flagThumbnailReady : l10n.flagThumbnailMissing,
      ),
      FileFlag(
        'P',
        ok: video.hasProxy,
        tooltip: video.hasProxy ? l10n.flagProxyReady(video.proxyHeight) : l10n.flagProxyMissing,
      ),
      FileFlag(
        'D',
        ok: video.analyzedDepth != null,
        tooltip: video.analyzedDepth != null ? l10n.flagDescribed : l10n.flagNotDescribed,
      ),
    ];
  }

  /// Small icon or list row.
  Widget _compact(BuildContext context) {
    final working = state == IndexState.indexing || analysisState == AnalysisState.analyzing;
    final list = layout == FileLayout.list;
    final error = this.error ?? video.lastError;
    return ContextMenuRegion<VideoAction>(
      items: _menu,
      onSelected: onAction,
      child: CompactFileTile(
        layout: layout,
        thumbnail: _Poster(path: video.posterPath),
        title: video.name,
        details: list
            ? [
                if (video.format.isNotEmpty) video.format,
                if (video.durationSec > 0) formatClock(video.durationSec),
                if (video.width > 0) '${video.width}×${video.height}',
                if (video.size > 0) formatBytes(video.size),
                MaterialLocalizations.of(context).formatMediumDate(video.addedAt),
              ].join(' · ')
            : null,
        status: list
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (state != IndexState.ready)
                    Flexible(
                      child: _StatusPill(state: state, progress: progress, error: error),
                    ),
                  if (_scriptPill(context) case final script?) ...[
                    if (state != IndexState.ready) const SizedBox(width: 6),
                    Flexible(child: script),
                  ],
                ],
              )
            : null,
        badge: CloudBadge(itemId: video.id),
        flags: _flags(context),
        format: video.format.isEmpty ? null : video.format,
        corner: video.durationSec > 0 ? ThumbLabel(text: formatClock(video.durationSec)) : null,
        progress: working
            ? (state == IndexState.indexing ? progress?.fraction : analysisProgress?.fraction) ?? double.nan
            : null,
        onOpen: onOpen,
        menu: list
            ? PopupMenuButton<VideoAction>(
                tooltip: context.l10n.moreActions,
                icon: const Icon(Icons.more_horiz),
                onSelected: onAction,
                itemBuilder: _menu,
              )
            : null,
      ),
    );
  }

  /// The "…" button and the right-click menu.
  List<PopupMenuEntry<VideoAction>> _menu(BuildContext context) => [
    NativeMenuItem(value: VideoAction.open, icon: Icons.open_in_new_rounded, label: context.l10n.openItem),
    NativeMenuItem(value: VideoAction.openWith, icon: Icons.launch_rounded, label: context.l10n.openWithDefaultApp),
    NativeMenuItem(value: VideoAction.reveal, icon: Icons.folder_open_outlined, label: revealLabel(context)),
    NativeMenuItem(value: VideoAction.copyPath, icon: Icons.content_copy_rounded, label: context.l10n.copyPath),
    if (favorite)
      NativeMenuItem(value: VideoAction.unfavorite, icon: Icons.star_rounded, label: context.l10n.removeFromFavorites)
    else
      NativeMenuItem(value: VideoAction.favorite, icon: Icons.star_border_rounded, label: context.l10n.addToFavorites),
    NativeMenu.divider,
    if (inCloud)
      NativeMenuItem(value: VideoAction.showInCloud, icon: Icons.cloud_outlined, label: context.l10n.cloudShowInCloud)
    else
      NativeMenuItem(
        value: VideoAction.uploadToCloud,
        icon: Icons.cloud_upload_outlined,
        label: context.l10n.cloudUploadToCloudChoose,
      ),
    NativeMenu.divider,
    if (state == IndexState.indexing || state == IndexState.queued)
      NativeMenuItem(value: VideoAction.cancel, icon: Icons.stop_circle_outlined, label: context.l10n.cancelIndexing)
    else if (state == IndexState.ready)
      NativeMenuItem(value: VideoAction.reindex, icon: Icons.refresh_rounded, label: context.l10n.reindex)
    else if (state != IndexState.waitingForModel)
      NativeMenuItem(value: VideoAction.indexNow, icon: Icons.manage_search_rounded, label: context.l10n.indexNow),
    NativeMenu.divider,
    if (analysisState == AnalysisState.analyzing || analysisState == AnalysisState.queued)
      NativeMenuItem(
        value: VideoAction.cancelAnalysis,
        icon: Icons.stop_circle_outlined,
        label: context.l10n.cancelAnalysis,
      )
    else if (state != IndexState.waitingForModel) ...[
      NativeMenuItem(
        value: VideoAction.analyzeQuick,
        icon: Icons.bolt_rounded,
        label: context.l10n.analyzeWith(context.l10n.depthQuick),
      ),
      NativeMenuItem(
        value: VideoAction.analyzeStandard,
        icon: Icons.auto_awesome_outlined,
        label: context.l10n.analyzeWith(context.l10n.depthStandard),
      ),
      NativeMenuItem(
        value: VideoAction.analyzeDeep,
        icon: Icons.travel_explore_rounded,
        label: context.l10n.analyzeWith(context.l10n.depthDeep),
      ),
    ],
    if (state == IndexState.ready || video.hasProxy) ...[
      NativeMenu.divider,
      if (state == IndexState.ready)
        NativeMenuItem(
          value: VideoAction.rebuildProxy,
          icon: Icons.movie_filter_outlined,
          label: context.l10n.rebuildProxy,
        ),
      if (video.hasProxy)
        NativeMenuItem(
          value: VideoAction.deleteProxy,
          icon: Icons.layers_clear_outlined,
          label: context.l10n.deleteProxy,
        ),
    ],
    NativeMenu.divider,
    NativeMenuItem(
      value: VideoAction.viewActivity,
      icon: Icons.history_rounded,
      label: context.l10n.activityViewForVideo,
    ),
    NativeMenuItem(
      value: VideoAction.remove,
      icon: Icons.delete_outline_rounded,
      destructive: true,
      label: context.l10n.removeFromLibrary,
    ),
  ];
}

extension on VideoCard {
  Widget? _scriptPill(BuildContext context) {
    final l10n = context.l10n;
    const violet = AnnotationPalette.scene;
    return switch (analysisState) {
      AnalysisState.analyzing => Pill(
        label: l10n.statusAnalyzing(formatPercent(analysisProgress?.fraction ?? 0)),
        color: violet,
        icon: Icons.auto_awesome_rounded,
        filled: true,
      ),
      AnalysisState.queued => Pill(label: l10n.statusAnalysisQueued, color: violet, icon: Icons.auto_awesome_rounded),
      AnalysisState.analyzed => Pill(
        label: l10n.statusScript(video.annotationCount),
        color: violet,
        icon: Icons.subject_rounded,
      ),
      AnalysisState.failed => Pill(label: l10n.statusAnalysisFailed, color: Theme.of(context).colorScheme.error),
      AnalysisState.notAnalyzed => null,
    };
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.path});
  final String? path;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      color: scheme.surfaceContainerHigh,
      alignment: Alignment.center,
      child: Icon(Icons.movie_outlined, color: scheme.onSurfaceVariant.withValues(alpha: 0.5), size: 32),
    );
    final p = path;
    if (p == null || !File(p).existsSync()) return placeholder;
    return Image.file(File(p), fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder);
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.state, required this.progress, this.error});
  final IndexState state;
  final IndexProgress? progress;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final green = context.mam.ready;
    final amber = context.mam.warn;
    final pill = switch (state) {
      IndexState.ready => Pill(label: l10n.statusReady, color: green, icon: Icons.check_rounded, filled: true),
      IndexState.indexing => Pill(
        label: progress?.stage == 'proxy'
            ? l10n.statusCreatingProxy(formatPercent(progress?.fraction ?? 0))
            : l10n.statusIndexing(formatPercent(progress?.fraction ?? 0)),
        color: scheme.primary,
        filled: true,
      ),
      IndexState.queued => Pill(label: l10n.statusQueued, color: scheme.primary),
      IndexState.notIndexed => Pill(label: l10n.statusNotIndexed),
      IndexState.outdated => Pill(label: l10n.statusOutdated, color: amber, icon: Icons.refresh_rounded),
      IndexState.waitingForModel => Pill(label: l10n.statusWaitingForModel, color: amber),
      IndexState.failed => Pill(label: l10n.statusFailed, color: scheme.error, icon: Icons.error_outline, filled: true),
    };
    return error != null && state == IndexState.failed ? Tooltip(message: error, child: pill) : pill;
  }
}
