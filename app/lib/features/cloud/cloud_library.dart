import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/json.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/results/workspace.dart';
import '../../shared/ui/ui.dart';
import '../library/media_import.dart';
import 'cloud_account.dart';
import 'cloud_actions.dart';
import 'cloud_clipboard.dart';
import 'cloud_folder.dart';
import 'cloud_results.dart';
import 'widgets/cloud_share.dart';
import 'widgets/cloud_widgets.dart';
import 'widgets/library_dialogs.dart';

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
    final pick = await pickMedia(context);
    if (pick.isEmpty || !context.mounted) return;
    await uploadPickToCloud(context, ProviderScope.containerOf(context), pick, into: into == null ? null : (into.id, into.name));
  }

  /// A new folder, as in a desktop file browser: it appears in the folder that will hold
  /// it (opened first) with its name selected; Enter or a click elsewhere makes it.
  void create(CloudBin? parent) {
    if (parent != null && parent.id != currentBin) open(parent);
    ref.read(folderEditProvider.notifier).create(parent?.id ?? -1);
  }

  Future<void> commitCreate(int parent, String name) async {
    ref.read(folderEditProvider.notifier).stop();
    await _run('Could not create the folder', () => _api.createBin(name, parent: parent < 0 ? 0 : parent));
    ref.invalidate(cloudBinsProvider(parent < 0 ? null : parent));
  }

  void rename(CloudBin b, RenameWhere where) => ref.read(folderEditProvider.notifier).rename(b.id, where);

  Future<void> commitRename(CloudBin b, String name) async {
    ref.read(folderEditProvider.notifier).stop();
    if (name.isEmpty || name == b.name) return;
    await _run('Could not rename the folder', () => _api.renameBin(b.id, name));
    ref.invalidate(cloudBinsProvider);
  }

  Future<void> remove(CloudBin b) async {
    final ok = await confirmAction(
      context,
      title: 'Delete folder “${b.name}”?',
      message: 'The folder and everything in it move to the recycle bin.',
      confirmLabel: 'Delete folder',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final done = await _run('Could not delete the folder', () => _api.deleteBin(b.id), success: 'Folder moved to the recycle bin');
    ref.invalidate(cloudBinsProvider);
    if (done && b.id == currentBin && context.mounted) {
      final parent = b.parentId;
      parent != null && parent > 0 ? open(CloudBin(id: parent, name: '')) : context.go('/cloud');
    }
  }

  Future<void> removeMany(List<CloudBin> bins) async {
    if (bins.isEmpty) return;
    if (bins.length == 1) return remove(bins.single);
    final ok = await confirmAction(
      context,
      title: 'Delete ${bins.length} folders?',
      message: 'The folders and everything in them move to the recycle bin.',
      confirmLabel: 'Delete folders',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await _run('Could not delete the folders', () async {
      for (final b in bins) {
        await _api.deleteBin(b.id);
      }
    }, success: '${bins.length} folders moved to the recycle bin');
    ref.invalidate(cloudBinsProvider);
  }

  void cut(CloudBin b) {
    ref.read(cloudClipboardProvider.notifier).put(bins: [b.id], cut: true, names: [b.name]);
    _say('Cut folder “${b.name}”');
  }

  void copy(CloudBin b) {
    ref.read(cloudClipboardProvider.notifier).put(bins: [b.id], cut: false, names: [b.name]);
    _say('Copied folder “${b.name}”');
  }

  Future<void> _moveOrCopy(CloudBin b, {required bool copy}) async {
    final target = await pickCloudFolder(
      context,
      ref,
      title: copy ? 'Copy “${b.name}” to' : 'Move “${b.name}” to',
      confirmLabel: copy ? 'Copy here' : 'Move here',
    );
    if (target == null || !context.mounted || target.$1 == b.id) return;
    await _run(
      copy ? 'Could not copy the folder' : 'Could not move the folder',
      () => copy ? _api.copyBins([b.id], target.$1) : _api.moveBins([b.id], target.$1),
      success: '${copy ? 'Copied' : 'Moved'} to ${target.$2}',
    );
    ref.invalidate(cloudBinsProvider);
  }

  /// Pastes the clipboard into [target].
  Future<void> paste(CloudBin target) async {
    final clip = ref.read(cloudClipboardProvider);
    if (clip.isEmpty) return;
    if (clip.bins.contains(target.id)) return _say('A folder cannot be pasted into itself');
    final what = clip.label;
    try {
      await ref.read(cloudClipboardProvider.notifier).paste(target.id);
      _say('${clip.cut ? 'Moved' : 'Copied'} $what to ${target.name}');
    } on CloudException catch (e) {
      _say('${clip.cut ? 'Could not move' : 'Could not copy'}: ${e.message}');
    }
  }

  /// The copied metadata onto every asset directly in [b] (after confirming how many).
  Future<void> pasteMetadataInto(CloudBin b, int? group) async {
    try {
      final first = await _api.assets(b.id, binName: b.name);
      final targets = [...first.assets];
      for (var page = 1; targets.length < first.total && page < 50; page++) {
        final more = await _api.assets(b.id, binName: b.name, page: page);
        if (more.assets.isEmpty) break;
        targets.addAll(more.assets);
      }
      if (!context.mounted) return;
      if (targets.isEmpty) return _say('“${b.name}” has no assets');
      final ok = await confirmAction(
        context,
        title: 'Paste metadata onto ${targets.length} assets in “${b.name}”?',
        message: 'Fields that have a value in the copied metadata are filled in; other fields are kept. Subfolders are not changed.',
        confirmLabel: 'Paste metadata',
      );
      if (!ok || !context.mounted) return;
      await CloudResultActions(context, ref).pasteMetadata(targets, group);
    } on CloudException catch (e) {
      _say('Could not paste metadata: ${e.message}');
    }
  }

  Future<void> setColor(CloudBin b, String hex) async {
    await _run('Could not change the colour', () => _api.setFolderColor(b.id, hex.isEmpty ? null : hex));
    ref.invalidate(cloudBinsProvider);
  }

  void togglePin(CloudBin b) {
    final ws = ref.read(workspaceProvider);
    final pins = asJsonList(ws.json['pinned_folders']).map(asJsonMap).toList();
    final on = !pins.any((f) => f['id'] == b.id);
    final next = on ? [...pins, {'id': b.id, 'name': b.name, 'color': ?b.color}] : pins.where((f) => f['id'] != b.id).toList();
    unawaited(ref.setWorkspace({'pinned_folders': next}));
    _say(on ? '“${b.name}” pinned to the start page' : '“${b.name}” unpinned');
  }

  void search(CloudBin b) => context.go(Uri(path: '/search', queryParameters: {'bin': '${b.id}', 'binName': b.name}).toString());

  Future<void> copyLink(CloudBin b) async {
    await Clipboard.setData(ClipboardData(text: 'easymam://library/${b.id}'));
    _say('Folder link copied');
  }

  List<MamMenuEntry> pasteEntry(CloudBin target) {
    final c = ref.read(cloudClipboardProvider);
    if (c.isEmpty) return const [];
    return [
      MamMenuItem(label: 'Paste ${c.label}', icon: LucideIcons.clipboardPaste, shortcut: 'Ctrl+V', onSelect: () => unawaited(paste(target))),
    ];
  }

  List<MamMenuEntry> _settingsEntries(CloudBin b) => [
    MamMenuItem(label: 'General options', icon: LucideIcons.settings2, onSelect: () => unawaited(showFolderSettings(context, id: b.id, name: b.name))),
    MamMenuItem(
      label: 'File processing',
      icon: LucideIcons.slidersHorizontal,
      onSelect: () => unawaited(showFolderSettings(context, id: b.id, name: b.name, tab: 'processing')),
    ),
    MamMenuItem(
      label: 'Transcode',
      icon: LucideIcons.slidersHorizontal,
      onSelect: () => unawaited(showFolderSettings(context, id: b.id, name: b.name, tab: 'processing')),
    ),
    MamMenuItem(
      label: 'Permissions',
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
    final pinned = pinnedFolders(ref.read(workspaceProvider)).any((f) => f.id == b.id);
    return [
      MamMenuItem(label: 'Open', icon: LucideIcons.folder, shortcut: 'Enter', onSelect: () => open(b)),
      MamMenuItem(
        label: 'Share link',
        icon: LucideIcons.link2,
        onSelect: () => unawaited(shareCloudItem(context, id: b.id, folder: true, name: b.name)),
      ),
      MamMenuItem(label: 'Search in this folder', icon: LucideIcons.search, onSelect: () => search(b)),
      MamMenuItem(
        label: pinned ? 'Unpin from start page' : 'Pin to start page',
        icon: pinned ? LucideIcons.pinOff : LucideIcons.pin,
        onSelect: () => togglePin(b),
      ),
      const MamMenuSeparator(),
      MamMenuItem(label: 'New folder inside', icon: LucideIcons.folderPlus, onSelect: () => create(b)),
      MamMenuItem(label: 'Upload here', icon: LucideIcons.upload, onSelect: () => unawaited(upload(b))),
      ...pasteEntry(b),
      pasteMetadataEntry(
        ref.read(copiedMetadataProvider),
        (group) => unawaited(pasteMetadataInto(b, group)),
        label: 'Paste metadata onto its assets',
      ),
      const MamMenuSeparator(),
      MamMenuItem(label: 'Rename', icon: LucideIcons.pencil, shortcut: 'F2', onSelect: () => rename(b, where)),
      MamMenuItem(label: 'Cut', icon: LucideIcons.scissors, shortcut: 'Ctrl+X', onSelect: () => cut(b)),
      MamMenuItem(label: 'Copy for pasting', icon: LucideIcons.files, shortcut: 'Ctrl+C', onSelect: () => copy(b)),
      MamMenuItem(label: 'Move to', icon: LucideIcons.folderInput, onSelect: () => unawaited(_moveOrCopy(b, copy: false))),
      MamMenuItem(label: 'Copy to', icon: LucideIcons.files, onSelect: () => unawaited(_moveOrCopy(b, copy: true))),
      MamSubmenu(
        label: 'Copy',
        icon: LucideIcons.copy,
        items: [
          MamMenuItem(label: 'Name', onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: b.name)))),
          MamMenuItem(label: 'Link', icon: LucideIcons.link2, onSelect: () => unawaited(copyLink(b))),
        ],
      ),
      if (canManage) ...[
        MamSubmenu(label: 'Colour', icon: LucideIcons.palette, items: _colorEntries(b)),
        const MamMenuSeparator(),
        MamSubmenu(label: 'Folder settings', icon: LucideIcons.settings2, items: _settingsEntries(b)),
      ],
      const MamMenuSeparator(),
      MamMenuItem(label: 'Delete folder', icon: LucideIcons.trash2, danger: true, shortcut: 'Del', onSelect: () => unawaited(remove(b))),
    ];
  }

  /// A right-click on empty space in [current] (or the top level), around the view's own
  /// [view] entries.
  List<MamMenuEntry> backgroundMenu(CloudBin? current, [List<MamMenuEntry> view = const []]) => [
    MamMenuItem(label: current != null ? 'New folder' : 'New top-level folder', icon: LucideIcons.folderPlus, onSelect: () => create(current)),
    if (current != null) ...[
      MamMenuItem(label: 'Upload files here', icon: LucideIcons.upload, shortcut: 'Ctrl+U', onSelect: () => unawaited(upload(current))),
      ...pasteEntry(current),
    ],
    if (view.isNotEmpty) ...[const MamMenuSeparator(), ...view],
    const MamMenuSeparator(),
    MamMenuItem(label: 'Refresh', icon: LucideIcons.refreshCw, onSelect: () => refreshCloudFrom(ref)),
    if (current != null) ...[
      MamMenuItem(label: 'Search in this folder', icon: LucideIcons.search, onSelect: () => search(current)),
      MamMenuItem(label: 'Copy folder link', icon: LucideIcons.link2, onSelect: () => unawaited(copyLink(current))),
      if (canManage) ...[
        const MamMenuSeparator(),
        MamSubmenu(label: 'Folder settings', icon: LucideIcons.settings2, items: _settingsEntries(current)),
      ],
    ],
  ];
}
