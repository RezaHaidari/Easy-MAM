import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/layout/breakpoints.dart';
import '../../shared/layout/compact_panel.dart';
import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../platform/background_work.dart';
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
import '../../shared/layout/app_frame.dart';
import '../../shared/ui/results/asset_card.dart';
import '../../shared/ui/results/selection.dart';
import '../../shared/ui/results/selection_bar.dart';
import '../../shared/ui/ui.dart';
import 'widgets/item_preview.dart';

/// Which items the library grid shows.
enum MediaFilter { all, videos, images }

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key, this.collection});

  /// Favourites or recently opened instead of the whole library.
  final LibraryCollection? collection;

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  var _filter = MediaFilter.all;

  /// The order of the grid, kept while the app runs.
  static var _sort = LibrarySort.newest;

  /// The docked preview panel (⌘I), kept while the app runs.
  static var _preview = false;

  final _selection = SelectionController();
  final _registry = TileRegistry();
  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'library');

  /// The items shown now, and how many columns the grid has (for the arrow keys).
  _Pages? _shown;
  int _columns = 1;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_selectionChanged);
  }

  void _selectionChanged() {
    if (mounted) setState(() {});
  }

  bool get _desktop => isDesktopPlatform;

  /// Opens [v] (its page remembers it among the recently opened).
  void _open(VideoItem v) {
    unawaited(context.push(v.isImage ? '/local/image/${v.id}' : '/local/video/${v.id}'));
  }

  /// A click or tap on the item at [index]: selects on desktops (a double click opens),
  /// opens on touch screens unless the user is selecting.
  void _tap(VideoItem v, int index) {
    final pages = _shown;
    if (_desktop) {
      final twice = _selection.click(v.id, index, idAt: (i) => pages?.idAt(i));
      if (twice) _open(v);
      _focus.requestFocus();
    } else if (_selection.selecting) {
      _selection.toggle(v.id, index);
    } else {
      _open(v);
    }
  }

  List<VideoItem> get _selectedItems {
    final store = ref.read(libraryProvider).store;
    return [for (final id in _selection.ids) ?store.get(id)];
  }

  void _selectAll() {
    final pages = _shown;
    if (pages == null) return;
    final store = ref.read(libraryProvider).store;
    _selection.select(store.ids(pages.query, limit: pages.count));
  }

  void _quickLook() {
    final pages = _shown;
    if (pages == null || pages.count == 0) return;
    final store = ref.read(libraryProvider).store;
    final ids = _selection.count > 1
        ? _selection.ids.toList()
        : store.ids(pages.query, limit: math.min(pages.count, 5000));
    final start = _selection.count > 1 ? 0 : math.max(0, ids.indexOf(_selection.single ?? ids.first));
    unawaited(showQuickLook(context, ids: ids, start: start, load: store.get, onOpen: _open));
  }

  /// Moves the selection with the arrow keys (⇧ extends it).
  void _move(int delta) {
    final pages = _shown;
    if (pages == null || pages.count == 0) return;
    final from = _selection.anchor ?? -1;
    final to = (from + delta).clamp(0, pages.count - 1);
    final id = pages.idAt(to);
    if (id == null) return;
    _selection.click(id, to, idAt: pages.idAt, toggle: false, range: HardwareKeyboard.instance.isShiftPressed);
  }

  Future<void> _removeSelected() async {
    final items = _selectedItems;
    if (items.isEmpty) return;
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.removeItemsTitle(items.length),
      message: l10n.removeItemsBody,
      confirmLabel: l10n.removeFromLibrary,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final controller = ref.read(libraryProvider.notifier);
    for (final v in items) {
      await controller.removeByUser(v.id);
    }
    _selection.clear();
  }

  void _favorite(List<VideoItem> items, bool on) {
    ref.read(libraryProvider).store.setFavorite(items.map((v) => v.id), on);
    ref.read(libraryProvider.notifier).notifyItemChanged();
    setState(() {});
  }

  Future<void> _analyzeMenu(BuildContext button, List<VideoItem> items) async {
    final depth = await NativeMenu.showAt<AnalysisDepth>(
      button,
      entries: [for (final d in AnalysisDepth.values) NativeMenuItem(value: d, label: depthLabel(context, d))],
    );
    if (depth == null) return;
    final controller = ref.read(libraryProvider.notifier);
    for (final v in items) {
      unawaited(controller.analyze(v.id, depth: depth));
    }
  }

  List<SelectionAction> _selectionActions() {
    final l10n = context.l10n;
    final items = _selectedItems;
    final one = items.length == 1 ? items.single : null;
    final store = ref.read(libraryProvider).store;
    final allFavorite = items.isNotEmpty && items.every((v) => store.isFavorite(v.id));
    return [
      SelectionAction(
        icon: LucideIcons.eye,
        label: l10n.quickLook,
        onPressed: items.isEmpty ? null : (_) => _quickLook(),
      ),
      SelectionAction(
        icon: LucideIcons.sparkles,
        label: l10n.analyze,
        onPressed: items.isEmpty ? null : (b) => unawaited(_analyzeMenu(b, items)),
      ),
      SelectionAction(
        icon: LucideIcons.star,
        label: allFavorite ? l10n.removeFromFavorites : l10n.addToFavorites,
        onPressed: items.isEmpty ? null : (_) => _favorite(items, !allFavorite),
      ),
      SelectionAction(
        icon: LucideIcons.uploadCloud,
        label: l10n.cloudUploadToCloudChoose,
        onPressed: items.isEmpty ? null : (_) => unawaited(uploadItemsToCloud(context, ref, items, choose: true)),
      ),
      if (_desktop)
        SelectionAction(
          icon: LucideIcons.folderOpen,
          label: revealLabel(context),
          onPressed: one == null ? null : (_) => unawaited(revealOrShare(context, one)),
        ),
      SelectionAction(
        icon: LucideIcons.trash2,
        label: l10n.removeFromLibrary,
        danger: true,
        onPressed: items.isEmpty ? null : (_) => unawaited(_removeSelected()),
      ),
    ];
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts() => {
    primaryShortcut(LogicalKeyboardKey.keyA): _selectAll,
    const SingleActivator(LogicalKeyboardKey.escape): _selection.clear,
    const SingleActivator(LogicalKeyboardKey.space): _quickLook,
    const SingleActivator(LogicalKeyboardKey.enter): () {
      final items = _selectedItems;
      if (items.length == 1) _open(items.single);
    },
    primaryShortcut(LogicalKeyboardKey.backspace): () => unawaited(_removeSelected()),
    primaryShortcut(LogicalKeyboardKey.keyI): () => setState(() => _preview = !_preview),
    const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _move(-1),
    const SingleActivator(LogicalKeyboardKey.arrowRight): () => _move(1),
    const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-_columns),
    const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(_columns),
    const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () => _move(-1),
    const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () => _move(1),
    const SingleActivator(LogicalKeyboardKey.arrowUp, shift: true): () => _move(-_columns),
    const SingleActivator(LogicalKeyboardKey.arrowDown, shift: true): () => _move(_columns),
  };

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

    final collection = widget.collection;
    final selectingOnDesktop = _desktop && _selection.isNotEmpty;
    final pageHeader = PageHeader(
      title: switch (collection) {
        LibraryCollection.favorites => l10n.navFavorites,
        LibraryCollection.recent => l10n.navRecent,
        null => l10n.navLibrary,
      },
      subtitle: collection != null
          ? null
          : total == 0
          ? l10n.librarySubtitleEmpty
          : [
              if (videoCount > 0) l10n.videoCount(videoCount),
              if (imageCount > 0) l10n.imageCount(imageCount),
            ].join(' · '),
      actions: [
        const SetupProgressChip(),
        const UploadProgressChip(),
        if (total > 0 && collection != LibraryCollection.recent)
          _SortMenu(
            sort: _sort,
            onChanged: (s) => setState(() {
              _sort = s;
              _selection.clear();
            }),
          ),
        if (total > 0)
          FileLayoutSwitch(
            layout: settings.libraryLayout,
            layouts: FileLayoutSwitch.all,
            onChanged: (l) =>
                unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(libraryLayout: l))),
          ),
        if (total > 0 && collection == null)
          _ViewToggle(
            view: settings.libraryView,
            onChanged: (v) {
              setState(() => _folderId = null);
              unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(libraryView: v)));
            },
          ),
        if (total > 0 && !_desktop)
          MamButton(
            label: _selection.selecting ? l10n.done : l10n.selectItems,
            variant: MamButtonVariant.toolbar,
            onPressed: () => _selection.selecting = !_selection.selecting,
          ),
        if (total > 0 && ShellChrome.hasToolbar(context))
          MamButton.icon(
            icon: LucideIcons.panelRight,
            tooltip: _preview ? l10n.hidePreviewPanel : l10n.showPreviewPanel,
            active: _preview,
            onPressed: () => setState(() => _preview = !_preview),
          ),
        _DepthMenu(
          depth: settings.defaultDepth,
          onChanged: (d) => unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(defaultDepth: d))),
        ),
        // On Macs and iPads the window's toolbar has the Add button.
        if (total > 0 && !ShellChrome.hasToolbar(context))
          Tooltip(
            message: l10n.importTooltip,
            child: FilledButton.icon(
              onPressed: () => unawaited(_import()),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.addMedia),
            ),
          ),
      ],
    );

    final body = ContextMenuRegion<_LibraryAction>(
      items: _backgroundMenu,
      onSelected: _onBackgroundAction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (selectingOnDesktop) ...[
            SelectionBar(
              count: _selection.count,
              onClear: _selection.clear,
              onSelectAll: _selectAll,
              actions: _selectionActions(),
            ),
            const SizedBox(height: Gap.sm),
          ] else
            pageHeader,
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
            child: total == 0 && collection == null
                ? EmptyLibrary(
                    title: l10n.emptyLibraryTitle,
                    subtitle: l10n.emptyLibrarySubtitleMedia,
                    button: l10n.addMedia,
                    onBrowse: () => unawaited(_import()),
                  )
                : collection != null
                ? _grid(
                    query: LibraryQuery(kind: kind, collection: collection, sort: _sort),
                    store: store,
                    counts: counts,
                    controller: controller,
                    empty: collection == LibraryCollection.favorites ? l10n.favoritesEmpty : l10n.recentEmpty,
                  )
                : settings.libraryView == LibraryView.folders
                ? _folders(kind, store, counts, controller)
                : _grid(
                    query: LibraryQuery(kind: kind, sort: _sort),
                    store: store,
                    counts: counts,
                    controller: controller,
                  ),
          ),
          if (!_desktop && _selection.selecting)
            SelectionBar(count: _selection.count, onClear: _selection.clear, actions: _selectionActions()),
        ],
      ),
    );

    // The docked preview panel (⌘I) beside the grid on Macs and iPads.
    final previewed = _selection.single == null ? null : store.get(_selection.single!);
    final page = _preview && ShellChrome.hasToolbar(context) && total > 0
        ? Splitter(
            id: 'library-preview',
            initial: 0.3,
            main: body,
            side: ItemPreviewPanel(
              item: previewed,
              onClose: () => setState(() => _preview = false),
              actions: previewed == null
                  ? const []
                  : [
                      MamButton.primary(
                        label: l10n.openItem,
                        size: MamButtonSize.sm,
                        onPressed: () => _open(previewed),
                      ),
                      MamButton(
                        icon: LucideIcons.folderOpen,
                        label: revealLabel(context),
                        size: MamButtonSize.sm,
                        onPressed: () => unawaited(revealOrShare(context, previewed)),
                      ),
                      MamButton(
                        icon: LucideIcons.uploadCloud,
                        label: l10n.cloudUpload,
                        size: MamButtonSize.sm,
                        onPressed: () => unawaited(uploadItemsToCloud(context, ref, [previewed], choose: true)),
                      ),
                    ],
            ),
          )
        : body;
    return CallbackShortcuts(
      bindings: _desktop ? _shortcuts() : const {},
      child: Focus(focusNode: _focus, autofocus: _desktop, child: page),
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
    _selection
      ..removeListener(_selectionChanged)
      ..dispose();
    _scroll.dispose();
    _focus.dispose();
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
    String? empty,
  }) => LayoutBuilder(
    builder: (context, c) {
      // Large icons: two cards per row on phones, cards of about 300 pt on wider screens;
      // small icons: many more; a list: one row each.
      final compact = WindowSize.of(context).isCompact;
      final panel = CompactPanelHost.active(context);
      final pad = context.gutter;
      final files = FileGridMetrics(_layout, c.maxWidth - 2 * pad, compact: compact, panel: panel);
      // The photo wall and the filmstrip show folders as cards.
      final folderLayout = _layout == FileLayout.wall || _layout == FileLayout.filmstrip ? FileLayout.large : _layout;
      final folderGrid = folderLayout == FileLayout.large
          ? FileGridMetrics(folderLayout, c.maxWidth - 2 * pad, compact: compact, panel: panel, largeInfo: 64)
          : files;
      final spacing = files.spacing;
      // The whole library by kind: the counts the state already has (no query per rebuild).
      final known =
          query == null || query.dir != null || query.album != null || query.photos || query.collection != null
          ? null
          : switch (query.kind) {
              KindFilter.all => counts.total,
              KindFilter.videos => counts.videos,
              KindFilter.images => counts.images,
            };
      final pages = query == null ? null : _pagesFor(store, query, counts.layout, known);
      final count = pages?.count ?? 0;
      _shown = pages;
      final wallHeight = panel ? 76.0 : (compact ? 140.0 : 220.0);
      _columns = switch (_layout) {
        FileLayout.filmstrip => 1,
        FileLayout.wall => math.max(1, (c.maxWidth - 2 * pad) ~/ (wallHeight * 1.4)),
        _ => files.columns,
      };
      if (count == 0 && folders.isEmpty && empty != null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(Gap.xl),
            child: Text(
              empty,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.mam.fgFaint),
            ),
          ),
        );
      }
      return MarqueeSelector(
        selection: _selection,
        registry: _registry,
        scroll: _scroll,
        enabled: _desktop,
        child: CustomScrollView(
          controller: _scroll,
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
                    layout: folderLayout,
                    folder: folders[i],
                    onOpen: () => onFolder?.call(folders[i], FolderAction.open),
                    onAction: (a) => onFolder?.call(folders[i], a),
                  ),
                ),
              ),
            if (pages != null)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, folders.isEmpty ? Gap.xs : 0, pad, pad),
                sliver: switch (_layout) {
                  FileLayout.wall => _wall(pages, c.maxWidth - 2 * pad, wallHeight, store, controller),
                  FileLayout.filmstrip => SliverFixedExtentList.builder(
                    itemExtent: FilmstripRow.extent,
                    itemCount: count,
                    itemBuilder: (context, i) => Padding(
                      padding: const EdgeInsets.only(bottom: FilmstripRow.extent - 120),
                      child: _item(pages, i, controller),
                    ),
                  ),
                  _ => SliverGrid.builder(
                    gridDelegate: files.delegate,
                    itemCount: count,
                    itemBuilder: (context, i) => _item(pages, i, controller),
                  ),
                },
              ),
          ],
        ),
      );
    },
  );

  /// The item at [i] of [pages], selectable and following its own changes.
  Widget _item(_Pages pages, int i, LibraryController controller) {
    final id = pages.idAt(i);
    if (id == null) return const SizedBox.shrink();
    return SelectableTile(
      key: ValueKey(id),
      id: id,
      registry: _registry,
      selected: _selection.contains(id),
      radius: switch (_layout) {
        FileLayout.large || FileLayout.filmstrip => MamRadius.card,
        FileLayout.wall => MamRadius.mediaChip,
        _ => 8,
      },
      child: _ItemTile(
        id: id,
        builder: (v, state) {
          if (v.posterPath == null) controller.wantPoster(v.id);
          return _tile(v, i, state, controller);
        },
      ),
    );
  }

  /// The photo wall: rows of pictures at their own aspect ratios, laid out as they scroll in.
  Widget _wall(_Pages pages, double width, double target, ItemStore store, LibraryController controller) {
    const gap = 6.0;
    var wall = _justified;
    if (wall == null || wall.$1 != pages || wall.$2.width != width || wall.$2.target != target) {
      wall = _justified = (
        pages,
        JustifiedLayout(
          width: width,
          target: target,
          gap: gap,
          ratioAt: (i) {
            if (i >= pages.count) return null;
            final id = pages.idAt(i);
            final v = id == null ? null : store.get(id);
            if (v == null) return 16 / 9;
            return v.width > 0 && v.height > 0 ? v.aspectRatio : (v.isImage ? 3 / 2 : 16 / 9);
          },
        ),
      );
    }
    final layout = wall.$2;
    return SliverList.builder(
      itemBuilder: (context, r) {
        final row = layout.row(r);
        if (row == null) return null;
        return Padding(
          padding: const EdgeInsets.only(bottom: gap),
          child: SizedBox(
            height: row.height,
            child: Row(
              children: [
                for (var k = 0; k < row.length; k++) ...[
                  if (k > 0) const SizedBox(width: gap),
                  SizedBox(width: row.widths[k], child: _item(pages, row.start + k, controller)),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// The wall's rows, kept while the same items are shown at the same width.
  (_Pages, JustifiedLayout)? _justified;

  /// Kept while the same items are shown (an item's own changes do not move any).
  _Pages? _pages;

  _Pages _pagesFor(ItemStore store, LibraryQuery query, int layout, int? count) {
    final cached = _pages;
    if (cached != null && cached.query == query && cached.layout == layout && cached.store == store) return cached;
    return _pages = _Pages(store, query, layout, count: count);
  }

  Widget _tile(VideoItem v, int index, LibraryState state, LibraryController controller) {
    if (v.isImage) return _imageCard(v, index, state, controller);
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
      favorite: ref.read(libraryProvider).store.isFavorite(v.id),
      onOpen: () => _tap(v, index),
      onAction: (action) => switch (action) {
        VideoAction.open => _open(v),
        VideoAction.favorite => _favorite([v], true),
        VideoAction.unfavorite => _favorite([v], false),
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

  Widget _imageCard(VideoItem v, int index, LibraryState state, LibraryController controller) => ImageCard(
    key: ValueKey(v.id),
    image: v,
    layout: _layout,
    inCloud: isInCloud(ref, v),
    analysisState: controller.analysisStateOf(v),
    analysisProgress: state.analysis[v.id],
    error: state.analysisFailed[v.id],
    favorite: ref.read(libraryProvider).store.isFavorite(v.id),
    onOpen: () => _tap(v, index),
    onAction: (action) => switch (action) {
      ImageAction.open => _open(v),
      ImageAction.favorite => _favorite([v], true),
      ImageAction.unfavorite => _favorite([v], false),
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
  const _ItemTile({required this.id, required this.builder});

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
    return MamSegmented<LibraryView>(
      segments: [
        MamSegment(
          value: LibraryView.all,
          icon: Icons.grid_view_rounded,
          label: compact ? null : l10n.viewAll,
          tooltip: l10n.viewAllTooltip,
        ),
        MamSegment(
          value: LibraryView.folders,
          icon: Icons.folder_outlined,
          label: compact ? null : l10n.viewFolders,
          tooltip: l10n.viewFoldersTooltip,
        ),
      ],
      selected: view,
      onChanged: (s) => onChanged(s),
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

/// The order of the grid (the web's sort menu).
class _SortMenu extends StatelessWidget {
  const _SortMenu({required this.sort, required this.onChanged});
  final LibrarySort sort;
  final ValueChanged<LibrarySort> onChanged;

  static String label(BuildContext context, LibrarySort s) {
    final l10n = context.l10n;
    return switch (s) {
      LibrarySort.newest => l10n.sortNewest,
      LibrarySort.oldest => l10n.sortOldest,
      LibrarySort.nameAz => l10n.sortNameAz,
      LibrarySort.nameZa => l10n.sortNameZa,
      LibrarySort.longest => l10n.sortLongest,
      LibrarySort.shortest => l10n.sortShortest,
      LibrarySort.largest => l10n.sortLargest,
    };
  }

  @override
  Widget build(BuildContext context) => MamMenuButton<LibrarySort>(
    tooltip: context.l10n.sortBy,
    title: context.l10n.sortBy,
    icon: const Icon(LucideIcons.arrowUpDown),
    onSelected: onChanged,
    itemBuilder: (context) => [
      for (final s in LibrarySort.values) NativeMenuItem(value: s, checked: s == sort, label: label(context, s)),
    ],
  );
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
