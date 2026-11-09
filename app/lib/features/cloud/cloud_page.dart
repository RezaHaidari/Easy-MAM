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
import '../../domain/entities/video_item.dart';
import '../../shared/layout/breakpoints.dart';
import '../../domain/entities/app_settings.dart' show FileLayout;
import '../../shared/widgets/file_layout.dart';
import '../../shared/widgets/notice_banner.dart';
import '../../shared/widgets/page_header.dart';
import '../library/library_controller.dart';
import '../library/media_import.dart';
import 'cloud_account.dart';
import 'cloud_clipboard.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_api_features.dart';
import 'cloud_downloads.dart';
import 'cloud_drive.dart';
import 'cloud_folder.dart';
import 'cloud_uploads.dart';
import '../settings/settings_controller.dart';
import 'cloud_search.dart';
import 'widgets/cloud_diagnostics.dart';
import 'widgets/cloud_folder_tree.dart';
import 'widgets/cloud_search_bar.dart';
import 'widgets/cloud_share.dart';
import 'widgets/cloud_sign_in_view.dart';
import 'widgets/cloud_widgets.dart';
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

  void _open(CloudBin bin) => setState(() => _path.add(bin));

  void _up(int depth) => setState(() => _path.removeRange(depth, _path.length));

  Future<void> _upload({CloudBin? into}) async {
    final l10n = context.l10n;
    final router = GoRouter.of(context);
    final target = into ?? _path.lastOrNull;
    final pick = await pickMedia(context);
    if (pick.isEmpty || !mounted) return;
    var destination = target == null ? null : (target.id, target.name);
    destination ??= await pickCloudFolder(context, ref);
    if (destination == null || !mounted) return;
    final uploads = ref.read(cloudUploadsProvider.notifier);
    // Folders chosen: the photos and videos in them.
    final paths = <String>[];
    for (final path in pick.paths) {
      if (FileSystemEntity.isDirectorySync(path)) {
        paths.addAll(await LibraryController.mediaInFolder(path));
      } else {
        paths.add(path);
      }
    }
    await uploads.uploadFiles(paths, binId: destination.$1, binName: destination.$2);
    // Photos (phones and tablets): added to the library, then uploaded from there.
    if (pick.assets.isNotEmpty) {
      final library = ref.read(libraryProvider.notifier);
      await library.addAssets(pick.assets);
      final store = ref.read(libraryProvider).store;
      final items = [for (final a in pick.assets) ?store.byPath('${VideoItem.photosScheme}${a.id}')];
      await uploads.uploadItems(items, binId: destination.$1, binName: destination.$2);
    }
    final count = paths.length + pick.assets.length;
    if (!mounted || count == 0) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.cloudUploadStarted(count, destination.$2)),
        persist: false,
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: l10n.cloudShowUploads, onPressed: () => unawaited(router.push('/cloud/uploads'))),
      ),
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
          PageHeader(title: l10n.navCloud),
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
          PageHeader(
            title: l10n.navCloud,
            subtitle: [
              account.project?.name ?? '',
              if (quota != null && quota.capacityBytes != null)
                l10n.cloudStorageUsed(formatBytes(quota.usedBytes), formatBytes(quota.capacityBytes!)),
            ].where((s) => s.isNotEmpty).join(' · '),
            actions: [
              const CloudSearchField(),
              const UploadProgressChip(),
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
                          onSelect: (path) => setState(
                            () => _path
                              ..clear()
                              ..addAll(path),
                          ),
                          onAction: (path, action) => switch (action) {
                            CloudTreeAction.open => setState(
                              () => _path
                                ..clear()
                                ..addAll(path),
                            ),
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
                            _Breadcrumbs(path: _path, onOpen: _up),
                            Expanded(child: _content(folder)),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _DriveOffNotice(),
                      _Breadcrumbs(path: _path, onOpen: _up),
                      Expanded(child: _content(folder)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// The open folder's folders and files (or why there are none).
  Widget _content(CloudFolderState folder) {
    final l10n = context.l10n;
    final search = ref.watch(cloudSearchProvider);
    if (search.active) return _results(search);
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
      final compact = WindowSize.of(context).isCompact;
      final pad = context.gutter;
      final files = FileGridMetrics(_layout, c.maxWidth - 2 * pad, compact: compact, largeInfo: 64);
      final spacing = files.spacing;
      // Large icons: folders as compact cards, files as cards of about 240 pt.
      final large = _layout == FileLayout.large;
      final columns = large ? ((c.maxWidth - 2 * pad + spacing) / (240 + spacing)).floor().clamp(1, 8) : files.columns;
      final cards = large
          ? FileGridMetrics(FileLayout.large, c.maxWidth - 2 * pad, compact: compact, largeInfo: 64)
          : files;
      return NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 600) {
            onMore != null ? onMore() : unawaited(ref.read(cloudFolderProvider(_key).notifier).loadMore());
          }
          return false;
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (showFolders && folder.bins.isNotEmpty && !_sidebar)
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
                  itemCount: folder.bins.length,
                  itemBuilder: (context, i) => _folderTile(folder.bins[i]),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
              sliver: SliverGrid.builder(
                gridDelegate: cards.delegate,
                itemCount: folder.assets.length,
                itemBuilder: (context, i) => _assetCard(folder.assets[i]),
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
      );
    },
  );

  Widget _folderTile(CloudBin bin) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return ContextMenuRegion<_FolderAction>(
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
              onOpen: () => _open(bin),
              trailing: bin.canWrite
                  ? null
                  : Icon(Icons.lock_outline_rounded, size: 16, color: theme.colorScheme.onSurfaceVariant),
            )
          : Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _open(bin),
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
  Future<void> _guard(Future<void> Function() change) async {
    try {
      await change();
    } on CloudException catch (e) {
      if (mounted) _say(e.message);
    }
    if (mounted) refreshCloudFrom(ref);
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
        final target = await pickCloudFolder(context, ref, title: move ? l10n.cloudMoveTo : l10n.cloudCopyTo);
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

  Widget _assetCard(CloudAsset asset) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final local = _localItem(asset) != null;
    final details = [
      if (asset.format.isNotEmpty) asset.format,
      if (asset.durationSec > 0) formatClock(asset.durationSec),
      if (asset.width > 0) '${asset.width}×${asset.height}',
      if (asset.size > 0) formatBytes(asset.size),
    ].join(' · ');
    List<PopupMenuEntry<_AssetAction>> menu(BuildContext context) => [
      NativeMenuItem(value: _AssetAction.open, icon: Icons.open_in_new_rounded, label: l10n.open),
      NativeMenuItem(value: _AssetAction.share, icon: Icons.ios_share_rounded, label: l10n.shareLink),
      NativeMenu.divider,
      NativeMenuItem(value: _AssetAction.download, icon: Icons.download_rounded, label: l10n.downloadOriginal),
      if (asset.hasPreview)
        NativeMenuItem(
          value: _AssetAction.downloadPreview,
          icon: Icons.movie_filter_outlined,
          label: l10n.downloadPreview,
        ),
      if (!local)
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
          onOpen: () => _openAsset(asset),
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
    return ContextMenuRegion<_AssetAction>(
      items: menu,
      onSelected: (a) => unawaited(_assetAction(asset, a)),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openAsset(asset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CloudThumbnail(asset: asset),
                    Positioned(top: 8, left: 8, child: FileFlags(flags: _flags(asset))),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: asset.format.isNotEmpty
                          ? ThumbLabel(text: asset.format)
                          : ThumbLabel(icon: CloudThumbnail.iconFor(asset.kind)),
                    ),
                    if (asset.durationSec > 0)
                      Positioned(right: 8, bottom: 8, child: ThumbLabel(text: formatClock(asset.durationSec))),
                    if (local)
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Tooltip(
                          message: l10n.cloudOnThisDevice,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Icon(Icons.download_done_rounded, size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, 0),
                child: Text(
                  asset.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.md, 2, Gap.md, 0),
                child: Text(
                  asset.ready ? details : l10n.cloudProcessing,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({required this.path, required this.onOpen});

  final List<CloudBin> path;
  final ValueChanged<int> onOpen;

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
            TextButton.icon(
              onPressed: () => onOpen(0),
              icon: const Icon(Icons.cloud_rounded, size: 18),
              label: Text(context.l10n.navCloud),
            ),
            for (final (i, bin) in path.indexed) ...[
              Icon(Icons.chevron_right_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
              TextButton(onPressed: i == path.length - 1 ? null : () => onOpen(i + 1), child: Text(bin.name)),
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
