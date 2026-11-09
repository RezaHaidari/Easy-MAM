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
import '../../../shared/ui/lucide_icons.dart';
import '../../../shared/ui/results/asset_card.dart';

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
    final c = context.mam;
    final fraction = analysisState == AnalysisState.analyzing ? analysisProgress?.fraction ?? double.nan : null;
    final frame = image.width > 0 ? '${image.width}×${image.height}' : '';
    final badges = [if (favorite) const FavoriteStar(), CloudBadge(itemId: image.id)];
    final status = _summary(context);
    final Widget tile = switch (layout) {
      FileLayout.small || FileLayout.list => _compact(context),
      FileLayout.large => AssetCard(
        picture: _ImagePoster(path: image.posterPath, original: image.path, fit: BoxFit.contain),
        name: image.name,
        onTap: onOpen,
        typeIcon: LucideIcons.image,
        typeColor: c.typeImage,
        facts: [frame, image.format].where((s) => s.isNotEmpty).join(' · '),
        trailing: status.text == null
            ? Text(MaterialLocalizations.of(context).formatShortMonthDay(image.addedAt))
            : _withError(context, Text(status.text!, style: TextStyle(color: status.color))),
        tone: status.tone,
        toneLabel: status.text ?? context.l10n.statusNotAnalyzed,
        flags: _flags(context),
        resolution: resolutionClass(image.width, image.height),
        badges: badges,
        progress: fraction,
        menu: isDesktopPlatform ? null : _moreButton(context),
      ),
      FileLayout.wall => PhotoWallTile(
        picture: _ImagePoster(path: image.posterPath, original: image.path),
        name: image.name,
        caption: frame,
        onTap: onOpen,
        badges: badges,
        progress: fraction,
      ),
      FileLayout.filmstrip => FilmstripRow(
        picture: _ImagePoster(path: image.posterPath, original: image.path, fit: BoxFit.contain),
        name: image.name,
        onTap: onOpen,
        typeIcon: LucideIcons.image,
        typeColor: c.typeImage,
        facts: [
          if (frame.isNotEmpty) '$frame ${resolutionClass(image.width, image.height)}',
          if (image.format.isNotEmpty) image.format,
          if (image.size > 0) formatBytes(image.size),
          MaterialLocalizations.of(context).formatMediumDate(image.addedAt),
        ],
        chips: [_status(context)],
        badges: badges,
        progress: fraction,
        menu: isDesktopPlatform ? null : _moreButton(context),
      ),
    };
    if (layout == FileLayout.small || layout == FileLayout.list) return tile;
    return ContextMenuRegion<ImageAction>(items: _menu, onSelected: onAction, child: tile);
  }

  Widget _moreButton(BuildContext context) => PopupMenuButton<ImageAction>(
    tooltip: context.l10n.moreActions,
    icon: Icon(Icons.more_horiz, size: 18, color: context.mam.fgMuted),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(minimumSize: const Size(32, 32), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
    onSelected: onAction,
    itemBuilder: _menu,
  );

  Widget _withError(BuildContext context, Widget child) {
    final raw = error ?? image.lastError;
    return raw != null && analysisState == AnalysisState.failed
        ? Tooltip(message: analysisErrorText(context, raw), child: child)
        : child;
  }

  /// What the analysis is doing or found, for the card's facts line (null: not analysed).
  ({String? text, AssetTone tone, Color? color}) _summary(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    const script = AnnotationPalette.scene;
    return switch (analysisState) {
      AnalysisState.analyzing => (
        text: l10n.statusImageAnalyzing(formatPercent(analysisProgress?.fraction ?? 0)),
        tone: AssetTone.cued,
        color: script,
      ),
      AnalysisState.queued => (text: l10n.statusImageQueued, tone: AssetTone.cued, color: script),
      AnalysisState.analyzed => (
        text: image.objectCount > 0 ? l10n.statusObjects(image.objectCount) : l10n.statusDescribed,
        tone: AssetTone.ready,
        color: script,
      ),
      AnalysisState.failed => (text: l10n.statusAnalysisFailed, tone: AssetTone.danger, color: c.danger),
      AnalysisState.notAnalyzed => (text: null, tone: AssetTone.neutral, color: null),
    };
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
  const _ImagePoster({required this.path, required this.original, this.fit = BoxFit.cover});
  final String? path;
  final BoxFit fit;

  /// Shown (decoded small) until the poster exists.
  final String original;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final placeholder = Container(
      color: c.mediaBg,
      alignment: Alignment.center,
      child: Icon(LucideIcons.image, color: c.fgFaint.withValues(alpha: 0.6), size: 28),
    );
    var p = path;
    if (p == null || !File(p).existsSync()) p = original;
    if (!File(p).existsSync()) return placeholder;
    return ColoredBox(
      color: c.mediaBg,
      child: Image.file(File(p), fit: fit, cacheWidth: 640, errorBuilder: (_, _, _) => placeholder),
    );
  }
}
