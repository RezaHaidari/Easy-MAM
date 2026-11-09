import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/layout/navigation.dart' show localLibraryProvider;
import '../../domain/entities/app_settings.dart' show FileLayout;
import '../../shared/widgets/file_layout.dart';
import '../../shared/widgets/notice_banner.dart';
import '../../shared/widgets/page_header.dart';
import '../library/library_controller.dart';
import '../library/media_import.dart';
import 'cloud_account.dart';
import 'cloud_actions.dart';
import 'upload_dialog.dart';
import 'cloud_clipboard.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_api_features.dart';
import 'cloud_downloads.dart';
import 'cloud_drag.dart';
import 'cloud_favorites.dart';
import 'cloud_drive.dart';
import 'cloud_folder.dart';
import '../settings/settings_controller.dart';
import 'cloud_search.dart';
import 'widgets/cloud_diagnostics.dart';
import 'widgets/cloud_folder_tree.dart';
import 'widgets/cloud_search_bar.dart';
import 'widgets/cloud_share.dart';
import 'widgets/cloud_sign_in_view.dart';
import 'widgets/cloud_widgets.dart';
import '../../shared/ui/results/asset_card.dart';
import '../../shared/ui/results/selection.dart';
import '../../shared/ui/results/selection_bar.dart';
import '../../shared/ui/ui.dart';

/// Easy MAM Cloud: sign in, then browse the project's folders and files, upload, preview
/// and download.
class CloudPage extends ConsumerStatefulWidget {
  const CloudPage({super.key});

  @override
  ConsumerState<CloudPage> createState() => _CloudPageState();
}

enum _AssetAction {
  open,
  favorite,
  quickLook,
  download,
  downloadPreview,
  downloadToLibrary,
  showLocal,
  share,
  copyName,
  rename,
  cut,
  copy,
  moveTo,
  copyTo,
  process,
  delete,
}

enum _FolderAction { open, uploadHere, share, rename, cut, copy, paste, color, delete }

enum _BackgroundAction { upload, newFolder, paste, refresh }

class _CloudPageState extends ConsumerState<CloudPage> {
  /// Large icons, small icons or a list (settings).
  var _layout = FileLayout.large;

  /// Wide windows: the folders are in the sidebar, not repeated with the files.
  var _sidebar = false;

  /// The folders opened, from the top.
  final _path = <CloudBin>[];

  CloudFolderKey get _key => _path.isEmpty ? (id: null, name: '') : (id: _path.last.id, name: _path.last.name);

  void _open(CloudBin bin) {
    _selection.clear();
    setState(() => _path.add(bin));
  }

  void _up(int depth) {
    _selection.clear();
    setState(() => _path.removeRange(depth, _path.length));
  }

  /// Opens the folder at the end of [path] (from the sidebar).
  void _goTo(List<CloudBin> path) {
    _selection.clear();
    setState(
      () => _path
        ..clear()
        ..addAll(path),
    );
  }

