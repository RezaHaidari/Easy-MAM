import 'dart:async';
import 'dart:isolate';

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
import '../../shared/widgets/file_layout.dart';
import '../../shared/widgets/notice_banner.dart';
import '../../shared/widgets/page_header.dart';
import '../models/models_controller.dart';
import '../setup/setup_controller.dart';
import '../setup/setup_page.dart';
import '../script/widgets/script_panel.dart' show depthLabel;
import '../settings/settings_controller.dart';
import '../../data/db/item_store.dart';
import '../../domain/entities/video_item.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/library_source.dart';
import '../cloud/cloud_actions.dart';
import '../cloud/widgets/cloud_widgets.dart' show UploadProgressChip;
import '../settings/widgets/source_settings.dart';
import 'folder_tree.dart';
import 'library_controller.dart';
import 'sources_controller.dart';
import 'widgets/folder_view.dart';
import 'media_import.dart';
import 'widgets/drop_zone.dart';
import 'widgets/image_card.dart';
import 'widgets/video_card.dart';
import '../../shared/widgets/native_menu.dart';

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
    final pending = ref.read(libraryProvider.notifier).notAnalyzedCount();
    return [
      NativeMenuItem(value: _LibraryAction.import, icon: Icons.add_rounded, label: l10n.importMediaMenu),
      if (pending > 0)
        NativeMenuItem(
          value: _LibraryAction.analyzePending,
          icon: Icons.auto_awesome_outlined,
          label: l10n.analyzePending(pending),
        ),
    ];
  }

  void _onBackgroundAction(_LibraryAction action) {
    switch (action) {
      case _LibraryAction.import:
        unawaited(_import());
      case _LibraryAction.analyzePending:
        ref.read(libraryProvider.notifier).queueWhere('1');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Counts and which items there are; each tile follows its own item (see _ItemTile), so
    // the page itself does not rebuild for every step of every analysis.
    final (total, videoCount, imageCount, layout) = ref.watch(
      libraryProvider.select((s) => (s.total, s.videoCount, s.imageCount, s.layout)),
    );
    final counts = (total: total, videos: videoCount, images: imageCount, layout: layout);
    final store = ref.read(libraryProvider).store;
    final controller = ref.read(libraryProvider.notifier);
    final engine = ref.watch(analysisEngineProvider);
    final encoder = ref.watch(activeModelProvider(ModelRole.frameEncoder));
    final settings = ref.watch(settingsProvider);
    _layout = settings.libraryLayout;
    final kind = switch (_filter) {
      MediaFilter.all => KindFilter.all,
      MediaFilter.videos => KindFilter.videos,
      MediaFilter.images => KindFilter.images,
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
            subtitle: total == 0
                ? l10n.librarySubtitleEmpty
                : [
                    if (videoCount > 0) l10n.videoCount(videoCount),
                    if (imageCount > 0) l10n.imageCount(imageCount),
                  ].join(' · '),
            actions: [
              const SetupProgressChip(),
              const UploadProgressChip(),
              if (total > 0)
                FileLayoutSwitch(
                  layout: settings.libraryLayout,
                  onChanged: (l) =>
                      unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(libraryLayout: l))),
                ),
              if (total > 0)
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
              if (total > 0)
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
                    (MediaFilter.all, l10n.filterAllMedia(total)),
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
            child: total == 0
                ? EmptyLibrary(
                    title: l10n.emptyLibraryTitle,
                    subtitle: l10n.emptyLibrarySubtitleMedia,
                    button: l10n.addMedia,
                    onBrowse: () => unawaited(_import()),
                  )
                : settings.libraryView == LibraryView.folders
                ? _folders(kind, store, counts, controller)
                : _grid(
                    query: LibraryQuery(kind: kind),
                    store: store,
                    counts: counts,
                    controller: controller,
                  ),
          ),
        ],
      ),
    );
  }

  /// Large icons, small icons or a list (settings).
  var _layout = FileLayout.large;

  /// Folder currently open in the folders view (null: the top).
  String? _folderId;

  // The folder tree is rebuilt from per-folder counts at most every few seconds while
  // items keep coming (a scan adds thousands a second); for a large library on another
  // isolate, so grouping a million rows never holds up the UI.
  FolderNode? _tree;
  int _treeVersion = -1;
  DateTime _treeAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _treeRefresh;
  var _treeBuilding = false;

  @override
  void dispose() {
    _treeRefresh?.cancel();
    super.dispose();
  }

  FolderNode _folderTree(ItemStore store, int total) {
    final sources = ref.watch(sourcesProvider).sources;
    final version = store.version;
    final stale = _tree == null || _treeVersion != version;
    final now = DateTime.now();
    if (stale && !_treeBuilding && (_tree == null || now.difference(_treeAt) > const Duration(seconds: 3))) {
      final l10n = context.l10n;
      final (file, paths, photosName, everythingName) = (
        store.file,
        store.paths,
        l10n.sourcePhotosName,
        l10n.sourceEverythingName,
      );
      FolderNode build(ItemStore s) => buildFolderTree(
        dirs: s.dirStats(),
        albums: s.albumStats(),
        photos: s.photosStat(),
        sources: sources,
        resolve: s.paths.resolve,
        photosName: photosName,
        everythingName: everythingName,
      );
      _treeVersion = version;
      _treeAt = now;
      if (total < 50000) {
        _tree = build(store);
      } else {
        _treeBuilding = true;
        unawaited(
          Isolate.run(() {
            final own = ItemStore.open(file, paths);
            try {
              return build(own);
            } finally {
              own.close();
            }
          }).then((tree) {
            _treeBuilding = false;
            if (mounted) setState(() => _tree = tree);
          }, onError: (Object _) => _treeBuilding = false),
        );
      }
    } else if (stale) {
      _treeRefresh ??= Timer(const Duration(seconds: 3), () {
        _treeRefresh = null;
        if (mounted) setState(() {});
      });
    }
    return _tree ?? FolderNode(id: '', name: '', kind: FolderKind.root);
  }

  /// The SQL condition for every item in [f] and its subfolders.
  static (String, List<Object?>) _folderCondition(FolderNode f, ItemStore store) => switch (f.kind) {
    FolderKind.photos => (photosCondition, const []),
    FolderKind.album => ('id IN (SELECT id FROM item_albums WHERE album = ?)', [f.name]),
    _ => () {
      final stored = store.paths.toStored(f.path!);
      return underPath('dir', stored);
    }(),
  };

  Widget _folders(KindFilter kind, ItemStore store, _Counts counts, LibraryController controller) {
    final l10n = context.l10n;
    final tree = _folderTree(store, counts.total);
    final current = _folderId == null ? tree : tree.find(_folderId!) ?? tree;
    void open(String? id) => setState(() => _folderId = id);
    final query = current.query;
    return PopScope(
      // Back goes up a folder first.
      canPop: current == tree,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) open(current.parent?.id.nullIfEmpty);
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
            final (condition, args) = _folderCondition(f, store);
            controller.queueWhere(condition, args);
          }(),
          FolderAction.uploadToCloud => () {
            final (condition, args) = _folderCondition(f, store);
            final items = [for (final id in store.idsWhere(condition, args)) ?store.get(id)];
            unawaited(uploadItemsToCloud(context, ref, items, choose: true));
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
        query: query == null
            ? null
            : LibraryQuery(kind: kind, dir: query.dir, album: query.album, photos: query.photos),
        store: store,
        counts: counts,
        controller: controller,
      ),
    );
  }

  /// Folders (folders view) then the items of [query], in cards of the same width. Items
  /// are read a page at a time as they scroll into view, so a million cost as little as
  /// a hundred.
  Widget _grid({
    Widget? header,
    List<FolderNode> folders = const [],
    void Function(FolderNode folder, FolderAction action)? onFolder,
    required LibraryQuery? query,
    required ItemStore store,
    required _Counts counts,
    required LibraryController controller,
  }) => LayoutBuilder(
    builder: (context, c) {
      // Large icons: two cards per row on phones, cards of about 300 pt on wider screens;
      // small icons: many more; a list: one row each.
      final compact = WindowSize.of(context).isCompact;
      final pad = context.gutter;
      final files = FileGridMetrics(_layout, c.maxWidth - 2 * pad, compact: compact);
      final folderGrid = _layout == FileLayout.large
          ? FileGridMetrics(_layout, c.maxWidth - 2 * pad, compact: compact, largeInfo: 64)
          : files;
      final spacing = files.spacing;
      // The whole library by kind: the counts the state already has (no query per rebuild).
      final known = query == null || query.dir != null || query.album != null || query.photos
          ? null
          : switch (query.kind) {
              KindFilter.all => counts.total,
              KindFilter.videos => counts.videos,
              KindFilter.images => counts.images,
            };
      final pages = query == null ? null : _pagesFor(store, query, counts.layout, known);
      final count = pages?.count ?? 0;
      return CustomScrollView(
        slivers: [
          if (header != null) SliverToBoxAdapter(child: header),
          if (folders.isNotEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, Gap.xs, pad, count == 0 ? pad : spacing),
              sliver: SliverGrid.builder(
                gridDelegate: folderGrid.delegate,
                itemCount: folders.length,
                itemBuilder: (context, i) => FolderTile(
                  key: ValueKey(folders[i].id),
                  layout: _layout,
                  folder: folders[i],
                  onOpen: () => onFolder?.call(folders[i], FolderAction.open),
                  onAction: (a) => onFolder?.call(folders[i], a),
                ),
              ),
            ),
          if (pages != null)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, folders.isEmpty ? Gap.xs : 0, pad, pad),
              sliver: SliverGrid.builder(
                gridDelegate: files.delegate,
                itemCount: count,
                itemBuilder: (context, i) {
                  final id = pages.idAt(i);
                  if (id == null) return const SizedBox.shrink();
                  return _ItemTile(
                    key: ValueKey(id),
                    id: id,
                    builder: (v, state) {
                      if (v.posterPath == null) controller.wantPoster(v.id);
                      return _tile(v, state, controller);
                    },
                  );
                },
              ),
            ),
        ],
      );
    },
  );

  /// Kept while the same items are shown (an item's own changes do not move any).
  _Pages? _pages;

  _Pages _pagesFor(ItemStore store, LibraryQuery query, int layout, int? count) {
    final cached = _pages;
    if (cached != null && cached.query == query && cached.layout == layout && cached.store == store) return cached;
    return _pages = _Pages(store, query, layout, count: count);
  }

  Widget _tile(VideoItem v, LibraryState state, LibraryController controller) {
    if (v.isImage) return _imageCard(v, state, controller);
    return VideoCard(
      key: ValueKey(v.id),
      video: v,
      layout: _layout,
      inCloud: isInCloud(ref, v),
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
        VideoAction.openWith => unawaited(openWithDefaultApp(ref, v)),
        VideoAction.copyPath => unawaited(copyText(context, v.path)),
        VideoAction.uploadToCloud => unawaited(uploadItemsToCloud(context, ref, [v], choose: true)),
        VideoAction.showInCloud => showItemInCloud(context, ref, v),
      },
    );
  }

  Widget _imageCard(VideoItem v, LibraryState state, LibraryController controller) => ImageCard(
    key: ValueKey(v.id),
    image: v,
    layout: _layout,
    inCloud: isInCloud(ref, v),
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
      ImageAction.openWith => unawaited(openWithDefaultApp(ref, v)),
      ImageAction.copyPath => unawaited(copyText(context, v.path)),
      ImageAction.uploadToCloud => unawaited(uploadItemsToCloud(context, ref, [v], choose: true)),
      ImageAction.showInCloud => showItemInCloud(context, ref, v),
    },
  );
}

