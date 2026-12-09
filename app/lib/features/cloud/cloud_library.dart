import 'dart:async';

import '../../shared/ui/strings.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../core/json.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/results/workspace.dart';
import '../bulk/csv_export.dart';
import '../../shared/ui/ui.dart';
import '../library/media_import.dart';
import 'cloud_account.dart';
import 'cloud_actions.dart';
import 'cloud_clipboard.dart';
import 'cloud_favorites.dart';
import 'cloud_folder.dart';
import 'cloud_folder_follow.dart';
import 'cloud_results.dart';
import 'metadata_copy.dart';
import 'upload_dialog.dart';
import '../../app/theme/mam_metrics.dart';
import 'widgets/cloud_share.dart';
import 'widgets/cloud_widgets.dart';
import 'widgets/library_dialogs.dart';
import 'widgets/paste_metadata_dialog.dart';

/// Where a folder's name is shown, so Rename edits it there (`RenameWhere`).
enum RenameWhere { tree, content, crumb }

/// A folder named in place, or a new one waiting for its name (`lib/folder-edit.ts`).
class FolderEdit {
  const FolderEdit({this.renaming, this.where, this.creating});

  final int? renaming;
  final RenameWhere? where;

  /// The folder a new folder is being made in (-1: the top level).
  final int? creating;

  int? renamingIn(RenameWhere w) => where == w ? renaming : null;
}

final folderEditProvider = NotifierProvider<_FolderEdit, FolderEdit>(_FolderEdit.new);

class _FolderEdit extends Notifier<FolderEdit> {
  @override
  FolderEdit build() => const FolderEdit();
  void rename(int id, RenameWhere where) => state = FolderEdit(renaming: id, where: where);
  void create(int parent) => state = FolderEdit(creating: parent);
  void stop() => state = const FolderEdit();
}

/// The folder open in the library (uploads and pastes go there).
final libraryScopeProvider = NotifierProvider<_Scope, CloudBin?>(_Scope.new);

class _Scope extends Notifier<CloudBin?> {
  @override
  CloudBin? build() => null;
  void set(CloudBin? b) => state = b;
}

/// Folders pinned to the start page (kept with the workspace preferences).
List<({int id, String name, String? color})> pinnedFolders(Workspace ws) => [
  for (final f in asJsonList(ws.json['pinned_folders']).map(asJsonMap))
    (id: (f['id'] as num?)?.toInt() ?? 0, name: '${f['name'] ?? ''}', color: f['color'] as String?),
];

/// "New folder", or "New folder 2" … when that name is taken here.
String newFolderName(String base, Iterable<String> taken) {
  final names = {for (final n in taken) n.toLowerCase()};
  if (!names.contains(base.toLowerCase())) return base;
  for (var i = 2; ; i++) {
    if (!names.contains('$base $i'.toLowerCase())) return '$base $i';
  }
}

/// Folder operations shared by the tree, the folder cards, the breadcrumb bar and the keys
/// (the web's `useFolderActions`).
class CloudFolderActions {
  CloudFolderActions(this.context, this.ref, {required this.open, this.currentBin});

  final BuildContext context;
  final WidgetRef ref;

  /// Opens a folder in the library.
  final void Function(CloudBin bin) open;
  final int? currentBin;

  CloudApi get _api => ref.read(cloudApiProvider);

  void _say(String message) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _run(String failure, Future<void> Function() job, {String? success}) async {
    try {
      await job();
      if (success != null) _say(success);
      return true;
    } on CloudException catch (e) {
      _say('$failure: ${e.message}');
      return false;
    } finally {
      if (context.mounted) refreshCloudFrom(ref);
    }
  }

  /// Project owners and admins manage folders (colours, settings).
  bool get canManage {
    final account = ref.read(cloudAccountProvider);
    return account.user?.isAdmin == true || const {'Owner', 'Admin'}.contains(account.project?.role);
  }