  // Selection: folders are `b<id>`, files `a<id>`, in the order the grid shows them.
  final _selection = SelectionController();
  final _registry = TileRegistry();
  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'cloud');
  List<CloudBin> _shownBins = const [];
  List<CloudAsset> _shownAssets = const [];

  bool get _desktop => isDesktopPlatform;

  static String _binKey(CloudBin b) => 'b${b.id}';
  static String _assetKey(CloudAsset a) => 'a${a.id}';

  String? _idAt(int i) {
    if (i < 0) return null;
    if (i < _shownBins.length) return _binKey(_shownBins[i]);
    final j = i - _shownBins.length;
    return j < _shownAssets.length ? _assetKey(_shownAssets[j]) : null;
  }

  List<CloudBin> get _selectedBins => [
    for (final b in _shownBins)
      if (_selection.contains(_binKey(b))) b,
  ];
  List<CloudAsset> get _selectedAssets => [
    for (final a in _shownAssets)
      if (_selection.contains(_assetKey(a))) a,
  ];

  @override
  void initState() {
    super.initState();
    _selection.addListener(_selectionChanged);
  }

  void _selectionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _selection
      ..removeListener(_selectionChanged)
      ..dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// A click or tap on the tile at [index]: selects on desktops (a double click opens),
  /// opens on touch screens unless the user is selecting.
  void _tap(String id, int index, VoidCallback open) {
    if (_desktop) {
      if (_selection.click(id, index, idAt: _idAt)) open();
      _focus.requestFocus();
    } else if (_selection.selecting) {
      _selection.toggle(id, index);
    } else {
      open();
    }
  }

  void _selectAll() => _selection.select([for (var i = 0; i < _shownBins.length + _shownAssets.length; i++) ?_idAt(i)]);

  /// What a drag from the tile [id] carries: the selection when the tile is in it.
  CloudDragItems _dragItems(String id) {
    if (!_selection.contains(id)) {
      final n = int.parse(id.substring(1));
      return id.startsWith('b') ? CloudDragItems(bins: [n]) : CloudDragItems(assets: [n]);
    }
    return CloudDragItems(assets: [for (final a in _selectedAssets) a.id], bins: [for (final b in _selectedBins) b.id]);
  }

  /// Whether [items] may be dropped into the folder [target].
  bool _accepts(CloudDragItems items, int target, {bool canWrite = true}) =>
      canWrite && !items.bins.contains(target) && (target != (_path.lastOrNull?.id ?? 0) || items.bins.isEmpty);

  /// Moves (or copies) [items] into the folder [target] (0: the top).
  Future<void> _transfer(CloudDragItems items, int target, {required bool copy}) async {
    if (items.count == 0) return;
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    final ok = await _guard(() async {
      if (copy) {
        if (items.assets.isNotEmpty) await api.copyAssets(items.assets, target);
        if (items.bins.isNotEmpty) await api.copyBins(items.bins, target);
      } else {
        if (items.assets.isNotEmpty) await api.moveAssets(items.assets, target);
        if (items.bins.isNotEmpty) await api.moveBins(items.bins, target);
      }
    });
    if (!ok || !mounted) return;
    if (!copy) _selection.clear();
    _say(copy ? l10n.cloudCopied(items.count) : l10n.cloudMoved(items.count));
  }

  CloudDragItems get _selected =>
      CloudDragItems(assets: [for (final a in _selectedAssets) a.id], bins: [for (final b in _selectedBins) b.id]);

  Future<void> _transferSelected({required bool copy}) async {
    final l10n = context.l10n;
    final items = _selected;
    final target = await pickCloudFolder(
      context,
      ref,
      title: copy ? l10n.cloudCopyTo : l10n.cloudMoveTo,
      confirmLabel: copy ? l10n.cloudCopyHere : l10n.cloudMoveHere,
    );
    if (target == null || !mounted) return;
    await _transfer(items, target.$1, copy: copy);
  }

  Future<void> _downloadSelected() async {
    final assets = _selectedAssets;
    if (assets.isEmpty) return;
    final l10n = context.l10n;
    _say(l10n.cloudDownloadingCount(assets.length));
    final downloads = ref.read(cloudDownloadsProvider.notifier);
    var done = 0;
    for (final a in assets) {
      if (await downloads.download(a) != null) done++;
    }
    if (!mounted) return;
    _say(done == assets.length ? l10n.cloudDownloadedCount(done) : l10n.cloudDownloadFailed);
  }

  Future<void> _processSelected() async {
    final assets = _selectedAssets;
    if (assets.isEmpty) return;
    final l10n = context.l10n;
    final job = await pickCloudJob(context);
    if (job == null || !mounted) return;
    final ok = await _guard(() => ref.read(cloudApiProvider).createJobs([for (final a in assets) a.id], job));
    if (ok && mounted) _say(l10n.jobsQueued(assets.length));
  }

  Future<void> _deleteSelected() async {
    final assets = _selectedAssets;
    final bins = _selectedBins.where((b) => b.canWrite).toList();
    final count = assets.length + bins.length;
    if (count == 0) return;
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: count == 1 && assets.length == 1
          ? l10n.cloudDeleteTitle(assets.single.name)
          : count == 1
          ? l10n.cloudDeleteTitle(bins.single.name)
          : l10n.cloudDeleteItemsTitle(count),
      message: l10n.cloudDeleteText,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final api = ref.read(cloudApiProvider);
    final done = await _guard(() async {
      if (assets.isNotEmpty) await api.deleteAssets([for (final a in assets) a.id]);
      for (final b in bins) {
        await api.deleteBin(b.id);
      }
    });
    if (!done || !mounted) return;
    final store = ref.read(libraryProvider).store;
    var unlinked = false;
    for (final a in assets) {
      final id = _localItem(a);
      if (id != null) {
        store.removeCloudLink(id);
        unlinked = true;
      }
    }
    if (unlinked) ref.read(libraryProvider.notifier).notifyItemChanged();
    _selection.clear();
  }

  /// Documents (Word, Excel, PowerPoint, PDF …) in the system's Quick Look, read into a cache.
  Future<void> _quickLook(List<CloudAsset> assets) async {
    final docs = assets.where((a) => a.kind == CloudMediaKind.other).toList();
    if (docs.isEmpty) return;
    final l10n = context.l10n;
    _say(l10n.cloudPreparingPreview(docs.length == 1 ? docs.single.name : l10n.cloudDragCount(docs.length)));
    final downloads = ref.read(cloudDownloadsProvider.notifier);
    try {
      final paths = [for (final a in docs) await downloads.fetchForPreview(a)];
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      await ref.read(platformServicesProvider).quickLook(paths);
    } on CloudException catch (e) {
      if (mounted) _say(e.message);
    } on FileSystemException {
      if (mounted) _say(l10n.cloudDownloadFailed);
    }
  }

  /// ⌘C / ⌘X: the selection to the cloud clipboard.
  void _clipSelected({required bool cut}) {
    final items = _selected;
    if (items.count == 0) return;
    ref.read(cloudClipboardProvider.notifier).put(assets: items.assets, bins: items.bins, cut: cut);
  }

  List<SelectionAction> _selectionActions() {
    final l10n = context.l10n;
    final assets = _selectedAssets;
    final any = _selection.isNotEmpty;
    final favorites = ref.read(cloudFavoritesProvider.notifier);
    final allFavorite = assets.isNotEmpty && assets.every((a) => favorites.has(a.id));
    return [
      SelectionAction(
        icon: LucideIcons.download,
        label: l10n.download,
        onPressed: assets.isEmpty ? null : (_) => unawaited(_downloadSelected()),
      ),
      SelectionAction(
        icon: LucideIcons.star,
        label: allFavorite ? l10n.removeFromFavorites : l10n.addToFavorites,
        onPressed: assets.isEmpty ? null : (_) => ref.read(cloudFavoritesProvider.notifier).set(assets, !allFavorite),
      ),
      SelectionAction(
        icon: LucideIcons.folderInput,
        label: l10n.cloudMoveTo,
        onPressed: any ? (_) => unawaited(_transferSelected(copy: false)) : null,
      ),
      SelectionAction(
        icon: LucideIcons.copy,
        label: l10n.cloudCopyTo,
        onPressed: any ? (_) => unawaited(_transferSelected(copy: true)) : null,
      ),
      SelectionAction(
        icon: LucideIcons.cpu,
        label: l10n.jobsProcess,
        onPressed: assets.isEmpty ? null : (_) => unawaited(_processSelected()),
      ),
      SelectionAction(
        icon: LucideIcons.trash2,
        label: l10n.cloudDeleteFromCloud,
        danger: true,
        onPressed: any ? (_) => unawaited(_deleteSelected()) : null,
      ),
    ];
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts() => {
    primaryShortcut(LogicalKeyboardKey.keyA): _selectAll,
    const SingleActivator(LogicalKeyboardKey.escape): _selection.clear,
    const SingleActivator(LogicalKeyboardKey.enter): () {
      final bins = _selectedBins;
      final assets = _selectedAssets;
      if (bins.length + assets.length != 1) return;
      bins.isNotEmpty ? _open(bins.single) : _openAsset(assets.single);
    },
    const SingleActivator(LogicalKeyboardKey.space): () => unawaited(_quickLook(_selectedAssets)),
    primaryShortcut(LogicalKeyboardKey.backspace): () => unawaited(_deleteSelected()),
    const SingleActivator(LogicalKeyboardKey.delete): () => unawaited(_deleteSelected()),
    primaryShortcut(LogicalKeyboardKey.keyC): () => _clipSelected(cut: false),
    primaryShortcut(LogicalKeyboardKey.keyX): () => _clipSelected(cut: true),
    primaryShortcut(LogicalKeyboardKey.keyV): () => unawaited(_paste(_path.lastOrNull?.id ?? 0)),
  };

  Future<void> _upload({CloudBin? into}) async {
    final target = into ?? _path.lastOrNull;
    // Desktops: the upload dialog (files, folders, a destination), as on the web.
    if (isDesktopPlatform) {
      await showUploadDialog(context, folder: target == null ? null : (target.id, target.name));
      return;
    }
    final pick = await pickMedia(context);
    if (pick.isEmpty || !mounted) return;
    await uploadPickToCloud(
      context,
      ProviderScope.containerOf(context),
      pick,
      into: target == null ? null : (target.id, target.name),
    );
  }

  /// A new folder in [inside] (the open folder when null).
  Future<void> _newFolder({List<CloudBin>? inside}) async {
    final l10n = context.l10n;
    final name = await promptText(
      context,
      title: l10n.cloudNewFolder,
      hint: l10n.cloudFolderName,
      confirmLabel: l10n.create,
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final target = inside ?? _path;
      if (target.lastOrNull?.id == _path.lastOrNull?.id) {
        await ref.read(cloudFolderProvider(_key).notifier).createFolder(name);
      } else {
        final parent = target.lastOrNull?.id;
        await ref.read(cloudApiProvider).createBin(name, parent: parent ?? 0);
        ref.read(cloudDriveProvider.notifier).changed();
        ref.invalidate(cloudBinsProvider(parent));
      }
    } on CloudException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final account = ref.watch(cloudAccountProvider);
    if (!account.signedIn) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(title: ref.watch(localLibraryProvider) ? l10n.navCloud : l10n.navLibrary),
          const Expanded(child: CloudSignInView()),
        ],
      );
    }
    final folder = ref.watch(cloudFolderProvider(_key));
    _layout = ref.watch(settingsProvider.select((s) => s.cloudLayout));
    // Desktops and tablets on their side: the folders in a sidebar, the files beside them.
    final sidebar = _sidebar = WindowSize.of(context) == WindowSize.expanded;
    final quota = account.quota;
    return ContextMenuRegion<_BackgroundAction>(
      items: (context) => [
        NativeMenuItem(
          value: _BackgroundAction.upload,
          icon: Icons.cloud_upload_outlined,
          label: l10n.cloudUploadFiles,
        ),
        NativeMenuItem(
          value: _BackgroundAction.newFolder,
          icon: Icons.create_new_folder_outlined,
          label: l10n.cloudNewFolder,
        ),
        if (!ref.read(cloudClipboardProvider).isEmpty)
          NativeMenuItem(
            value: _BackgroundAction.paste,
            icon: Icons.content_paste_rounded,
            label: l10n.cloudPasteCount(ref.read(cloudClipboardProvider).count),
            shortcut: isApplePlatform ? '⌘V' : 'Ctrl+V',
          ),
        NativeMenuItem(value: _BackgroundAction.refresh, icon: Icons.refresh_rounded, label: l10n.refresh),
      ],
      onSelected: (a) => switch (a) {
        _BackgroundAction.upload => unawaited(_upload()),
        _BackgroundAction.newFolder => unawaited(_newFolder()),
        _BackgroundAction.paste => unawaited(_paste(_path.lastOrNull?.id ?? 0)),
        _BackgroundAction.refresh => unawaited(ref.read(cloudFolderProvider(_key).notifier).refresh()),
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_desktop && _selection.isNotEmpty) ...[
            SelectionBar(
              count: _selection.count,
              onClear: _selection.clear,
              onSelectAll: _selectAll,
              actions: _selectionActions(),
            ),
            const SizedBox(height: Gap.sm),
          ] else
            PageHeader(
              // (Fully in the cloud, it is the Library.)
              title: ref.watch(localLibraryProvider) ? l10n.navCloud : l10n.navLibrary,
              subtitle: [
                account.project?.name ?? '',
                if (quota != null && quota.capacityBytes != null)
                  l10n.cloudStorageUsed(formatBytes(quota.usedBytes), formatBytes(quota.capacityBytes!)),
              ].where((s) => s.isNotEmpty).join(' · '),
              actions: [
                // (Fully in the cloud, searching has its own page, as on the web.)
                if (ref.watch(localLibraryProvider)) const CloudSearchField(),
                const UploadProgressChip(),
                if (!_desktop)
                  MamButton(
                    label: _selection.selecting ? l10n.done : l10n.selectItems,
                    variant: MamButtonVariant.toolbar,
                    onPressed: () => _selection.selecting = !_selection.selecting,
                  ),
                FileLayoutSwitch(
                  layout: _layout,
                  onChanged: (l) =>
                      unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(cloudLayout: l))),
                ),
                if (ref.watch(cloudDriveProvider.select((d) => d.shown)))
                  IconButton(
                    tooltip: ref.watch(platformServicesProvider).isMobile
                        ? l10n.cloudDriveShowFiles
                        : l10n.cloudDriveShowFinder,
                    icon: const Icon(Icons.folder_open_rounded),
                    onPressed: () => unawaited(ref.read(cloudDriveProvider.notifier).open()),
                  ),
                IconButton(
                  tooltip: l10n.shareManage,
                  icon: const Icon(Icons.link_rounded),
                  onPressed: () => unawaited(showSharedLinks(context)),
                ),
                IconButton(
                  tooltip: l10n.cloudUploadsTitle,
                  icon: const Icon(Icons.swap_vert_rounded),
                  onPressed: () => context.push('/cloud/uploads'),
                ),
                IconButton(
                  tooltip: l10n.refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () => unawaited(ref.read(cloudFolderProvider(_key).notifier).refresh()),
                ),
                OutlinedButton.icon(
                  onPressed: () => unawaited(_newFolder()),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: Text(l10n.cloudNewFolder),
                ),
                FilledButton.icon(
                  onPressed: () => unawaited(_upload()),
                  icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                  label: Text(l10n.cloudUpload),
                ),
              ],
            ),
          if (quota != null && !quota.canUpload)
            Padding(
              padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.md),
              child: NoticeBanner(tone: NoticeTone.warning, message: l10n.cloudCannotUpload),
            ),
          Expanded(
            child: sidebar
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 260,
                        child: CloudFolderTree(
                          rootName: account.project?.name ?? l10n.navCloud,
                          selected: _path,
                          onSelect: _goTo,
                          accepts: (path, items) =>
                              _accepts(items, path.lastOrNull?.id ?? 0, canWrite: path.lastOrNull?.canWrite ?? true),
                          onDrop: (path, items, copy) =>
                              unawaited(_transfer(items, path.lastOrNull?.id ?? 0, copy: copy)),
                          onAction: (path, action) => switch (action) {
                            CloudTreeAction.open => _goTo(path),
                            CloudTreeAction.uploadHere => unawaited(_upload(into: path.lastOrNull)),
                            CloudTreeAction.newFolder => unawaited(_newFolder(inside: path)),
                            CloudTreeAction.share => unawaited(
                              shareCloudItem(context, id: path.last.id, folder: true, name: path.last.name),
                            ),
                          },
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: Gap.sm),
                            const _DriveOffNotice(),
                            _Breadcrumbs(path: _path, onOpen: _up, onDrop: _dropOnCrumb),
                            Expanded(child: _keys(_content(folder))),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _DriveOffNotice(),
                      _Breadcrumbs(path: _path, onOpen: _up, onDrop: _dropOnCrumb),
                      Expanded(child: _keys(_content(folder))),
                    ],
                  ),
          ),
          if (!_desktop && _selection.selecting)
            SelectionBar(count: _selection.count, onClear: _selection.clear, actions: _selectionActions()),
        ],
      ),
    );
  }

  /// The keyboard on desktops: ⌘A, Esc, Enter, ⌘⌫, ⌘C / ⌘X / ⌘V for the selection.
  Widget _keys(Widget child) => CallbackShortcuts(
    bindings: _desktop ? _shortcuts() : const {},
    child: Focus(focusNode: _focus, child: child),
  );

  /// A drop on the breadcrumb of the folder at [depth] (0: the top).
  void _dropOnCrumb(int depth, CloudDragItems items, bool copy) =>
      unawaited(_transfer(items, depth == 0 ? 0 : _path[depth - 1].id, copy: copy));

  /// The open folder's folders and files (or why there are none).
  Widget _content(CloudFolderState folder) {
    final l10n = context.l10n;
    final search = ref.watch(cloudSearchProvider);
    if (search.active && ref.watch(localLibraryProvider)) return _results(search);
    return folder.error != null && folder.bins.isEmpty && folder.assets.isEmpty
        ? _Message(
            icon: Icons.cloud_off_rounded,
            text: folder.error!,
            // What failed (for support), and that it is tried again by itself.
            details: [?folder.failure?.details, if (folder.retrying) l10n.cloudRetryingSoon].join('\n'),
            action: Wrap(
              spacing: Gap.sm,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.tonal(
                  onPressed: () => unawaited(ref.read(cloudFolderProvider(_key).notifier).refresh()),
                  child: Text(l10n.retry),
                ),
                TextButton(
                  onPressed: () => unawaited(showCloudDiagnostics(context)),
                  child: Text(l10n.cloudCheckConnection),
                ),
              ],
            ),
          )
        : folder.loading && folder.bins.isEmpty && folder.assets.isEmpty
        ? const Center(child: CircularProgressIndicator())
        // (With the sidebar, a folder's folders are there: only its files show here.)
        : folder.empty || (_sidebar && !folder.loading && folder.assets.isEmpty)
        ? _Message(
            icon: Icons.cloud_queue_rounded,
            text: _sidebar && folder.bins.isNotEmpty
                ? l10n.cloudNoFilesHere
                : _path.isEmpty
                ? l10n.cloudEmptyTop
                : l10n.cloudEmptyFolder,
            action: FilledButton.icon(
              onPressed: () => unawaited(_upload()),
              icon: const Icon(Icons.cloud_upload_outlined, size: 18),
              label: Text(l10n.cloudUploadFiles),
            ),
          )
        : RefreshIndicator(
            onRefresh: () => ref.read(cloudFolderProvider(_key).notifier).refresh(),
            child: _grid(folder),
          );
  }

  /// Search results: across all folders, in the same layout as a folder.
  Widget _results(CloudSearchState search) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final what = switch (search.mode) {
      CloudSearchMode.text => l10n.cloudResultsFor(search.query),
      CloudSearchMode.visual => l10n.cloudResultsVisual(search.query),
      CloudSearchMode.advanced => l10n.cloudResultsFiltered,
    };
    final header = Padding(
      padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter - Gap.sm, Gap.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              search.loading ? what : '$what · ${l10n.cloudResultCount(search.total)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (search.mode == CloudSearchMode.advanced)
            TextButton(onPressed: () => unawaited(showCloudFilters(context)), child: Text(l10n.cloudEditFilters)),
          TextButton(onPressed: ref.read(cloudSearchProvider.notifier).clear, child: Text(l10n.cloudClearSearch)),
        ],
      ),
    );
    final body = search.loading
        ? _Message(
            icon: search.mode == CloudSearchMode.visual ? Icons.image_search_rounded : Icons.search_rounded,
            text: search.status == 'Pending' ? l10n.cloudSearchingVisual : l10n.cloudSearching,
            action: const SizedBox(width: 160, child: LinearProgressIndicator()),
          )
        : search.error != null && search.results.isEmpty
        ? _Message(icon: Icons.search_off_rounded, text: search.error!)
        : search.results.isEmpty
        ? _Message(icon: Icons.search_off_rounded, text: l10n.cloudNoResults)
        : _grid(
            CloudFolderState(
              assets: search.results,
              total: search.total,
              loading: false,
              loadingMore: search.loadingMore,
            ),
            onMore: () => unawaited(ref.read(cloudSearchProvider.notifier).loadMore()),
            showFolders: false,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(child: body),
      ],
    );
  }

  Widget _grid(CloudFolderState folder, {VoidCallback? onMore, bool showFolders = true}) => LayoutBuilder(
    builder: (context, c) {
      final bins = showFolders && !_sidebar ? folder.bins : const <CloudBin>[];
      _shownBins = bins;
      _shownAssets = folder.assets;
      // Items gone from the folder (deleted, moved elsewhere) leave the selection.
      if (_selection.isNotEmpty) {
        final shown = {for (final b in bins) _binKey(b), for (final a in folder.assets) _assetKey(a)};
        if (_selection.ids.any((id) => !shown.contains(id))) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _selection.retain(shown.contains));
        }
      }
      final compact = WindowSize.of(context).isCompact;
      final pad = context.gutter;
      final files = FileGridMetrics(_layout, c.maxWidth - 2 * pad, compact: compact);
      final spacing = files.spacing;
      // Large icons: folders as compact cards, files as cards of about 240 pt.
      final large = _layout == FileLayout.large;
      final columns = large ? ((c.maxWidth - 2 * pad + spacing) / (240 + spacing)).floor().clamp(1, 8) : files.columns;
      final cards = files;
      return NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 600) {
            onMore != null ? onMore() : unawaited(ref.read(cloudFolderProvider(_key).notifier).loadMore());
          }
          return false;
        },
        child: MarqueeSelector(
          selection: _selection,
          registry: _registry,
          scroll: _scroll,
          enabled: _desktop,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (bins.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, Gap.xs, pad, spacing),
                  sliver: SliverGrid.builder(
                    gridDelegate: large
                        ? SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            mainAxisSpacing: Gap.sm,
                            crossAxisSpacing: spacing,
                            mainAxisExtent: 56,
                          )
                        : files.delegate,
                    itemCount: bins.length,
                    itemBuilder: (context, i) => _folderTile(bins[i], i),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
                sliver: SliverGrid.builder(
                  gridDelegate: cards.delegate,
                  itemCount: folder.assets.length,
                  itemBuilder: (context, i) => _assetCard(folder.assets[i], bins.length + i),
                ),
              ),
              if (folder.loadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(Gap.lg),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _folderTile(CloudBin bin, int index) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final id = _binKey(bin);
    void tap() => _tap(id, index, () => _open(bin));
    final tile = ContextMenuRegion<_FolderAction>(
      items: (context) => [
        NativeMenuItem(value: _FolderAction.open, icon: Icons.open_in_new_rounded, label: l10n.open),
        if (bin.canWrite)
          NativeMenuItem(
            value: _FolderAction.uploadHere,
            icon: Icons.cloud_upload_outlined,
            label: l10n.cloudUploadFilesHere,
          ),
        NativeMenu.divider,
        NativeMenuItem(value: _FolderAction.share, icon: Icons.ios_share_rounded, label: l10n.shareLink),
        NativeMenu.divider,
        if (bin.canWrite)
          NativeMenuItem(value: _FolderAction.rename, icon: Icons.edit_outlined, label: l10n.cloudRename),
        NativeMenuItem(value: _FolderAction.cut, icon: Icons.content_cut_rounded, label: l10n.cloudCut),
        NativeMenuItem(value: _FolderAction.copy, icon: Icons.content_copy_rounded, label: l10n.cloudCopy),
        if (bin.canWrite && !ref.read(cloudClipboardProvider).isEmpty)
          NativeMenuItem(
            value: _FolderAction.paste,
            icon: Icons.content_paste_rounded,
            label: l10n.cloudPasteCount(ref.read(cloudClipboardProvider).count),
          ),
        if (bin.canWrite)
          NativeMenuItem(value: _FolderAction.color, icon: Icons.palette_outlined, label: l10n.cloudColor),
        if (bin.canWrite) ...[
          NativeMenu.divider,
          NativeMenuItem(
            value: _FolderAction.delete,
            icon: Icons.delete_outline_rounded,
            destructive: true,
            label: l10n.cloudDeleteFromCloud,
          ),
        ],
      ],
      onSelected: (a) => switch (a) {
        _FolderAction.open => _open(bin),
        _FolderAction.uploadHere => unawaited(_upload(into: bin)),
        _FolderAction.share => unawaited(shareCloudItem(context, id: bin.id, folder: true, name: bin.name)),
        _FolderAction.rename => unawaited(_renameFolder(bin)),
        _FolderAction.cut => ref.read(cloudClipboardProvider.notifier).put(bins: [bin.id], cut: true),
        _FolderAction.copy => ref.read(cloudClipboardProvider.notifier).put(bins: [bin.id], cut: false),
        _FolderAction.paste => unawaited(_paste(bin.id)),
        _FolderAction.color => unawaited(_colorFolder(bin)),
        _FolderAction.delete => unawaited(_deleteFolder(bin)),
      },
      child: _layout != FileLayout.large
          ? CompactFolderTile(
              layout: _layout,
              name: bin.name,
              onOpen: tap,
              trailing: bin.canWrite
                  ? null
                  : Icon(Icons.lock_outline_rounded, size: 16, color: theme.colorScheme.onSurfaceVariant),
            )
          : Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: tap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                  child: Row(
                    children: [
                      Icon(Icons.folder_rounded, color: theme.colorScheme.primary),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Text(
                          bin.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (!bin.canWrite)
                        Icon(Icons.lock_outline_rounded, size: 16, color: theme.colorScheme.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
            ),
    );
    return SelectableTile(
      key: ValueKey(id),
      id: id,
      registry: _registry,
      selected: _selection.contains(id),
      radius: _layout == FileLayout.large ? MamRadius.card : 8,
      child: CloudDropTarget(
        accepts: (items) => _accepts(items, bin.id, canWrite: bin.canWrite),
        onDrop: (items, copy) => unawaited(_transfer(items, bin.id, copy: copy)),
        radius: _layout == FileLayout.large ? MamRadius.card : 8,
        child: CloudDraggable(enabled: _desktop, items: _dragItems(id), child: tile),
      ),
    );
  }

  /// The library item this cloud file came from (or went to), if any.
  String? _localItem(CloudAsset asset) {
    final project = ref.read(cloudAccountProvider).project;
    if (project == null) return null;
    final store = ref.read(libraryProvider).store;
    return store.itemForCloudAsset(ref.read(cloudClientProvider).server, project.id, asset.id);
  }

  void _openAsset(CloudAsset asset) => context.push('/cloud/asset/${asset.id}', extra: asset);

  /// Runs a change on the server, says what went wrong, and reads the folders again.
  Future<bool> _guard(Future<void> Function() change) async {
    var ok = true;
    try {
      await change();
    } on CloudException catch (e) {
      ok = false;
      if (mounted) _say(e.message);
    }
    if (mounted) refreshCloudFrom(ref);
    return ok;
  }

  Future<void> _paste(int target) async {
    try {
      final count = await ref.read(cloudClipboardProvider.notifier).paste(target);
      if (mounted && count > 0) _say(context.l10n.cloudPasteCount(count));
    } on CloudException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _renameFolder(CloudBin bin) async {
    final l10n = context.l10n;
    final name = await promptText(context, title: l10n.cloudRename, initial: bin.name, confirmLabel: l10n.cloudRename);
    if (name == null || name.isEmpty || name == bin.name || !mounted) return;
    await _guard(() => ref.read(cloudApiProvider).renameBin(bin.id, name));
  }

  Future<void> _colorFolder(CloudBin bin) async {
    final color = await pickFolderColor(context);
    if (color == null || !mounted) return;
    await _guard(() => ref.read(cloudApiProvider).setFolderColor(bin.id, color.isEmpty ? null : color));
  }

  Future<void> _deleteFolder(CloudBin bin) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.cloudDeleteTitle(bin.name),
      message: l10n.cloudDeleteText,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _guard(() => ref.read(cloudApiProvider).deleteBin(bin.id));
  }

  Future<void> _assetAction(CloudAsset asset, _AssetAction action) async {
    final l10n = context.l10n;
    switch (action) {
      case _AssetAction.open:
        _openAsset(asset);
      case _AssetAction.quickLook:
        await _quickLook([asset]);
      case _AssetAction.share:
        await shareCloudItem(context, id: asset.id, folder: false, name: asset.name);
      case _AssetAction.download || _AssetAction.downloadPreview || _AssetAction.downloadToLibrary:
        final toLibrary = action == _AssetAction.downloadToLibrary;
        _say(l10n.cloudDownloading(asset.name));
        final path = await ref
            .read(cloudDownloadsProvider.notifier)
            .download(asset, toLibrary: toLibrary, proxy: action == _AssetAction.downloadPreview);
        if (!mounted) return;
        if (path == null) {
          final failed = ref.read(cloudDownloadsProvider).lastOrNull?.error;
          _say(failed ?? l10n.cloudDownloadFailed);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(toLibrary ? l10n.cloudDownloadedToLibrary(asset.name) : l10n.cloudDownloaded(asset.name)),
              persist: false,
              duration: const Duration(seconds: 6),
              action: SnackBarAction(
                label: l10n.showInFolder,
                onPressed: () => unawaited(ref.read(platformServicesProvider).reveal(path)),
              ),
            ),
          );
        }
      case _AssetAction.showLocal:
        final id = _localItem(asset);
        final item = id == null ? null : ref.read(libraryProvider).store.get(id);
        if (item != null) unawaited(context.push(item.isImage ? '/image/${item.id}' : '/video/${item.id}'));
      case _AssetAction.favorite:
        ref.read(cloudFavoritesProvider.notifier).toggle(asset);
      case _AssetAction.copyName:
        await Clipboard.setData(ClipboardData(text: asset.name));
        if (mounted) _say(l10n.copied);
      case _AssetAction.rename:
        final name = await promptText(
          context,
          title: l10n.cloudRename,
          initial: asset.name,
          confirmLabel: l10n.cloudRename,
        );
        if (name == null || name.isEmpty || name == asset.name || !mounted) return;
        await _guard(() => ref.read(cloudApiProvider).renameAsset(asset.id, name, description: asset.description));
      case _AssetAction.cut || _AssetAction.copy:
        ref.read(cloudClipboardProvider.notifier).put(assets: [asset.id], cut: action == _AssetAction.cut);
      case _AssetAction.moveTo || _AssetAction.copyTo:
        final move = action == _AssetAction.moveTo;
        final target = await pickCloudFolder(
          context,
          ref,
          title: move ? l10n.cloudMoveTo : l10n.cloudCopyTo,
          confirmLabel: move ? l10n.cloudMoveHere : l10n.cloudCopyHere,
        );
        if (target == null || !mounted) return;
        final api = ref.read(cloudApiProvider);
        await _guard(() => move ? api.moveAssets([asset.id], target.$1) : api.copyAssets([asset.id], target.$1));
        if (mounted) _say(move ? l10n.cloudMoved(1) : l10n.cloudCopied(1));
      case _AssetAction.process:
        final job = await pickCloudJob(context);
        if (job == null || !mounted) return;
        await _guard(() => ref.read(cloudApiProvider).createJobs([asset.id], job));
        if (mounted) _say(l10n.jobsQueued(1));
      case _AssetAction.delete:
        final ok = await confirmAction(
          context,
          title: l10n.cloudDeleteTitle(asset.name),
          message: l10n.cloudDeleteText,
          confirmLabel: l10n.delete,
          destructive: true,
        );
        if (ok != true || !mounted) return;
        try {
          await ref.read(cloudFolderProvider(_key).notifier).delete([asset.id]);
          final id = _localItem(asset);
          if (id != null) {
            ref.read(libraryProvider).store.removeCloudLink(id);
            ref.read(libraryProvider.notifier).notifyItemChanged();
          }
        } on CloudException catch (e) {
          if (mounted) _say(e.message);
        }
    }
  }

  /// T thumbnail, P preview (proxy): green when the cloud has it, red when not.
  List<FileFlag> _flags(CloudAsset asset) {
    final l10n = context.l10n;
    return [
      FileFlag(
        'T',
        ok: asset.hasThumbnail,
        tooltip: asset.hasThumbnail ? l10n.flagThumbnailReady : l10n.flagThumbnailMissing,
      ),
      FileFlag('P', ok: asset.hasPreview, tooltip: asset.hasPreview ? l10n.flagPreviewReady : l10n.flagPreviewMissing),
    ];
  }

  Widget _assetCard(CloudAsset asset, int index) {
    final id = _assetKey(asset);
    return SelectableTile(
      key: ValueKey(id),
      id: id,
      registry: _registry,
      selected: _selection.contains(id),
      radius: _layout == FileLayout.large ? MamRadius.card : 8,
      child: CloudDraggable(
        enabled: _desktop,
        items: _dragItems(id),
        child: _assetTile(asset, () => _tap(id, index, () => _openAsset(asset))),
      ),
    );
  }

  Widget _assetTile(CloudAsset asset, VoidCallback tap) {
    final l10n = context.l10n;
    final favorite = ref.watch(cloudFavoritesProvider.select((f) => f.any((a) => a.id == asset.id)));
    final local = _localItem(asset) != null;
    final details = [
      if (asset.format.isNotEmpty) asset.format,
      if (asset.durationSec > 0) formatClock(asset.durationSec),
      if (asset.width > 0) '${asset.width}×${asset.height}',
      if (asset.size > 0) formatBytes(asset.size),
    ].join(' · ');
    List<PopupMenuEntry<_AssetAction>> menu(BuildContext context) => [
      NativeMenuItem(value: _AssetAction.open, icon: Icons.open_in_new_rounded, label: l10n.open),
      if (asset.kind == CloudMediaKind.other)
        NativeMenuItem(value: _AssetAction.quickLook, icon: LucideIcons.eye, label: l10n.quickLook),
      NativeMenuItem(
        value: _AssetAction.favorite,
        icon: favorite ? Icons.star_rounded : Icons.star_border_rounded,
        label: favorite ? l10n.removeFromFavorites : l10n.addToFavorites,
      ),
      NativeMenuItem(value: _AssetAction.share, icon: Icons.ios_share_rounded, label: l10n.shareLink),
      NativeMenu.divider,
      NativeMenuItem(value: _AssetAction.download, icon: Icons.download_rounded, label: l10n.downloadOriginal),
      if (asset.hasPreview)
        NativeMenuItem(
          value: _AssetAction.downloadPreview,
          icon: Icons.movie_filter_outlined,
          label: l10n.downloadPreview,
        ),
      if (!local && ref.read(localLibraryProvider))
        NativeMenuItem(
          value: _AssetAction.downloadToLibrary,
          icon: Icons.library_add_outlined,
          label: l10n.cloudDownloadToLibrary,
        ),
      if (local)
        NativeMenuItem(value: _AssetAction.showLocal, icon: Icons.laptop_mac_rounded, label: l10n.cloudShowLocal),
      NativeMenuItem(value: _AssetAction.copyName, icon: Icons.content_copy_rounded, label: l10n.copyName),
      NativeMenu.divider,
      NativeMenuItem(value: _AssetAction.rename, icon: Icons.edit_outlined, label: l10n.cloudRename),
      NativeMenuItem(value: _AssetAction.cut, icon: Icons.content_cut_rounded, label: l10n.cloudCut),
      NativeMenuItem(value: _AssetAction.copy, icon: Icons.content_copy_outlined, label: l10n.cloudCopy),
      NativeMenuItem(value: _AssetAction.moveTo, icon: Icons.drive_file_move_outlined, label: l10n.cloudMoveTo),
      NativeMenuItem(value: _AssetAction.copyTo, icon: Icons.file_copy_outlined, label: l10n.cloudCopyTo),
      NativeMenuItem(value: _AssetAction.process, icon: Icons.memory_rounded, label: l10n.jobsProcess),
      NativeMenu.divider,
      NativeMenuItem(
        value: _AssetAction.delete,
        icon: Icons.delete_outline_rounded,
        destructive: true,
        label: l10n.cloudDeleteFromCloud,
      ),
    ];
    if (_layout != FileLayout.large) {
      final list = _layout == FileLayout.list;
      return ContextMenuRegion<_AssetAction>(
        items: menu,
        onSelected: (a) => unawaited(_assetAction(asset, a)),
        child: CompactFileTile(
          layout: _layout,
          thumbnail: CloudThumbnail(asset: asset, width: list ? 200 : 320),
          title: asset.name,
          details: list
              ? [
                  if (asset.ready) details else l10n.cloudProcessing,
                  if (asset.created != null)
                    MaterialLocalizations.of(context).formatMediumDate(asset.created!.toLocal()),
                ].where((s) => s.isNotEmpty).join(' · ')
              : null,
          badge: local ? const ThumbLabel(icon: Icons.download_done_rounded) : null,
          flags: _flags(asset),
          format: asset.format.isEmpty ? null : asset.format,
          corner: asset.durationSec > 0
              ? ThumbLabel(text: formatClock(asset.durationSec))
              : ThumbLabel(icon: CloudThumbnail.iconFor(asset.kind)),
          onOpen: tap,
          menu: list
              ? PopupMenuButton<_AssetAction>(
                  tooltip: l10n.moreActions,
                  icon: const Icon(Icons.more_horiz),
                  onSelected: (a) => unawaited(_assetAction(asset, a)),
                  itemBuilder: menu,
                )
              : null,
        ),
      );
    }
    final c = context.mam;
    return ContextMenuRegion<_AssetAction>(
      items: menu,
      onSelected: (a) => unawaited(_assetAction(asset, a)),
      child: AssetCard(
        picture: CloudThumbnail(asset: asset, fit: BoxFit.contain),
        name: asset.name,
        onTap: tap,
        typeIcon: switch (asset.kind) {
          CloudMediaKind.video => LucideIcons.film,
          CloudMediaKind.image => LucideIcons.image,
          CloudMediaKind.audio => LucideIcons.music,
          CloudMediaKind.other => LucideIcons.fileText,
        },
        typeColor: c.ofType(asset.kind == CloudMediaKind.other ? 'doc' : asset.kind.name),
        facts: [
          if (asset.width > 0) '${asset.width}×${asset.height}',
          if (asset.fps > 0) '${asset.fps.toStringAsFixed(asset.fps == asset.fps.roundToDouble() ? 0 : 2)}p',
          if (asset.format.isNotEmpty) asset.format,
          if (asset.size > 0 && !asset.isVideo) formatBytes(asset.size),
        ].join(' · '),
        trailing: asset.ready
            ? (asset.created == null
                  ? null
                  : Text(MaterialLocalizations.of(context).formatShortMonthDay(asset.created!.toLocal())))
            : Text(l10n.cloudProcessing, style: TextStyle(color: c.cued)),
        tone: asset.ready ? AssetTone.ready : AssetTone.cued,
        toneLabel: asset.ready ? l10n.statusReady : l10n.cloudProcessing,
        flags: _flags(asset),
        duration: asset.durationSec > 0 ? formatClock(asset.durationSec) : null,
        resolution: resolutionClass(asset.width, asset.height),
        badges: [
          if (favorite) const FavoriteStar(),
          if (local)
            Tooltip(
              message: l10n.cloudOnThisDevice,
              child: const MediaChip(child: Icon(LucideIcons.laptop, size: 12)),
            ),
        ],
        menu: _desktop
            ? null
            : PopupMenuButton<_AssetAction>(
                tooltip: l10n.moreActions,
                icon: Icon(Icons.more_horiz, size: 18, color: c.fgMuted),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  minimumSize: const Size(32, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onSelected: (a) => unawaited(_assetAction(asset, a)),
                itemBuilder: menu,
              ),
      ),
    );
  }
}

class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({required this.path, required this.onOpen, this.onDrop});

  final List<CloudBin> path;
  final ValueChanged<int> onOpen;

  /// Items dropped on the crumb of the folder at a depth (0: the top; not the open one).
  final void Function(int depth, CloudDragItems items, bool copy)? onDrop;

  Widget _target(int depth, Widget crumb) => onDrop == null || depth == path.length
      ? crumb
      : CloudDropTarget(
          radius: 6,
          accepts: (items) => depth == 0 || (path[depth - 1].canWrite && !items.bins.contains(path[depth - 1].id)),
          onDrop: (items, copy) => onDrop!(depth, items, copy),
          child: crumb,
        );

  @override
  Widget build(BuildContext context) {
    if (path.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(context.gutter - Gap.sm, 0, context.gutter, Gap.sm),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _target(
              0,
              TextButton.icon(
                onPressed: () => onOpen(0),
                icon: const Icon(Icons.cloud_rounded, size: 18),
                label: Text(context.l10n.navCloud),
              ),
            ),
            for (final (i, bin) in path.indexed) ...[
              Icon(Icons.chevron_right_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
              _target(
                i + 1,
                TextButton(onPressed: i == path.length - 1 ? null : () => onOpen(i + 1), child: Text(bin.name)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The Finder / Files folder was added but is still off (a Mac asks the person to turn a
/// new one on): one line, with the way to turn it on.
class _DriveOffNotice extends ConsumerWidget {
  const _DriveOffNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drive = ref.watch(cloudDriveProvider);
    if (!drive.shown || drive.enabled) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final mobile = ref.watch(platformServicesProvider).isMobile;
    return Container(
      margin: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.sm),
      padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xs, Gap.xs, Gap.xs),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.folder_off_outlined, size: 18, color: theme.colorScheme.onSecondaryContainer),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              mobile ? l10n.cloudDriveOffFiles : l10n.cloudDriveOffFinder,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSecondaryContainer),
            ),
          ),
          TextButton(
            onPressed: () => unawaited(ref.read(cloudDriveProvider.notifier).openSettings()),
            child: Text(l10n.cloudDriveTurnOn),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action, this.details});
  final IconData icon;
  final String text;
  final Widget? action;

  /// Smaller, selectable lines under the text (what failed).
  final String? details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)),
            const SizedBox(height: Gap.md),
            Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            if (details?.isNotEmpty ?? false) ...[
              const SizedBox(height: Gap.xs),
              SelectableText(
                details!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
            if (action != null) ...[const SizedBox(height: Gap.lg), action!],
          ],
        ),
      ),
    );
  }
}