enum _LibraryAction { import, analyzePending }

typedef _Counts = ({int total, int videos, int images, int layout});

/// Which items a query shows, read 120 ids at a time as the grid asks for them (the
/// items themselves come from the store's cache).
class _Pages {
  _Pages(this.store, this.query, this.layout, {int? count}) : count = count ?? store.count(query);

  final ItemStore store;
  final LibraryQuery query;
  final int layout;
  final int count;
  final _pages = <int, List<String>>{};

  static const _size = 120;

  String? idAt(int i) {
    final page = _pages[i ~/ _size] ??= store.ids(query, offset: (i ~/ _size) * _size, limit: _size);
    final j = i % _size;
    return j < page.length ? page[j] : null;
  }
}

/// One library item, rebuilt when it or its progress changes, not for others'.
class _ItemTile extends ConsumerWidget {
  const _ItemTile({super.key, required this.id, required this.builder});

  final String id;
  final Widget Function(VideoItem item, LibraryState state) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(
      libraryProvider.select(
        (s) => (s.store.versionOf(id), s.progress[id], s.failed[id], s.analysis[id], s.analysisFailed[id]),
      ),
    );
    final state = ref.read(libraryProvider);
    final item = state.store.get(id);
    return item == null ? const SizedBox.shrink() : builder(item, state);
  }
}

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
          NativeMenuItem(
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