  Future<void> upload(CloudBin? into) async {
    // Desktops: the upload dialog (files, folders, a destination), as on the web.
    if (isDesktopPlatform) {
      await showUploadDialog(context, folder: into == null ? null : (into.id, into.name));
      return;
    }
    final pick = await pickMedia(context);
    if (pick.isEmpty || !context.mounted) return;
    await uploadPickToCloud(
      context,
      ProviderScope.containerOf(context),
      pick,
      into: into == null ? null : (into.id, into.name),
    );
  }

  /// A new folder, as in a desktop file browser: it appears in the folder that will hold
  /// it (opened first) with its name selected; Enter or a click elsewhere makes it.
  void create(CloudBin? parent) {
    if (parent != null && parent.id != currentBin) open(parent);
    ref.read(folderEditProvider.notifier).create(parent?.id ?? -1);
  }

  Future<void> commitCreate(int parent, String name) async {
    ref.read(folderEditProvider.notifier).stop();
    await _run(tr.libCouldNotCreateTheFolder, () => _api.createBin(name, parent: parent < 0 ? 0 : parent));
    ref.invalidate(cloudBinsProvider(parent < 0 ? null : parent));
  }

  void rename(CloudBin b, RenameWhere where) => ref.read(folderEditProvider.notifier).rename(b.id, where);

  Future<void> commitRename(CloudBin b, String name) async {
    ref.read(folderEditProvider.notifier).stop();
    if (name.isEmpty || name == b.name) return;
    await _run(tr.libCouldNotRenameTheFolder, () => _api.renameBin(b.id, name));
    ref.invalidate(cloudBinsProvider);
  }

