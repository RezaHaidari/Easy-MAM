import 'dart:async';

import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../shared/widgets/notice_banner.dart';
import '../../shared/widgets/page_header.dart';
import '../models/models_controller.dart';
import '../script/widgets/script_panel.dart' show depthLabel;
import '../settings/settings_controller.dart';
import 'library_controller.dart';
import 'widgets/drop_zone.dart';
import 'widgets/video_card.dart';

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  Future<void> _browse(BuildContext context, WidgetRef ref) async {
    final files = await openFiles(
      acceptedTypeGroups: [XTypeGroup(label: context.l10n.videosTypeGroup, extensions: videoExtensions.toList())],
    );
    if (files.isEmpty || !context.mounted) return;
    await _add(context, ref, files.map((f) => f.path).toList());
  }

  Future<void> _add(BuildContext context, WidgetRef ref, List<String> paths) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final added = await ref.read(libraryProvider.notifier).addFiles(paths);
    if (added < paths.length) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.someFilesSkipped(paths.length - added))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final engine = ref.watch(analysisEngineProvider);
    final encoder = ref.watch(activeModelProvider(ModelRole.frameEncoder));
    final videos = state.videos;
    final settings = ref.watch(settingsProvider);

    final banners = <Widget>[
      if (!engine.isAvailable)
        NoticeBanner(tone: NoticeTone.error, message: l10n.engineUnavailable(engine.unavailableReason ?? '')),
      if (engine.isAvailable && engine.requiresFrameEncoder && encoder == null)
        NoticeBanner(
          tone: NoticeTone.warning,
          icon: Icons.memory_rounded,
          message: l10n.noEncoderBanner,
          action: FilledButton.tonal(onPressed: () => context.go('/models'), child: Text(l10n.openModels)),
        ),
    ];

    return VideoDropTarget(
      hint: l10n.dropHint,
      onFiles: (paths) => unawaited(_add(context, ref, paths)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: l10n.navLibrary,
            subtitle: videos.isEmpty ? l10n.librarySubtitleEmpty : l10n.librarySubtitle(videos.length),
            actions: [
              _DepthMenu(
                depth: settings.defaultDepth,
                onChanged: (d) =>
                    unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(defaultDepth: d))),
              ),
              if (videos.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => _browse(context, ref),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l10n.importVideos),
                ),
            ],
          ),
          for (final b in banners) Padding(padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.md), child: b),
          Expanded(
            child: videos.isEmpty
                ? EmptyLibrary(
                    title: l10n.emptyLibraryTitle,
                    subtitle: l10n.emptyLibrarySubtitle,
                    button: l10n.importVideos,
                    onBrowse: () => _browse(context, ref),
                  )
                : LayoutBuilder(
                    builder: (context, c) {
                      const pad = Gap.xl, spacing = Gap.lg, infoHeight = 78.0;
                      final columns = ((c.maxWidth - 2 * pad + spacing) / (300 + spacing)).floor().clamp(1, 8);
                      final tileWidth = (c.maxWidth - 2 * pad - (columns - 1) * spacing) / columns;
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(pad, Gap.xs, pad, pad),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: spacing,
                          crossAxisSpacing: spacing,
                          mainAxisExtent: tileWidth * 9 / 16 + infoHeight,
                        ),
                        itemCount: videos.length,
                        itemBuilder: (context, i) {
                          final v = videos[i];
                          return VideoCard(
                            key: ValueKey(v.id),
                            video: v,
                            state: controller.indexStateOf(v),
                            progress: state.progress[v.id],
                            error: state.failed[v.id],
                            analysisState: controller.analysisStateOf(v),
                            analysisProgress: state.analysis[v.id],
                            onOpen: () => context.go('/video/${v.id}'),
                            onAction: (action) => switch (action) {
                              VideoAction.indexNow => unawaited(controller.index(v.id)),
                              VideoAction.reindex => unawaited(controller.index(v.id, force: true)),
                              VideoAction.cancel => controller.cancelIndex(v.id),
                              VideoAction.analyzeQuick => unawaited(
                                controller.analyze(v.id, depth: AnalysisDepth.quick),
                              ),
                              VideoAction.analyzeStandard => unawaited(
                                controller.analyze(v.id, depth: AnalysisDepth.standard),
                              ),
                              VideoAction.analyzeDeep => unawaited(controller.analyze(v.id, depth: AnalysisDepth.deep)),
                              VideoAction.cancelAnalysis => controller.cancelAnalysis(v.id),
                              VideoAction.rebuildProxy => unawaited(controller.rebuildProxy(v.id)),
                              VideoAction.deleteProxy => unawaited(controller.deleteProxy(v.id)),
                              VideoAction.viewActivity => context.go(
                                Uri(path: '/activity', queryParameters: {'video': v.path}).toString(),
                              ),
                              VideoAction.remove => unawaited(controller.remove(v.id)),
                            },
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// How finely newly imported videos are described.
class _DepthMenu extends StatelessWidget {
  const _DepthMenu({required this.depth, required this.onChanged});
  final AnalysisDepth depth;
  final ValueChanged<AnalysisDepth> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopupMenuButton<AnalysisDepth>(
      tooltip: l10n.importDepthTooltip,
      initialValue: depth,
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final d in AnalysisDepth.values)
          PopupMenuItem(
            value: d,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(depthLabel(context, d)),
              subtitle: Text(switch (d) {
                AnalysisDepth.quick => l10n.depthQuickHint,
                AnalysisDepth.standard => l10n.depthStandardHint,
                AnalysisDepth.deep => l10n.depthDeepHint,
              }),
            ),
          ),
      ],
      child: IgnorePointer(
        child: OutlinedButton.icon(
          onPressed: () {},
          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
          label: Text(l10n.importDepth(depthLabel(context, depth))),
        ),
      ),
    );
  }
}
