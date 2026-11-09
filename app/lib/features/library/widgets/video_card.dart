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
import '../library_controller.dart';
import '../media_import.dart';
import '../../../shared/widgets/native_menu.dart';
import '../../../shared/ui/lucide_icons.dart';
import '../../../shared/ui/results/asset_card.dart';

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
    final c = context.mam;
    final working = state == IndexState.indexing || analysisState == AnalysisState.analyzing;
    final fraction = working
        ? (state == IndexState.indexing ? progress?.fraction : analysisProgress?.fraction) ?? double.nan
        : null;
    final duration = video.durationSec > 0 ? formatClock(video.durationSec) : null;
    final frame = video.width > 0 ? '${video.width}×${video.height}' : '';
    final badges = [if (favorite) const FavoriteStar(), CloudBadge(itemId: video.id)];
    final status = _status(context);
    final Widget tile = switch (layout) {
      FileLayout.small || FileLayout.list => _compact(context),
      FileLayout.large => AssetCard(
        picture: _Poster(path: video.posterPath, fit: BoxFit.contain),
        name: video.name,
        onTap: onOpen,
        typeIcon: LucideIcons.film,
        typeColor: c.typeVideo,
        facts: [frame, video.format].where((s) => s.isNotEmpty).join(' · '),
        trailing: status.text == null
            ? Text(MaterialLocalizations.of(context).formatShortMonthDay(video.addedAt))
            : _withError(Text(status.text!, style: TextStyle(color: status.color))),
        tone: status.tone,
        toneLabel: status.text ?? context.l10n.statusReady,
        flags: _flags(context),
        duration: duration,
        resolution: resolutionClass(video.width, video.height),
        badges: badges,
        progress: fraction,
        menu: isDesktopPlatform ? null : _moreButton(context),
      ),
      FileLayout.wall => PhotoWallTile(
        picture: _Poster(path: video.posterPath, fit: BoxFit.cover),
        name: video.name,
        caption: frame,
        onTap: onOpen,
        badges: badges,
        duration: duration,
        progress: fraction,
      ),
      FileLayout.filmstrip => FilmstripRow(
        picture: _Poster(path: video.posterPath, fit: BoxFit.contain),
        name: video.name,
        onTap: onOpen,
        typeIcon: LucideIcons.film,
        typeColor: c.typeVideo,
        facts: [
          if (frame.isNotEmpty) '$frame ${resolutionClass(video.width, video.height)}',
          if (video.format.isNotEmpty) video.format,
          if (video.size > 0) formatBytes(video.size),
          MaterialLocalizations.of(context).formatMediumDate(video.addedAt),
        ],
        description: video.lastError,
        chips: [
          _StatusPill(state: state, progress: progress, error: error ?? video.lastError),
          ?_scriptPill(context),
        ],
        duration: duration,
        badges: badges,
        progress: fraction,
        menu: isDesktopPlatform ? null : _moreButton(context),
      ),
    };
    if (layout == FileLayout.small || layout == FileLayout.list) return tile;
    return ContextMenuRegion<VideoAction>(items: _menu, onSelected: onAction, child: tile);
  }

  Widget _moreButton(BuildContext context) => PopupMenuButton<VideoAction>(
    tooltip: context.l10n.moreActions,
    icon: Icon(Icons.more_horiz, size: 18, color: context.mam.fgMuted),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(minimumSize: const Size(32, 32), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
    onSelected: onAction,
    itemBuilder: _menu,
  );

  /// A failure explains itself on hover.
  Widget _withError(Widget child) {
    final message = error ?? video.lastError;
    return message != null && (state == IndexState.failed || analysisState == AnalysisState.failed)
        ? Tooltip(message: message, child: child)
        : child;
  }

  /// What the app is doing with the file, or has found (null text: nothing to say).
  ({String? text, AssetTone tone, Color? color}) _status(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    const script = AnnotationPalette.scene;
    String pct(IndexProgress? p) => formatPercent(p?.fraction ?? 0);
    return switch ((state, analysisState)) {
      (IndexState.failed, _) => (text: l10n.statusFailed, tone: AssetTone.danger, color: c.danger),
      (IndexState.indexing, _) => (
        text: progress?.stage == 'proxy' ? l10n.statusCreatingProxy(pct(progress)) : l10n.statusIndexing(pct(progress)),
        tone: AssetTone.cued,
        color: c.accent,
      ),
      (IndexState.queued, _) => (text: l10n.statusQueued, tone: AssetTone.cued, color: c.accent),
      (_, AnalysisState.analyzing) => (
        text: l10n.statusAnalyzing(pct(analysisProgress)),
        tone: AssetTone.cued,
        color: script,
      ),
      (_, AnalysisState.queued) => (text: l10n.statusAnalysisQueued, tone: AssetTone.cued, color: script),
      (_, AnalysisState.failed) => (text: l10n.statusAnalysisFailed, tone: AssetTone.danger, color: c.danger),
      (IndexState.waitingForModel, _) => (text: l10n.statusWaitingForModel, tone: AssetTone.cued, color: c.warn),
      (IndexState.outdated, _) => (text: l10n.statusOutdated, tone: AssetTone.info, color: c.warn),
      (IndexState.ready, AnalysisState.analyzed) => (
        text: l10n.statusScript(video.annotationCount),
        tone: AssetTone.ready,
        color: script,
      ),
      (IndexState.ready, _) => (text: null, tone: AssetTone.ready, color: null),
      (IndexState.notIndexed, AnalysisState.analyzed) => (
        text: l10n.statusScript(video.annotationCount),
        tone: AssetTone.neutral,
        color: script,
      ),
      (IndexState.notIndexed, _) => (text: l10n.statusNotIndexed, tone: AssetTone.neutral, color: null),
    };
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
  const _Poster({required this.path, this.fit = BoxFit.cover});
  final String? path;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final placeholder = Container(
      color: c.mediaBg,
      alignment: Alignment.center,
      child: Icon(LucideIcons.film, color: c.fgFaint.withValues(alpha: 0.6), size: 28),
    );
    final p = path;
    if (p == null || !File(p).existsSync()) return placeholder;
    return Image.file(File(p), fit: fit, errorBuilder: (_, _, _) => placeholder);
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