  Future<void> remove(CloudBin b) async {
    final ok = await confirmAction(
      context,
      title: tr.libDeleteFolderN(b.name),
      message: tr.libTheFolderAndEverythingInIt,
      confirmLabel: tr.libDeleteFolder,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final done = await _run(
      tr.libCouldNotDeleteTheFolder,
      () => _api.deleteBin(b.id),
      success: tr.libFolderMovedToTheRecycleBin,
    );
    ref.invalidate(cloudBinsProvider);
    if (done && b.id == currentBin && context.mounted) {
      final parent = b.parentId;
      parent != null && parent > 0 ? open(CloudBin(id: parent, name: '')) : context.go('/library');
    }
  }

  Future<void> removeMany(List<CloudBin> bins) async {
    if (bins.isEmpty) return;
    if (bins.length == 1) return remove(bins.single);
    final ok = await confirmAction(
      context,
      title: tr.libDeleteNFolders(bins.length),
      message: tr.libTheFoldersAndEverythingInThem,
      confirmLabel: tr.libDeleteFolders,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await _run(tr.libCouldNotDeleteTheFolders, () async {
      for (final b in bins) {
        await _api.deleteBin(b.id);
      }
    }, success: tr.libNFoldersMovedToTheRecycle(bins.length));
    ref.invalidate(cloudBinsProvider);
  }

  void cut(CloudBin b) {
    ref.read(cloudClipboardProvider.notifier).put(bins: [b.id], cut: true, names: [b.name]);
    _say(tr.libCutFolderN(b.name));
  }

  void copy(CloudBin b) {
    ref.read(cloudClipboardProvider.notifier).put(bins: [b.id], cut: false, names: [b.name]);
    _say(tr.libCopiedFolderN(b.name));
  }

  Future<void> _moveOrCopy(CloudBin b, {required bool copy}) async {
    final target = await pickCloudFolder(
      context,
      ref,
      title: copy ? tr.libCopyNTo(b.name) : tr.libMoveNTo(b.name),
      confirmLabel: copy ? tr.libCopyHere : tr.libMoveHere,
    );
    if (target == null || !context.mounted || target.$1 == b.id) return;
    await _run(
      copy ? tr.libCouldNotCopyTheFolder : tr.libCouldNotMoveTheFolder,
      () => copy ? _api.copyBins([b.id], target.$1) : _api.moveBins([b.id], target.$1),
      success: copy ? tr.libCopiedToN(target.$2) : tr.libMovedToN(target.$2),
    );
    ref.invalidate(cloudBinsProvider);
  }

  /// Pastes the clipboard into [target].
  Future<void> paste(CloudBin target) async {
    final clip = ref.read(cloudClipboardProvider);
    if (clip.isEmpty) return;
    if (clip.bins.contains(target.id)) return _say(tr.libAFolderCannotBePastedInto);
    final what = clip.label;
    try {
      await ref.read(cloudClipboardProvider.notifier).paste(target.id);
      _say(clip.cut ? tr.libMovedWhatTo(what, target.name) : tr.libCopiedWhatTo(what, target.name));
    } on CloudException catch (e) {
      _say('${clip.cut ? tr.libCouldNotMove : tr.libCouldNotCopy}: ${e.message}');
    }
  }

  /// The paste dialog for every asset directly in [b] (it counts them first).
  Future<void> pasteMetadataInto(CloudBin b) => showPasteMetadata(
    context,
    ref,
    folder: b.name,
    load: () async {
      final first = await _api.assets(b.id, binName: b.name);
      final targets = [...first.assets];
      for (var page = 1; targets.length < first.total && page < 50; page++) {
        final more = await _api.assets(b.id, binName: b.name, page: page);
        if (more.assets.isEmpty) break;
        targets.addAll(more.assets);
      }
      return targets;
    },
  );

  Future<void> setColor(CloudBin b, String hex) async {
    await _run(tr.libCouldNotChangeTheColour, () => _api.setFolderColor(b.id, hex.isEmpty ? null : hex));
    ref.invalidate(cloudBinsProvider);
  }

  /// Bookmarks the folder (it then shows on the start page), or removes the bookmark.
  Future<void> toggleBookmark(CloudBin b) async {
    final bookmarks = ref.read(bookmarksProvider.notifier);
    final on = !bookmarks.folder(b.id);
    try {
      await bookmarks.setFolders([(id: b.id, name: b.name)], on);
      _say(on ? '${tr.browseNBookmarked(b.name)} ${tr.browseItShowsOnTheStartPage}' : tr.browseBookmarkOnNRemoved(b.name));
    } on BookmarkError {
      _say(on ? tr.browseCouldNotBookmark : tr.browseCouldNotRemoveTheBookmark);
    }
  }

  /// New files in a followed folder show under the bell and on the start page.
  void toggleFollow(CloudBin b) {
    final follows = ref.read(followsProvider.notifier);
    if (follows.has(b.id)) {
      follows.unfollow(b.id);
      _say(tr.browseNoLongerFollowingN(b.name));
    } else {
      follows.follow(b.id, b.name);
      _say('${tr.browseFollowingN(b.name)} ${tr.browseNewFilesInItWillShow}');
    }
  }

  void search(CloudBin b) => context.go('/search?bin=${b.id}');

  /// "Export as CSV": the folder's assets (up to 5000) in the CSV export.
  Future<void> exportFolderCsv(CloudBin b) async {
    try {
      final first = await _api.assets(b.id, binName: b.name);
      final assets = [...first.assets];
      for (var page = 1; assets.length < first.total && assets.length < 5000; page++) {
        final more = await _api.assets(b.id, binName: b.name, page: page);
        if (more.assets.isEmpty) break;
        assets.addAll(more.assets);
      }
      if (!context.mounted) return;
      await openCsvExport(context, ref, title: b.name, assets: assets.take(5000).toList());
    } on CloudException catch (e) {
      _say('${tr.browseCouldNotReadTheFolder}: ${e.message}');
    }
  }

  Future<void> copyLink(CloudBin b) async {
    await Clipboard.setData(ClipboardData(text: 'easymam://library/${b.id}'));
    _say(tr.libFolderLinkCopied);
  }

  List<MamMenuEntry> pasteEntry(CloudBin target) {
    final c = ref.read(cloudClipboardProvider);
    if (c.isEmpty) return const [];
    return [
      MamMenuItem(
        label: tr.libPasteN(c.label),
        icon: LucideIcons.clipboardPaste,
        shortcut: 'Ctrl+V',
        onSelect: () => unawaited(paste(target)),
      ),
    ];
  }

  List<MamMenuEntry> _settingsEntries(CloudBin b) => [
    MamMenuItem(
      label: tr.libGeneralOptions,
      icon: LucideIcons.settings2,
      onSelect: () => unawaited(showFolderSettings(context, id: b.id, name: b.name)),
    ),
    MamMenuItem(
      label: tr.libFileProcessing,
      icon: LucideIcons.slidersHorizontal,
      onSelect: () => unawaited(showFolderSettings(context, id: b.id, name: b.name, tab: 'processing')),
    ),
    MamMenuItem(
      label: tr.libPermissions,
      icon: LucideIcons.keyRound,
      onSelect: () => unawaited(showFolderSettings(context, id: b.id, name: b.name, tab: 'permissions')),
    ),
  ];

  List<MamMenuEntry> _colorEntries(CloudBin b) => [
    for (final (hex, name) in webFolderColors)
      MamMenuItem(
        label: name,
        swatch: parseHexColor(hex) ?? const Color(0xFFFF9F0A),
        checked: (b.color ?? '') == hex,
        onSelect: () => unawaited(setColor(b, hex)),
      ),
  ];

  /// A folder's menu; [where] is where its name is shown, so Rename edits it there.
  List<MamMenuEntry> menu(CloudBin b, RenameWhere where) {
    if (MediaQuery.sizeOf(context).width < 600) return _phoneMenu(b, where);
    final pinned = ref.read(bookmarksProvider.notifier).folder(b.id);
    return [
      MamMenuItem(label: tr.libOpen, icon: LucideIcons.folder, shortcut: 'Enter', onSelect: () => open(b)),
      MamMenuItem(
        label: tr.libShareLink,
        icon: LucideIcons.link2,
        onSelect: () => unawaited(shareCloudItem(context, id: b.id, folder: true, name: b.name)),
      ),
      MamMenuItem(label: tr.libSearchInThisFolder, icon: LucideIcons.search, onSelect: () => search(b)),
      MamMenuItem(
        label: context.l10n.contactSheetTitle,
        icon: LucideIcons.fileImage,
        onSelect: () => context.go('/contact-sheet?bin=${b.id}'),
      ),
      MamMenuItem(
        label: tr.seqPlayAsSequence,
        icon: LucideIcons.clapperboard,
        onSelect: () => unawaited(context.push('/sequence?bin=${b.id}')),
      ),
      MamMenuItem(
        label: tr.browseExportAsCsv,
        icon: LucideIcons.fileSpreadsheet,
        onSelect: () => unawaited(exportFolderCsv(b)),
      ),
      MamMenuItem(
        label: pinned ? tr.browseRemoveBookmark : tr.browseBookmark,
        icon: pinned ? LucideIcons.bookmarkMinus : LucideIcons.bookmark,
        onSelect: () => unawaited(toggleBookmark(b)),
      ),
      if (ref.read(followsProvider).any((f) => f.id == b.id))
        MamMenuItem(label: tr.browseUnfollow, icon: LucideIcons.bellOff, onSelect: () => toggleFollow(b))
      else
        MamMenuItem(label: tr.browseFollowNewFiles, icon: LucideIcons.bellPlus, onSelect: () => toggleFollow(b)),
      const MamMenuSeparator(),
      MamMenuItem(label: tr.libNewFolderInside, icon: LucideIcons.folderPlus, onSelect: () => create(b)),
      MamMenuItem(label: tr.libUploadHere, icon: LucideIcons.upload, onSelect: () => unawaited(upload(b))),
      ...pasteEntry(b),
      pasteMetadataEntry(
        ref.read(copiedMetadataProvider),
        () => unawaited(pasteMetadataInto(b)),
        label: tr.libPasteMetadataOntoItsAssets,
      ),
      const MamMenuSeparator(),
      MamMenuItem(label: tr.libRename, icon: LucideIcons.pencil, shortcut: 'F2', onSelect: () => rename(b, where)),
      MamMenuItem(label: tr.libCut, icon: LucideIcons.scissors, shortcut: 'Ctrl+X', onSelect: () => cut(b)),
      MamMenuItem(label: tr.libCopyForPasting, icon: LucideIcons.files, shortcut: 'Ctrl+C', onSelect: () => copy(b)),
      MamMenuItem(
        label: tr.libMoveTo,
        icon: LucideIcons.folderInput,
        onSelect: () => unawaited(_moveOrCopy(b, copy: false)),
      ),
      MamMenuItem(label: tr.libCopyTo, icon: LucideIcons.files, onSelect: () => unawaited(_moveOrCopy(b, copy: true))),
      MamSubmenu(
        label: tr.libCopy,
        icon: LucideIcons.copy,
        items: [
          MamMenuItem(
            label: tr.libName,
            icon: LucideIcons.type,
            onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: b.name))),
          ),
          MamMenuItem(label: tr.libLink, icon: LucideIcons.link2, onSelect: () => unawaited(copyLink(b))),
        ],
      ),
      if (canManage) ...[
        MamSubmenu(label: tr.libColour, icon: LucideIcons.palette, items: _colorEntries(b)),
        const MamMenuSeparator(),
        // Queues jobs for the folder's files with its File processing preset.
        MamMenuItem(
          label: tr.browseTranscodeFolder,
          icon: LucideIcons.repeat2,
          onSelect: () => unawaited(showTranscodeFolder(context, id: b.id, name: b.name)),
        ),
        MamSubmenu(label: tr.libFolderSettings, icon: LucideIcons.settings2, items: _settingsEntries(b)),
      ],
      const MamMenuSeparator(),
      MamMenuItem(
        label: tr.libDeleteFolder,
        icon: LucideIcons.trash2,
        danger: true,
        shortcut: 'Del',
        onSelect: () => unawaited(remove(b)),
      ),
    ];
  }

  /// A phone's folder menu: the everyday actions, then Organize and More, then Delete, so the
  /// action sheet stays short (the same actions as [menu]).
  List<MamMenuEntry> _phoneMenu(CloudBin b, RenameWhere where) {
    final pinned = ref.read(bookmarksProvider.notifier).folder(b.id);
    final copied = ref.read(copiedMetadataProvider);
    final following = ref.read(followsProvider).any((f) => f.id == b.id);
    return [
      MamMenuItem(label: tr.libOpen, icon: LucideIcons.folder, onSelect: () => open(b)),
      MamMenuItem(label: tr.libUploadHere, icon: LucideIcons.upload, onSelect: () => unawaited(upload(b))),
      MamMenuItem(label: tr.libNewFolder, icon: LucideIcons.folderPlus, onSelect: () => create(b)),
      ...pasteEntry(b),
      MamMenuItem(
        label: tr.libShareLink,
        icon: LucideIcons.link2,
        onSelect: () => unawaited(shareCloudItem(context, id: b.id, folder: true, name: b.name)),
      ),
      MamMenuItem(label: tr.libSearchInThisFolder, icon: LucideIcons.search, onSelect: () => search(b)),
      MamSubmenu(
        label: tr.libOrganize,
        icon: LucideIcons.folderCog,
        items: [
          MamMenuItem(label: tr.libRename, icon: LucideIcons.pencil, onSelect: () => rename(b, where)),
          MamMenuItem(
            label: tr.libMoveTo,
            icon: LucideIcons.folderInput,
            onSelect: () => unawaited(_moveOrCopy(b, copy: false)),
          ),
          MamMenuItem(label: tr.libCopyTo, icon: LucideIcons.files, onSelect: () => unawaited(_moveOrCopy(b, copy: true))),
          MamMenuItem(label: tr.libCut, icon: LucideIcons.scissors, onSelect: () => cut(b)),
          MamMenuItem(label: tr.libCopyForPasting, icon: LucideIcons.copy, onSelect: () => copy(b)),
          MamMenuItem(label: tr.libCopyFolderLink, icon: LucideIcons.link2, onSelect: () => unawaited(copyLink(b))),
          if (canManage) MamSubmenu(label: tr.libColour, icon: LucideIcons.palette, items: _colorEntries(b)),
        ],
      ),
      MamSubmenu(
        label: tr.browseMore,
        icon: LucideIcons.moreHorizontal,
        items: [
          MamMenuItem(
            label: pinned ? tr.browseRemoveBookmark : tr.browseBookmark,
            icon: pinned ? LucideIcons.bookmarkMinus : LucideIcons.bookmark,
            onSelect: () => unawaited(toggleBookmark(b)),
          ),
          MamMenuItem(
            label: following ? tr.browseUnfollow : tr.browseFollowNewFiles,
            icon: following ? LucideIcons.bellOff : LucideIcons.bellPlus,
            onSelect: () => toggleFollow(b),
          ),
          MamMenuItem(
            label: context.l10n.contactSheetTitle,
            icon: LucideIcons.fileImage,
            onSelect: () => context.go('/contact-sheet?bin=${b.id}'),
          ),
          MamMenuItem(
            label: tr.seqPlayAsSequence,
            icon: LucideIcons.clapperboard,
            onSelect: () => unawaited(context.push('/sequence?bin=${b.id}')),
          ),
          MamMenuItem(
            label: tr.browseExportAsCsv,
            icon: LucideIcons.fileSpreadsheet,
            onSelect: () => unawaited(exportFolderCsv(b)),
          ),
          if (copied != null)
            pasteMetadataEntry(copied, () => unawaited(pasteMetadataInto(b)), label: tr.libPasteMetadataOntoItsAssets),
          if (canManage) ...[
            MamMenuItem(
              label: tr.browseTranscodeFolder,
              icon: LucideIcons.repeat2,
              onSelect: () => unawaited(showTranscodeFolder(context, id: b.id, name: b.name)),
            ),
            MamSubmenu(label: tr.libFolderSettings, icon: LucideIcons.settings2, items: _settingsEntries(b)),
          ],
        ],
      ),
      MamMenuItem(label: tr.libDeleteFolder, icon: LucideIcons.trash2, danger: true, onSelect: () => unawaited(remove(b))),
    ];
  }

  /// A right-click on empty space in [current] (or the top level), around the view's own
  /// [view] entries.
  List<MamMenuEntry> backgroundMenu(CloudBin? current, [List<MamMenuEntry> view = const []]) => [
    MamMenuItem(
      label: current != null ? tr.libNewFolder : tr.libNewTopLevelFolder,
      icon: LucideIcons.folderPlus,
      onSelect: () => create(current),
    ),
    if (current != null) ...[
      MamMenuItem(
        label: tr.libUploadFilesHere,
        icon: LucideIcons.upload,
        shortcut: 'Ctrl+U',
        onSelect: () => unawaited(upload(current)),
      ),
      ...pasteEntry(current),
    ],
    if (view.isNotEmpty) ...[const MamMenuSeparator(), ...view],
    const MamMenuSeparator(),
    MamMenuItem(label: tr.libRefresh, icon: LucideIcons.refreshCw, onSelect: () => refreshCloudFrom(ref)),
    if (current != null) ...[
      MamMenuItem(label: tr.libSearchInThisFolder, icon: LucideIcons.search, onSelect: () => search(current)),
      MamMenuItem(label: tr.libCopyFolderLink, icon: LucideIcons.link2, onSelect: () => unawaited(copyLink(current))),
      if (canManage) ...[
        const MamMenuSeparator(),
        MamSubmenu(label: tr.libFolderSettings, icon: LucideIcons.settings2, items: _settingsEntries(current)),
      ],
    ],
  ];
}
