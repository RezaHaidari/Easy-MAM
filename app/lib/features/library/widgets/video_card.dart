import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/video_item.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/context_menu.dart';
import '../../../shared/widgets/pill.dart';
import '../library_controller.dart';
import '../media_import.dart';

enum VideoAction {
  open,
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
    this.analysisState = AnalysisState.notAnalyzed,
    this.analysisProgress,
  });

  final VideoItem video;
  final IndexState state;
  final IndexProgress? progress;
  final String? error;
  final VoidCallback onOpen;
  final void Function(VideoAction) onAction;
  final AnalysisState analysisState;
  final IndexProgress? analysisProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
                  if (video.hasProxy)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Tooltip(
                        message: context.l10n.proxyBadgeTooltip,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            'PROXY ${video.proxyHeight}p',
                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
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

  /// The "…" button and the right-click menu.
  List<PopupMenuEntry<VideoAction>> _menu(BuildContext context) => [
    PopupMenuItem(value: VideoAction.open, child: Text(context.l10n.openItem)),
    PopupMenuItem(value: VideoAction.reveal, child: Text(revealLabel(context))),
    const PopupMenuDivider(),
    if (state == IndexState.indexing || state == IndexState.queued)
      PopupMenuItem(value: VideoAction.cancel, child: Text(context.l10n.cancelIndexing))
    else if (state == IndexState.ready)
      PopupMenuItem(value: VideoAction.reindex, child: Text(context.l10n.reindex))
    else if (state != IndexState.waitingForModel)
      PopupMenuItem(value: VideoAction.indexNow, child: Text(context.l10n.indexNow)),
    const PopupMenuDivider(),
    if (analysisState == AnalysisState.analyzing || analysisState == AnalysisState.queued)
      PopupMenuItem(value: VideoAction.cancelAnalysis, child: Text(context.l10n.cancelAnalysis))
    else if (state != IndexState.waitingForModel) ...[
      PopupMenuItem(value: VideoAction.analyzeQuick, child: Text(context.l10n.analyzeWith(context.l10n.depthQuick))),
      PopupMenuItem(
        value: VideoAction.analyzeStandard,
        child: Text(context.l10n.analyzeWith(context.l10n.depthStandard)),
      ),
      PopupMenuItem(value: VideoAction.analyzeDeep, child: Text(context.l10n.analyzeWith(context.l10n.depthDeep))),
    ],
    if (state == IndexState.ready || video.hasProxy) ...[
      const PopupMenuDivider(),
      if (state == IndexState.ready)
        PopupMenuItem(value: VideoAction.rebuildProxy, child: Text(context.l10n.rebuildProxy)),
      if (video.hasProxy) PopupMenuItem(value: VideoAction.deleteProxy, child: Text(context.l10n.deleteProxy)),
    ],
    const PopupMenuDivider(),
    PopupMenuItem(value: VideoAction.viewActivity, child: Text(context.l10n.activityViewForVideo)),
    PopupMenuItem(value: VideoAction.remove, child: Text(context.l10n.removeFromLibrary)),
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
    const green = Color(0xFF10B981);
    const amber = Color(0xFFD97706);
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
