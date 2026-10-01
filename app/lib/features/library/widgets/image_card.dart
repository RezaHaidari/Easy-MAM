import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/video_item.dart';
import '../../../shared/widgets/context_menu.dart';
import '../../../shared/widgets/pill.dart';
import '../analysis_error.dart';
import '../library_controller.dart';
import '../media_import.dart';

enum ImageAction { open, reveal, analyzeQuick, analyzeStandard, analyzeDeep, cancelAnalysis, viewActivity, remove }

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
  });

  final VideoItem image;
  final AnalysisState analysisState;
  final IndexProgress? analysisProgress;
  final String? error;
  final VoidCallback onOpen;
  final void Function(ImageAction) onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final running = _running;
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
                  if (running)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: analysisState == AnalysisState.queued ? null : analysisProgress?.fraction,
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

  bool get _running => analysisState == AnalysisState.analyzing || analysisState == AnalysisState.queued;

  /// The "…" button and the right-click menu.
  List<PopupMenuEntry<ImageAction>> _menu(BuildContext context) {
    final l10n = context.l10n;
    final running = _running;
    return [
      PopupMenuItem(value: ImageAction.open, child: Text(l10n.openItem)),
      PopupMenuItem(value: ImageAction.reveal, child: Text(revealLabel(context))),
      const PopupMenuDivider(),
      if (running)
        PopupMenuItem(value: ImageAction.cancelAnalysis, child: Text(l10n.cancelAnalysis))
      else ...[
        PopupMenuItem(value: ImageAction.analyzeQuick, child: Text(l10n.analyzeImageWith(l10n.depthQuick))),
        PopupMenuItem(value: ImageAction.analyzeStandard, child: Text(l10n.analyzeImageWith(l10n.depthStandard))),
        PopupMenuItem(value: ImageAction.analyzeDeep, child: Text(l10n.analyzeImageWith(l10n.depthDeep))),
      ],
      const PopupMenuDivider(),
      PopupMenuItem(value: ImageAction.viewActivity, child: Text(l10n.activityViewForVideo)),
      PopupMenuItem(value: ImageAction.remove, child: Text(l10n.removeFromLibrary)),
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
