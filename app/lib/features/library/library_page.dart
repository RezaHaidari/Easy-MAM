import 'dart:async';

import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/layout/breakpoints.dart';
import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../platform/background_work.dart';
import '../../shared/widgets/context_menu.dart';
import '../../shared/widgets/notice_banner.dart';
import '../../shared/widgets/page_header.dart';
import '../models/models_controller.dart';
import '../setup/setup_controller.dart';
import '../setup/setup_page.dart';
import '../script/widgets/script_panel.dart' show depthLabel;
import '../settings/settings_controller.dart';
import '../../domain/entities/video_item.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/library_source.dart';
import '../settings/widgets/source_settings.dart';
import 'folder_tree.dart';
import 'library_controller.dart';
import 'sources_controller.dart';
import 'widgets/folder_view.dart';
import 'media_import.dart';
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

  Future<void> _import() async {
    final paths = await pickMedia(context);
    if (paths.isEmpty || !mounted) return;
    await importMedia(context, ref.read(libraryProvider.notifier), paths);
  }

  /// Right-click on empty space in the library.
  List<PopupMenuEntry<_LibraryAction>> _backgroundMenu(BuildContext context) {
    final l10n = context.l10n;
    final controller = ref.read(libraryProvider.notifier);
    final pending = ref.read(libraryProvider).videos.where((v) => _needsAnalysis(controller.analysisStateOf(v))).length;
    return [
      PopupMenuItem(value: _LibraryAction.import, child: Text(l10n.importMediaMenu)),
      if (pending > 0) PopupMenuItem(value: _LibraryAction.analyzePending, child: Text(l10n.analyzePending(pending))),
    ];
  }

  static bool _needsAnalysis(AnalysisState s) => s == AnalysisState.notAnalyzed || s == AnalysisState.failed;

  void _onBackgroundAction(_LibraryAction action) {
    switch (action) {
      case _LibraryAction.import:
        unawaited(_import());
      case _LibraryAction.analyzePending:
        final controller = ref.read(libraryProvider.notifier);
        for (final v in ref.read(libraryProvider).videos) {
          if (_needsAnalysis(controller.analysisStateOf(v))) {
            unawaited(controller.analyze(v.id));
          }
        }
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

    final background = ref.watch(backgroundWorkProvider);
    final banners = <Widget>[
      if (background.pausedForHeat)
        NoticeBanner(tone: NoticeTone.warning, icon: Icons.thermostat_rounded, message: l10n.pausedForHeat),
      if (!engine.isAvailable)
        NoticeBanner(tone: NoticeTone.error, message: l10n.engineUnavailable(engine.unavailableReason ?? '')),
      // (While the first-run setup downloads, its progress chip says so.)
      if (engine.isAvailable && engine.requiresFrameEncoder && encoder == null && !ref.watch(setupProvider).active)
        NoticeBanner(
          tone: NoticeTone.warning,
          icon: Icons.memory_rounded,
          message: l10n.noEncoderBanner,
          action: FilledButton.tonal(
            onPressed: () => openModelSetup(context, ref),
            child: Text(settings.developerMode ? l10n.openModels : l10n.setupShowProgress),
          ),
        ),
    ];

    return ContextMenuRegion<_LibraryAction>(
      items: _backgroundMenu,
      onSelected: _onBackgroundAction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: l10n.navLibrary,
            subtitle: all.isEmpty
                ? l10n.librarySubtitleEmpty
                : [
                    if (videoCount > 0) l10n.videoCount(videoCount),
                    if (imageCount > 0) l10n.imageCount(imageCount),
                  ].join(' · '),
            actions: [
              const SetupProgressChip(),
              if (all.isNotEmpty)
                _ViewToggle(
                  view: settings.libraryView,
                  onChanged: (v) {
                    setState(() => _folderId = null);
                    unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(libraryView: v)));
                  },
                ),
              _DepthMenu(
                depth: settings.defaultDepth,
                onChanged: (d) =>
                    unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(defaultDepth: d))),
              ),
              if (all.isNotEmpty)
                Tooltip(
                  message: l10n.importTooltip,
                  child: FilledButton.icon(
                    onPressed: () => unawaited(_import()),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(l10n.addMedia),
                  ),
                ),
            ],
          ),
          for (final b in banners)
            Padding(padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.md), child: b),
          if (videoCount > 0 && imageCount > 0)
            Padding(
              padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.md),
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
                    onBrowse: () => unawaited(_import()),
                  )
                : settings.libraryView == LibraryView.folders
                ? _folders(items, state, controller)
                : _grid(items: items, state: state, controller: controller),
          ),
        ],
      ),
    );
  }

  /// Folder currently open in the folders view (null: the top).
  String? _folderId;

  Widget _folders(List<VideoItem> items, LibraryState state, LibraryController controller) {
    final l10n = context.l10n;
    final tree = buildFolderTree(
      items,
      ref.watch(sourcesProvider).sources,
      photosName: l10n.sourcePhotosName,
      everythingName: l10n.sourceEverythingName,
    );
    final current = _folderId == null ? tree : tree.find(_folderId!) ?? tree;
    void open(String? id) => setState(() => _folderId = id);
    return PopScope(
      // Back goes up a folder first.
      canPop: current == tree,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) open(tree.pathTo(current.id).reversed.skip(1).firstOrNull?.id.nullIfEmpty);
      },
      child: _grid(
        header: current == tree
            ? null
            : Padding(
                padding: EdgeInsets.fromLTRB(context.gutter - Gap.sm, 0, context.gutter, Gap.sm),
                child: FolderBreadcrumbs(path: tree.pathTo(current.id), onOpen: open),
              ),
        folders: current.children,
        onFolder: (f, action) => switch (action) {
          FolderAction.open => open(f.id),
          FolderAction.analyzeAll => () {
            for (final v in f.allItems) {
              if (_needsAnalysis(controller.analysisStateOf(v))) unawaited(controller.analyze(v.id));
            }
          }(),
          FolderAction.stopWatching => unawaited(() async {
            final source = f.source!;
            final name = source.kind == SourceKind.photos ? l10n.sourcePhotosName : f.name;
            if (await SourceSettings.confirmStop(context, ref, source, name)) {
              await ref.read(sourcesProvider.notifier).remove(source.id);
              if (mounted) open(null);
            }
          }()),
        },
        items: current.items,
        state: state,
        controller: controller,
      ),
    );
  }

  /// Folders (folders view) then items, in cards of the same width.
  Widget _grid({
    Widget? header,
    List<FolderNode> folders = const [],
    void Function(FolderNode folder, FolderAction action)? onFolder,
    required List<VideoItem> items,
    required LibraryState state,
    required LibraryController controller,
  }) => LayoutBuilder(
    builder: (context, c) {
      // Phones: two smaller cards per row; wider screens: cards of about 300 pt.
      final compact = WindowSize.of(context).isCompact;
      final pad = context.gutter, spacing = compact ? Gap.md : Gap.lg, infoHeight = 78.0;
      final minTile = compact ? 150.0 : 300.0;
      final columns = ((c.maxWidth - 2 * pad + spacing) / (minTile + spacing)).floor().clamp(1, 8);
      final tileWidth = (c.maxWidth - 2 * pad - (columns - 1) * spacing) / columns;
      SliverGridDelegate delegate(double info) => SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: spacing,
        crossAxisSpacing: spacing,
        mainAxisExtent: tileWidth * 9 / 16 + info,
      );
      return CustomScrollView(
        slivers: [
          if (header != null) SliverToBoxAdapter(child: header),
          if (folders.isNotEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, Gap.xs, pad, items.isEmpty ? pad : spacing),
              sliver: SliverGrid.builder(
                gridDelegate: delegate(64),
                itemCount: folders.length,
                itemBuilder: (context, i) => FolderTile(
                  key: ValueKey(folders[i].id),
                  folder: folders[i],
                  onOpen: () => onFolder?.call(folders[i], FolderAction.open),
                  onAction: (a) => onFolder?.call(folders[i], a),
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, folders.isEmpty ? Gap.xs : 0, pad, pad),
            sliver: SliverGrid.builder(
              gridDelegate: delegate(infoHeight),
              itemCount: items.length,
              itemBuilder: (context, i) => _tile(items[i], state, controller),
            ),
          ),
        ],
      );
    },
  );

  Widget _tile(VideoItem v, LibraryState state, LibraryController controller) {
    if (v.isImage) return _imageCard(v, state, controller);
    return VideoCard(
      key: ValueKey(v.id),
      video: v,
      state: controller.indexStateOf(v),
      progress: state.progress[v.id],
      error: state.failed[v.id],
      analysisState: controller.analysisStateOf(v),
      analysisProgress: state.analysis[v.id],
      onOpen: () => unawaited(context.push('/video/${v.id}')),
      onAction: (action) => switch (action) {
        VideoAction.open => unawaited(context.push('/video/${v.id}')),
        VideoAction.reveal => unawaited(revealOrShare(context, v)),
        VideoAction.indexNow => unawaited(controller.index(v.id)),
        VideoAction.reindex => unawaited(controller.index(v.id, force: true)),
        VideoAction.cancel => controller.cancelIndex(v.id),
        VideoAction.analyzeQuick => unawaited(controller.analyze(v.id, depth: AnalysisDepth.quick)),
        VideoAction.analyzeStandard => unawaited(controller.analyze(v.id, depth: AnalysisDepth.standard)),
        VideoAction.analyzeDeep => unawaited(controller.analyze(v.id, depth: AnalysisDepth.deep)),
        VideoAction.cancelAnalysis => controller.cancelAnalysis(v.id),
        VideoAction.rebuildProxy => unawaited(controller.rebuildProxy(v.id)),
        VideoAction.deleteProxy => unawaited(controller.deleteProxy(v.id)),
        VideoAction.viewActivity => context.go(Uri(path: '/activity', queryParameters: {'video': v.path}).toString()),
        VideoAction.remove => unawaited(controller.removeByUser(v.id)),
      },
    );
  }

  Widget _imageCard(VideoItem v, LibraryState state, LibraryController controller) => ImageCard(
    key: ValueKey(v.id),
    image: v,
    analysisState: controller.analysisStateOf(v),
    analysisProgress: state.analysis[v.id],
    error: state.analysisFailed[v.id],
    onOpen: () => unawaited(context.push('/image/${v.id}')),
    onAction: (action) => switch (action) {
      ImageAction.open => unawaited(context.push('/image/${v.id}')),
      ImageAction.reveal => unawaited(revealOrShare(context, v)),
      ImageAction.analyzeQuick => unawaited(controller.analyze(v.id, depth: AnalysisDepth.quick)),
      ImageAction.analyzeStandard => unawaited(controller.analyze(v.id, depth: AnalysisDepth.standard)),
      ImageAction.analyzeDeep => unawaited(controller.analyze(v.id, depth: AnalysisDepth.deep)),
      ImageAction.cancelAnalysis => controller.cancelAnalysis(v.id),
      ImageAction.viewActivity => context.go(Uri(path: '/activity', queryParameters: {'video': v.path}).toString()),
      ImageAction.remove => unawaited(controller.removeByUser(v.id)),
    },
  );
}

enum _LibraryAction { import, analyzePending }

/// Every item in one grid, or by the folders they are in.
class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.view, required this.onChanged});
  final LibraryView view;
  final ValueChanged<LibraryView> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Icons only unless there is plenty of room (the header also holds depth and Add).
    final compact = WindowSize.of(context) != WindowSize.expanded;
    return SegmentedButton<LibraryView>(
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: [
        ButtonSegment(
          value: LibraryView.all,
          icon: const Icon(Icons.grid_view_rounded, size: 18),
          label: compact ? null : Text(l10n.viewAll),
          tooltip: l10n.viewAllTooltip,
        ),
        ButtonSegment(
          value: LibraryView.folders,
          icon: const Icon(Icons.folder_outlined, size: 18),
          label: compact ? null : Text(l10n.viewFolders),
          tooltip: l10n.viewFoldersTooltip,
        ),
      ],
      selected: {view},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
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
      // Phones: the icon only, so the header's controls fit one row.
      child: IgnorePointer(
        child: WindowSize.of(context).isCompact
            ? IconButton.outlined(onPressed: () {}, icon: const Icon(Icons.auto_awesome_rounded, size: 20))
            : OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(l10n.importDepth(depthLabel(context, depth))),
              ),
      ),
    );
  }
}
