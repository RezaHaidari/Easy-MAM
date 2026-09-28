import 'dart:async';
import 'dart:io';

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
import '../../domain/entities/video_item.dart';
import 'library_controller.dart';
import 'widgets/drop_zone.dart';
import 'widgets/image_card.dart';
import 'widgets/video_card.dart';

/// Which items the library grid shows.
enum MediaFilter { all, videos, images }

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  var _filter = MediaFilter.all;

  Future<void> _browse({required bool images}) async {
    final l10n = context.l10n;
    final files = await openFiles(
      acceptedTypeGroups: [
        images
            ? XTypeGroup(label: l10n.imagesTypeGroup, extensions: imageExtensions.toList())
            : XTypeGroup(label: l10n.videosTypeGroup, extensions: videoExtensions.toList()),
      ],
    );
    if (files.isEmpty || !mounted) return;
    await _add(files.map((f) => f.path).toList());
  }

  Future<void> _browseFolder() async {
    final dir = await getDirectoryPath(confirmButtonText: context.l10n.addFolderButton);
    if (dir == null || !mounted) return;
    await _add([dir]);
  }

  /// Files and folders (dropped or chosen): folders are searched for videos and images.
  Future<void> _add(List<String> dropped) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final paths = <String>[];
    var folders = 0;
    for (final path in dropped) {
      if (await FileSystemEntity.isDirectory(path)) {
        folders++;
        paths.addAll(await LibraryController.mediaInFolder(path));
      } else {
        paths.add(path);
      }
    }
    if (!mounted) return;
    if (paths.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(folders > 0 ? l10n.folderHasNoMedia : l10n.someFilesSkipped(dropped.length))),
      );
      return;
    }
    // Large imports: a notice that counts up while posters are made.
    final progress = ValueNotifier<(int, int)>((0, paths.length));
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? notice;
    if (paths.length > 20) {
      notice = messenger.showSnackBar(
        SnackBar(
          duration: const Duration(days: 1),
          content: ValueListenableBuilder<(int, int)>(
            valueListenable: progress,
            builder: (context, v, _) => Row(
              children: [
                Expanded(child: Text(l10n.addingItems(v.$1, v.$2))),
                SizedBox(width: 120, child: LinearProgressIndicator(value: v.$2 == 0 ? null : v.$1 / v.$2)),
              ],
            ),
          ),
        ),
      );
    }
    final added = await ref
        .read(libraryProvider.notifier)
        .addFiles(paths, onProgress: (d, t) => progress.value = (d, t));
    notice?.close();
    progress.dispose();
    if (!mounted) return;
    if (added < paths.length) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.someFilesSkipped(paths.length - added))));
    } else if (paths.length > 20) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.addedItems(added))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final engine = ref.watch(analysisEngineProvider);
    final encoder = ref.watch(activeModelProvider(ModelRole.frameEncoder));
    final all = state.videos;
    final settings = ref.watch(settingsProvider);
    final imageCount = all.where((v) => v.isImage).length;
    final videoCount = all.length - imageCount;
    final items = switch (_filter) {
      MediaFilter.all => all,
      MediaFilter.videos => all.where((v) => !v.isImage).toList(),
      MediaFilter.images => all.where((v) => v.isImage).toList(),
    };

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
      onFiles: (paths) => unawaited(_add(paths)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: l10n.navLibrary,
            subtitle: all.isEmpty ? l10n.librarySubtitleEmpty : l10n.librarySubtitleMixed(videoCount, imageCount),
            actions: [
              _DepthMenu(
                depth: settings.defaultDepth,
                onChanged: (d) =>
                    unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(defaultDepth: d))),
              ),
              if (all.isNotEmpty)
                _AddMenu(
                  onVideos: () => unawaited(_browse(images: false)),
                  onImages: () => unawaited(_browse(images: true)),
                  onFolder: () => unawaited(_browseFolder()),
                ),
            ],
          ),
          for (final b in banners) Padding(padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.md), child: b),
          if (videoCount > 0 && imageCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.md),
              child: Wrap(
                spacing: Gap.sm,
                children: [
                  for (final (f, label) in [
                    (MediaFilter.all, l10n.filterAllMedia(all.length)),
                    (MediaFilter.videos, l10n.filterVideos(videoCount)),
                    (MediaFilter.images, l10n.filterImages(imageCount)),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _filter == f,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                ],
              ),
            ),
          Expanded(
            child: all.isEmpty
                ? EmptyLibrary(
                    title: l10n.emptyLibraryTitle,
                    subtitle: l10n.emptyLibrarySubtitleMedia,
                    button: l10n.addMedia,
                    onBrowse: () => unawaited(_browse(images: false)),
                    secondary: TextButton.icon(
                      onPressed: () => unawaited(_browseFolder()),
                      icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                      label: Text(l10n.addFolder),
                    ),
                    tertiary: TextButton.icon(
                      onPressed: () => unawaited(_browse(images: true)),
                      icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                      label: Text(l10n.addImages),
                    ),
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
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          final v = items[i];
                          if (v.isImage) return _imageCard(v, state, controller);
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

  Widget _imageCard(VideoItem v, LibraryState state, LibraryController controller) => ImageCard(
    key: ValueKey(v.id),
    image: v,
    analysisState: controller.analysisStateOf(v),
    analysisProgress: state.analysis[v.id],
    error: state.analysisFailed[v.id],
    onOpen: () => context.go('/image/${v.id}'),
    onAction: (action) => switch (action) {
      ImageAction.analyzeQuick => unawaited(controller.analyze(v.id, depth: AnalysisDepth.quick)),
      ImageAction.analyzeStandard => unawaited(controller.analyze(v.id, depth: AnalysisDepth.standard)),
      ImageAction.analyzeDeep => unawaited(controller.analyze(v.id, depth: AnalysisDepth.deep)),
      ImageAction.cancelAnalysis => controller.cancelAnalysis(v.id),
      ImageAction.viewActivity => context.go(Uri(path: '/activity', queryParameters: {'video': v.path}).toString()),
      ImageAction.remove => unawaited(controller.remove(v.id)),
    },
  );
}

/// Add videos, images, or a whole folder.
class _AddMenu extends StatelessWidget {
  const _AddMenu({required this.onVideos, required this.onImages, required this.onFolder});
  final VoidCallback onVideos;
  final VoidCallback onImages;
  final VoidCallback onFolder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.movie_outlined, size: 18),
          onPressed: onVideos,
          child: Text(l10n.addVideos),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
          onPressed: onImages,
          child: Text(l10n.addImages),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.create_new_folder_outlined, size: 18),
          onPressed: onFolder,
          child: Text(l10n.addFolder),
        ),
      ],
      builder: (context, menu, _) => FilledButton.icon(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.add, size: 18),
        label: Text(l10n.addMedia),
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
