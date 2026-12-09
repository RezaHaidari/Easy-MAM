import 'dart:async';
import 'dart:math' as math;

import '../../shared/ui/strings.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_folders.dart';
import '../../data/cloud/cloud_api_library.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/layout/compact_panel.dart';
import '../../shared/layout/navigation.dart' show libraryPlaceProvider, localLibraryProvider;
import '../../shared/ui/lucide_glyph.dart';
import '../../shared/ui/results/folder_items.dart';
import '../../shared/ui/results/library_options.dart';
import '../../shared/ui/results/preview_panel.dart' show ToolIcon;
import '../../shared/ui/results/result_asset.dart' show relativeAge;
import '../../shared/ui/results/result_cards.dart' show folderCardHeight, formatBytesWeb;
import '../../shared/ui/inline_name.dart';
import '../../shared/ui/results/results_view.dart';
import '../../shared/ui/results/selection.dart';
import '../../shared/ui/results/workspace.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/notice_banner.dart';
import '../../shared/widgets/page_header.dart';
import 'cloud_account.dart';
import 'cloud_clipboard.dart';
import 'cloud_drag.dart';
import 'cloud_drive.dart';
import 'cloud_folder.dart';
import 'cloud_library.dart';
import 'cloud_results.dart';
import 'cloud_uploads.dart';
import 'widgets/cloud_diagnostics.dart';
import 'widgets/cloud_sign_in_view.dart';
import '../../shared/layout/upload_button.dart';
import 'widgets/library_dialogs.dart';
import 'widgets/library_options.dart';
import 'widgets/library_shortcuts.dart';
import 'widgets/upload_cards.dart';
import 'widgets/library_tree.dart';

/// The library opens a folder once per run (the first one, or the last one used, per Library
/// options); after that, "Library" is the top level.
var _firstFolderOpened = false;

/// The cloud library (`library/library-page.tsx`): the folder tree beside a breadcrumb bar
/// and the open folder's folders and files in the shared results view.
class CloudPage extends ConsumerStatefulWidget {
  const CloudPage({super.key});

  @override
  ConsumerState<CloudPage> createState() => _CloudPageState();
}

class _CloudPageState extends ConsumerState<CloudPage> {
  /// The open folder (null: the top level) and its path from the top (null while loading),
  /// both from the address (`/library?bin=&sel=`).
  int? _bin;
  List<CloudBin>? _path;

  /// The asset to select and reveal in the open folder (`sel`, "Show in folder").
  int? _sel;

  /// A path already known for the folder about to open (it was opened from the one on screen).
  (int, List<CloudBin>)? _known;

  /// The asset picked in the open folder, remembered with it.
  int? _picked;

  CloudBin? get _current => _path?.lastOrNull;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final params = GoRouterState.of(context).uri.queryParameters;
    final raw = int.tryParse(params['bin'] ?? '');
    final bin = raw != null && raw > 0 ? raw : null;
    final sel = int.tryParse(params['sel'] ?? '');
    if (bin == _bin && _path != null) {
      if (sel != null && sel != _sel) setState(() => _sel = sel);
      return;
    }
    _show(bin, sel);
  }

  void _show(int? bin, int? sel) {
    if (bin != null) {
      _firstFolderOpened = true;
      // Remembered for "When the library opens: the last folder I used".
      if (ref.read(libraryOptionsProvider).lastBin != bin) {
        Future.microtask(() {
          if (mounted) unawaited(ref.setLibraryOptions((o) => o.copyWith(lastBin: bin)));
        });
      }
    }
    final known = _known != null && _known!.$1 == bin ? _known!.$2 : null;
    _known = null;
    _bin = bin;
    _sel = sel;
    _picked = sel;
    _path = bin == null ? const [] : known;
    // A new folder waits only in the folder it was started in: going elsewhere drops it.
    final edit = ref.read(folderEditProvider);
    if (edit.creating != null && edit.creating != (bin ?? -1)) {
      Future.microtask(() => ref.read(folderEditProvider.notifier).stop());
    }
    Future.microtask(() {
      if (mounted && _bin == bin) ref.read(libraryScopeProvider.notifier).set(_current);
    });
    if (bin != null && known == null) unawaited(_loadPath(bin));
  }

  Future<void> _loadPath(int id) async {
    try {
      final path = await ref.read(cloudApiProvider).folderPath(id);
      if (mounted && _bin == id) {
        setState(() => _path = path);
        ref.read(libraryScopeProvider.notifier).set(path.lastOrNull);
      }
    } on Object {
      if (mounted && _bin == id) setState(() => _path = const []);
    }
  }

  /// Opens [b]: its path follows from the one on screen when it is inside it.
  void _open(CloudBin b) {
    final path = _path;
    final at = path?.indexWhere((x) => x.id == b.parentId) ?? -1;
    final known = b.parentId == null || b.parentId == 0
        ? [b]
        : at >= 0
        ? [...path!.take(at + 1), b]
        : (path != null && _bin != null && b.parentId == _bin ? [...path, b] : null);
    if (known != null) _known = (b.id, known);
    context.go('/library?bin=${b.id}');
  }

  void _top() => context.go('/library');

  /// Up one folder: to the one around the open folder, or the top level from a top-level one.
  void _up() {
    final path = _path;
    if (path == null || path.length < 2) return _top();
    final parent = path[path.length - 2];
    _known = (parent.id, path.sublist(0, path.length - 1));
    context.go('/library?bin=${parent.id}');
  }

  /// Remembers the folder and its selected asset: "Library" in the navigation comes back here.
  void _remember(int? asset) {
    final bin = _bin;
    if (bin == null || asset == _picked) return;
    _picked = asset;
    ref.read(libraryPlaceProvider.notifier).visit('/library?bin=$bin${asset != null ? '&sel=$asset' : ''}');
  }

  CloudFolderActions _actions() => CloudFolderActions(context, ref, open: _open, currentBin: _bin);

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(cloudAccountProvider);
    if (!account.signedIn) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(title: ref.watch(localLibraryProvider) ? context.l10n.navCloud : context.l10n.navLibrary),
          const Expanded(child: CloudSignInView()),
        ],
      );
    }
    // First visit: open the first top-level folder, as a file browser does, or the last folder
    // used, or stay on the top level (Library options).
    if (!_firstFolderOpened && _bin == null) {
      final top = ref.watch(cloudBinsProvider(null));
      if (top case AsyncData(:final value)) {
        _firstFolderOpened = true;
        final o = ref.read(libraryOptionsProvider);
        final last = o.start == LibraryStart.last ? o.lastBin : null;
        if (o.start != LibraryStart.top &&
            (last != null || value.isNotEmpty) &&
            ref.read(folderEditProvider).creating != -1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            // Only while the Library is still what is on screen (not after going elsewhere).
            final now = GoRouter.of(context).routeInformationProvider.value.uri;
            if (mounted && _bin == null && now.path == '/library' && now.queryParameters['bin'] == null) {
              if (last != null) {
                context.go('/library?bin=$last');
              } else {
                _open(value.first);
              }
            }
          });
        }
      }
    }
    // The tree is docked only on desktops (1280 px and wider); a sheet below.
    final desktop = context.breakpoint == Breakpoint.desktop;
    final treeOpen = ref.watch(libraryOptionsProvider.select((o) => o.tree));
    final edit = ref.watch(folderEditProvider);
    final actions = _actions();
    final quota = account.quota;
    final narrow = CompactPanelHost.compactToolbar(context);
    final breadcrumbs = _Breadcrumbs(
      path: _path,
      bin: _bin,
      treeActive: desktop && treeOpen,
      onTree: () => desktop
          ? unawaited(ref.setLibraryOptions((o) => o.copyWith(tree: !treeOpen)))
          : unawaited(_treeSheet()),
      onTop: _top,
      onOpen: _open,
      actions: actions,
      renaming: edit.renamingIn(RenameWhere.crumb),
      onDrop: (items, b) => unawaited(_transfer(items, b, copy: CloudDragItems.copying)),
    );

    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The top bar's Upload goes into the folder open here (the web's upload scope).
        UploadScope(folder: _current == null ? null : (_current!.id, _current!.name), child: const SizedBox()),
        if (!narrow) breadcrumbs else if (_bin == null) CompactToolbar(leading: breadcrumbs),
        const _DriveOffNotice(),
        if (quota != null && !quota.canUpload)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: NoticeBanner(tone: NoticeTone.warning, message: context.l10n.cloudCannotUpload),
          ),
        Expanded(
          child: _bin == null
              ? _RootFolders(actions: actions, onOpen: _open)
              : _FolderContents(
                  key: ValueKey(_bin),
                  heading: narrow ? breadcrumbs : null,
                  bin: _bin!,
                  current: _current,
                  actions: actions,
                  onOpen: _open,
                  reveal: _sel == null ? null : 'a$_sel:0',
                  onTransfer: _transfer,
                  onPicked: _remember,
                ),
        ),
      ],
    );

    // The device's Back (Android) climbs out of folders one at a time, as a file browser does;
    // only at the top level does it leave the Library.
    return PopScope(
      canPop: _bin == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _up();
      },
      child: CallbackShortcuts(
      bindings: {
        primaryShortcut(LogicalKeyboardKey.keyV): () {
          final current = _current;
          if (current != null && !ref.read(cloudClipboardProvider).isEmpty) unawaited(actions.paste(current));
        },
        libraryOptionsKey: () => unawaited(showLibraryOptions(context, bin: _bin, folderName: _current?.name)),
      },
      child: desktop && treeOpen
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 288,
                  decoration: BoxDecoration(
                    color: context.mam.surface1,
                    border: BorderDirectional(end: BorderSide(color: context.mam.line)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: context.mam.line)),
                        ),
                        child: Row(
                          children: [
                            LucideIcon(LucideGlyph.folderTree, size: 12, color: context.mam.fgFaint),
                            const SizedBox(width: 6),
                            Text(tr.libFolders, style: MamType.label(context)),
                          ],
                        ),
                      ),
                      Expanded(child: _tree(actions, edit)),
                    ],
                  ),
                ),
                Expanded(child: page),
              ],
            )
          : page,
      ),
    );
  }

  /// The Bookmarks and Today rows over the folder tree; [onNavigate] closes the sheet.
  Widget _tree(CloudFolderActions actions, FolderEdit edit, {VoidCallback? onNavigate}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LibraryShortcuts(onNavigate: onNavigate),
      Expanded(
        child: LibraryTree(
          selected: _bin,
          expanded: _path == null ? null : [for (final b in _path!.take(_path!.isEmpty ? 0 : _path!.length - 1)) b.id],
          onSelect: (b) {
            _open(b);
            onNavigate?.call();
          },
          menu: (b) => actions.menu(b, RenameWhere.tree),
          renaming: edit.renamingIn(RenameWhere.tree),
          onRename: (b, name) => unawaited(actions.commitRename(b, name)),
          onCancelRename: ref.read(folderEditProvider.notifier).stop,
          accepts: (b, items) => b.canWrite && !items.bins.contains(b.id),
          onDrop: (b, items, copy) => unawaited(_transfer(items, b, copy: copy)),
        ),
      ),
    ],
  );

  /// The folders in a sheet from the side (tablets and phones).
  Future<void> _treeSheet() => showMamSheet<void>(
    context,
    title: tr.libFolders,
    builder: (sheet) => Consumer(
      builder: (context, ref, _) =>
          _tree(_actions(), ref.watch(folderEditProvider), onNavigate: () => Navigator.maybePop(sheet)),
    ),
  );

  /// Moves (or copies) dragged items into [target].
  Future<void> _transfer(CloudDragItems items, CloudBin target, {required bool copy}) async {
    if (items.count == 0 || items.bins.contains(target.id)) return;
    final api = ref.read(cloudApiProvider);
    try {
      if (copy) {
        if (items.assets.isNotEmpty) await api.copyAssets(items.assets, target.id);
        if (items.bins.isNotEmpty) await api.copyBins(items.bins, target.id);
      } else {
        if (items.assets.isNotEmpty) await api.moveAssets(items.assets, target.id);
        if (items.bins.isNotEmpty) await api.moveBins(items.bins, target.id);
      }
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(copy ? tr.libCopiedToN(target.name) : tr.libMovedToN(target.name))));
      }
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('${copy ? tr.libCouldNotCopy : tr.libCouldNotMove}: $e')));
      }
    }
    if (mounted) refreshCloudFrom(ref);
  }
}

/// The breadcrumb bar: the tree button, Library › folders, then paste, Search here, New
/// folder, the folder's menu (and Upload, until the window's toolbar has it).
class _Breadcrumbs extends ConsumerWidget {
  const _Breadcrumbs({
    required this.path,
    required this.bin,
    required this.treeActive,
    required this.onTree,
    required this.onTop,
    required this.onOpen,
    required this.actions,
    required this.renaming,
    required this.onDrop,
  });

  /// Items dropped on a crumb (moved there, copied with ⌥).
  final void Function(CloudDragItems items, CloudBin target) onDrop;
  final List<CloudBin>? path;
  final int? bin;
  final bool treeActive;
  final VoidCallback onTree;
  final VoidCallback onTop;
  final ValueChanged<CloudBin> onOpen;
  final CloudFolderActions actions;
  final int? renaming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final clip = ref.watch(cloudClipboardProvider);
    final current = path?.lastOrNull;
    final width = MediaQuery.sizeOf(context).width;
    final sm = width >= 640;
    if (CompactPanelHost.compactToolbar(context)) {
      return Row(
        children: [
          MamButton.icon(
            icon: LucideIcons.folderTree,
            tooltip: tr.libFolderTree,
            size: MamButtonSize.sm,
            onPressed: onTree,
          ),
          Expanded(
            child: current != null && renaming == current.id
                ? InlineFolderName(
                    initial: current.name,
                    height: 24,
                    onCommit: (name) => unawaited(actions.commitRename(current, name)),
                    onCancel: ref.read(folderEditProvider.notifier).stop,
                  )
                : Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ToolbarMenuButton(
                    icon: LucideIcons.chevronDown,
                    label: current?.name ?? tr.libLibrary,
                    tooltip: [tr.libLibrary, ...?path?.map((b) => b.name)].join(' › '),
                    entries: () => [
                      MamMenuItem(label: tr.libLibrary, icon: LucideIcons.home, checked: bin == null, onSelect: onTop),
                      for (final folder in path ?? const <CloudBin>[])
                        MamMenuItem(
                          label: folder.name,
                          icon: LucideIcons.folder,
                          checked: folder.id == bin,
                          onSelect: () => onOpen(folder),
                        ),
                    ],
                  ),
                  ),
          ),
          ToolbarMenuButton(
            icon: LucideIcons.moreHorizontal,
            tooltip: tr.libFolderActions,
            entries: () {
              final folder = current != null
                  ? actions.menu(current, RenameWhere.crumb).skip(1).toList()
                  : <MamMenuEntry>[
                      MamMenuItem(label: tr.libNewFolder, icon: LucideIcons.folderPlus, onSelect: () => actions.create(null)),
                    ];
              // Delete stays the last row.
              final last = folder.lastOrNull;
              final delete = last is MamMenuItem && last.danger ? folder.removeLast() : null;
              return [
                ...folder,
                if (!clip.isEmpty)
                  MamMenuItem(label: tr.libClearTheClipboard, onSelect: ref.read(cloudClipboardProvider.notifier).clear),
                const MamMenuSeparator(),
                libraryOptionsEntry(context, bin: bin, folderName: current?.name),
                ?delete,
              ];
            },
          ),
        ],
      );
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: EdgeInsets.symmetric(horizontal: width >= 768 ? 16 : 12, vertical: 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          ToolIcon(
            glyph: LucideGlyph.folderTree,
            tooltip: tr.libFolderTree,
            size: 28,
            active: treeActive,
            onTap: onTree,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _Crumb(icon: LucideIcons.home, label: tr.libLibrary, onTap: onTop),
                  for (final (i, b) in (path ?? const <CloudBin>[]).indexed) ...[
                    const SizedBox(width: 2),
                    Icon(LucideIcons.chevronRight, size: 14, color: c.fgFaint),
                    const SizedBox(width: 2),
                    if (i == path!.length - 1 && renaming == b.id)
                      InlineFolderName(
                        initial: b.name,
                        height: 28,
                        width: 224,
                        bold: true,
                        onCommit: (n) => unawaited(actions.commitRename(b, n)),
                        onCancel: ref.read(folderEditProvider.notifier).stop,
                      )
                    else if (i == path!.length - 1)
                      Tooltip(
                        message: tr.libDoubleClickToRename,
                        waitDuration: const Duration(milliseconds: 900),
                        child: GestureDetector(
                          onDoubleTap: () => actions.rename(b, RenameWhere.crumb),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            child: Text(
                              b.name,
                              style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                            ),
                          ),
                        ),
                      )
                    else
                      DragTarget<CloudDragItems>(
                        onWillAcceptWithDetails: (d) => !d.data.bins.contains(b.id),
                        onAcceptWithDetails: (d) => onDrop(d.data, b),
                        builder: (context, over, _) =>
                            _Crumb(label: b.name, onTap: () => onOpen(b), over: over.isNotEmpty),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          if (!clip.isEmpty && current != null) ...[
            Container(
              decoration: BoxDecoration(
                color: c.surfaceSel,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: c.accent.withValues(alpha: 0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MamButton(
                    icon: LucideIcons.clipboardPaste,
                    label: sm ? (clip.cut ? tr.libMoveNHere(clip.label) : tr.libPasteN2(clip.label)) : null,
                    tooltip: tr.libPasteHereShortcut(platformShortcut('Ctrl+V')),
                    variant: MamButtonVariant.ghost,
                    size: MamButtonSize.sm,
                    onPressed: () => unawaited(actions.paste(current)),
                  ),
                  Tooltip(
                    message: tr.libClearTheClipboard,
                    child: GestureDetector(
                      onTap: ref.read(cloudClipboardProvider.notifier).clear,
                      child: SizedBox.square(dimension: 24, child: Icon(LucideIcons.x, size: 12, color: c.fgFaint)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (current != null) ...[
            MamButton(
              icon: LucideIcons.search,
              label: sm ? tr.libSearchHere : null,
              tooltip: sm ? null : tr.libSearchHere,
              variant: MamButtonVariant.ghost,
              size: MamButtonSize.sm,
              onPressed: () => actions.search(current),
            ),
            const SizedBox(width: 4),
          ],
          MamButton(
            icon: LucideIcons.folderPlus,
            label: sm ? tr.libNewFolder : null,
            tooltip: sm ? null : tr.libNewFolder,
            size: MamButtonSize.sm,
            onPressed: () => actions.create(bin == null ? null : (current ?? CloudBin(id: bin!, name: ''))),
          ),
          const SizedBox(width: 4),
          LibraryOptionsButton(bin: bin, folderName: current?.name),
          if (current != null) ...[
            const SizedBox(width: 4),
            Builder(
              builder: (b) => SizedBox.square(
                dimension: 28,
                child: MamButton.icon(
                  icon: LucideIcons.moreHorizontal,
                  tooltip: tr.libFolderActions,
                  variant: MamButtonVariant.ghost,
                  onPressed: () => unawaited(
                    showMamMenuAt(
                      b,
                      alignEnd: true,
                      entries: actions.menu(current, RenameWhere.crumb).skip(2).toList(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Crumb extends StatefulWidget {
  const _Crumb({required this.label, required this.onTap, this.icon, this.over = false});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool over;

  @override
  State<_Crumb> createState() => _CrumbState();
}

class _CrumbState extends State<_Crumb> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: _hover || widget.over ? c.surface4 : null,
            borderRadius: BorderRadius.circular(6),
            border: widget.over ? Border.all(color: c.accent) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 14, color: _hover ? c.fg : c.fgMuted),
                const SizedBox(width: 4),
              ],
              Text(
                widget.label,
                style: TextStyle(fontSize: MamType.md, color: _hover ? c.fg : c.fgMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [b] as a folder of the result views.
FolderEntry _entry(CloudBin b) => FolderEntry(
  id: b.id,
  name: b.name,
  color: parseHexColor(b.color),
  locked: b.locked,
  watching: b.watching,
  parent: b.parentId ?? 0,
);

/// Folder cards that take dropped assets and folders, and can be dragged themselves.
FolderItems _folderItems({
  required List<CloudBin> bins,
  required CloudFolderActions actions,
  required ValueChanged<CloudBin> onOpen,
  required FolderEdit edit,
  required WidgetRef ref,
  required int parent,
  required Future<void> Function(CloudDragItems items, CloudBin target, {required bool copy}) onTransfer,
  required LibraryOptions options,
  bool showFolders = true,
}) {
  CloudBin of(FolderEntry f) => bins.firstWhere((b) => b.id == f.id);
  return FolderItems(
    folders: [
      if (showFolders)
        for (final b in bins) _entry(b),
    ],
    onOpen: (f) => onOpen(of(f)),
    openOnDoubleClick: options.folderOpen == FolderOpen.doubleClick,
    menu: (f) => actions.menu(of(f), RenameWhere.content),
    renaming: edit.renamingIn(RenameWhere.content),
    onRename: (f, name) => unawaited(actions.commitRename(of(f), name)),
    onCancelRename: ref.read(folderEditProvider.notifier).stop,
    draft: edit.creating == parent
        ? FolderDraft(
            name: newFolderName(tr.libNewFolder, bins.map((b) => b.name)),
            onCommit: (name) => unawaited(actions.commitCreate(parent, name)),
            onCancel: ref.read(folderEditProvider.notifier).stop,
          )
        : null,
    onDeleteSelected: (list) => unawaited(actions.removeMany([for (final f in list) of(f)])),
    dropTarget: (f, card) => DragTarget<CloudDragItems>(
      onWillAcceptWithDetails: (d) => d.data.count > 0 && !d.data.bins.contains(f.id) && of(f).canWrite,
      onAcceptWithDetails: (d) => unawaited(onTransfer(d.data, of(f), copy: CloudDragItems.copying)),
      builder: (context, over, _) => card(over.isNotEmpty),
    ),
    draggable: (f, child) => CloudDraggable(
      enabled: isDesktopPlatform,
      items: CloudDragItems(bins: [f.id]),
      child: child,
    ),
  );
}

/// The top level: folder cards as in a file browser, with a menu on empty space.
class _RootFolders extends ConsumerStatefulWidget {
  const _RootFolders({required this.actions, required this.onOpen});
  final CloudFolderActions actions;
  final ValueChanged<CloudBin> onOpen;

  @override
  ConsumerState<_RootFolders> createState() => _RootFoldersState();
}

class _RootFoldersState extends ConsumerState<_RootFolders> {
  final _sel = SelectionController();
  final _registry = TileRegistry();
  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'root-folders');

  @override
  void initState() {
    super.initState();
    _sel.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _sel
      ..removeListener(_changed)
      ..dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final folders = ref.watch(cloudBinsProvider(null));
    final minWidth = CompactPanelHost.active(context)
        ? panelCardWidth[ref.watch(workspaceProvider).thumbnailSize(panel: true)]!
        : 200.0;
    final edit = ref.watch(folderEditProvider);
    final actions = widget.actions;
    if (folders case AsyncError(:final error)) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr.libCouldNotLoadTheFolders,
              style: TextStyle(fontWeight: FontWeight.w600, color: c.fg),
            ),
            const SizedBox(height: 4),
            Text(
              '$error',
              style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
            ),
            const SizedBox(height: 12),
            MamButton(label: tr.libRetry, onPressed: () => ref.invalidate(cloudBinsProvider(null))),
          ],
        ),
      );
    }
    final bins = folders.value ?? const <CloudBin>[];
    final items = _folderItems(
      bins: bins,
      actions: actions,
      onOpen: widget.onOpen,
      edit: edit,
      ref: ref,
      parent: -1,
      options: ref.watch(libraryOptionsProvider),
      onTransfer: (items, target, {required copy}) async {
        final api = ref.read(cloudApiProvider);
        if (copy) {
          if (items.assets.isNotEmpty) await api.copyAssets(items.assets, target.id);
        } else {
          if (items.assets.isNotEmpty) await api.moveAssets(items.assets, target.id);
          if (items.bins.isNotEmpty) await api.moveBins(items.bins, target.id);
        }
        if (mounted) refreshCloudFrom(ref);
      },
    );
    final empty = folders.hasValue && bins.isEmpty && items.draft == null;
    return Focus(
      focusNode: _focus,
      onKeyEvent: (node, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if ((e.logicalKey == LogicalKeyboardKey.delete || e.logicalKey == LogicalKeyboardKey.backspace) &&
            _sel.isNotEmpty) {
          unawaited(
            actions.removeMany([
              for (final b in bins)
                if (_sel.contains(folderKey(b.id))) b,
            ]),
          );
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.escape) {
          _sel.clear();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MamContextMenu(
        items: () => actions.backgroundMenu(null, [libraryOptionsEntry(context)]),
        child: empty
            ? LibraryEmptyState(
                library: true,
                onNewFolder: () => actions.create(null),
                onUpload: () => unawaited(actions.upload(null)),
              )
            : MarqueeSelector(
                selection: _sel,
                registry: _registry,
                scroll: _scroll,
                enabled: isDesktopPlatform,
                onEmptyClick: _focus.requestFocus,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final inner = box.maxWidth - 32;
                    final cols = ((inner + 12) / (minWidth + 12)).floor().clamp(1, 99);
                    final w = (inner - 12 * (cols - 1)) / cols;
                    final h = folderCardHeight(w);
                    return CustomScrollView(
                      controller: _scroll,
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          sliver: SliverToBoxAdapter(child: Text(tr.libTopLevelFolders, style: MamType.label(context))),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.all(16),
                          sliver: SliverGrid(
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              mainAxisExtent: h,
                            ),
                            delegate: SliverChildListDelegate([
                              if (items.draft != null) FolderTile.draft(items: items, compact: false),
                              for (final f in items.folders)
                                SelectableTile(
                                  key: ValueKey(f.id),
                                  id: folderKey(f.id),
                                  registry: _registry,
                                  selected: _sel.contains(folderKey(f.id)),
                                  showSelection: false,
                                  child: FolderTile(
                                    folder: f,
                                    items: items,
                                    compact: false,
                                    selected: _sel.contains(folderKey(f.id)),
                                    onSelect: () => _sel.replace({folderKey(f.id)}),
                                  ),
                                ),
                            ]),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
      ),
    );
  }
}

/// One folder's folders and files in the results view.
class _FolderContents extends ConsumerWidget {
  const _FolderContents({
    super.key,
    required this.bin,
    required this.current,
    required this.actions,
    required this.onOpen,
    required this.onTransfer,
    required this.onPicked,
    this.reveal,
    this.heading,
  });

  /// The one selected asset (null: none or several), remembered as the library's place.
  final ValueChanged<int?> onPicked;
  final int bin;
  final CloudBin? current;
  final CloudFolderActions actions;
  final ValueChanged<CloudBin> onOpen;
  final Future<void> Function(CloudDragItems items, CloudBin target, {required bool copy}) onTransfer;
  final String? reveal;
  final Widget? heading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id: bin, name: current?.name ?? '');
    final folder = ref.watch(cloudFolderProvider(key));
    final edit = ref.watch(folderEditProvider);
    final here = current ?? CloudBin(id: bin, name: '');
    if (folder.error != null && folder.bins.isEmpty && folder.assets.isEmpty) {
      final c = context.mam;
      final problem = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.cloudOff, size: 32, color: c.fgFaint),
              const SizedBox(height: 12),
              Text(
                folder.error!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: MamType.base, color: c.fg),
              ),
              if (folder.failure?.details != null || folder.retrying) ...[
                const SizedBox(height: 4),
                SelectableText(
                  [?folder.failure?.details, if (folder.retrying) context.l10n.cloudRetryingSoon].join('\n'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  MamButton(
                    label: tr.libRetry,
                    onPressed: () => unawaited(ref.read(cloudFolderProvider(key).notifier).refresh()),
                  ),
                  MamButton(
                    label: context.l10n.cloudCheckConnection,
                    variant: MamButtonVariant.ghost,
                    onPressed: () => unawaited(showCloudDiagnostics(context)),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      return heading == null
          ? problem
          : Column(
              children: [
                CompactToolbar(leading: heading!),
                Expanded(child: problem),
              ],
            );
    }
    final assets = CloudResultActions(context, ref, currentBin: bin);
    final o = ref.watch(libraryOptionsProvider);
    // View and sort: one for every folder, or each folder's own (Library options).
    final look = o.lookOf(bin);
    // File types and shortcuts the options leave out (only the loaded pages can be counted).
    final items = o.hiddenTypes.isEmpty && o.shortcuts
        ? folder.assets
        : [
            for (final a in folder.assets)
              if (o.isListed(_typeOf(a), shortcut: _isShortcut(a))) a,
          ];
    final hidden = folder.assets.length - items.length;
    void showAll() => unawaited(ref.setLibraryOptions((o) => o.copyWith(hiddenTypes: const [], shortcuts: true)));
    // Phones: the info sheet lists the folder's totals (subfolders included).
    final l10n = context.l10n;
    final figures = MaterialLocalizations.of(context);
    final totals = ref.watch(folderTotalsProvider(bin)).value;
    final running = totals == null ? 0 : totals.videoDurationMs + totals.audioDurationMs;
    final when = totals?.calculatedAt;
    final scope = bin > 0 ? l10n.browseThisFolderAndItsSubfolders : l10n.browseTheWholeLibrary;
    return LibraryCardDisplay(
      child: ResultsView<CloudAsset>(
        page: 'library',
        heading: heading,
        items: items,
        asset: cloudResultsOf(ref),
        actions: assets,
        media: CloudResultMedia(ref),
        total: math.max(0, folder.total - hidden),
        mode: look.view,
        onMode: (view) => unawaited(ref.setLibraryOptions((o) => o.withLook(bin, view: view))),
        sort: look.sort,
        onSort: (sort) => unawaited(ref.setLibraryOptions((o) => o.withLook(bin, sort: sort))),
        openWith: o.assetOpen,
        loading: folder.loading && folder.assets.isEmpty && folder.bins.isEmpty,
        fetchingMore: folder.loadingMore,
        hasMore: folder.hasMore,
        loadMore: () => unawaited(ref.read(cloudFolderProvider(key).notifier).loadMore()),
        ranked: false,
        defaultSort: ResultsSort.name,
        initialFocus: reveal,
        onSelectionChange: (list) => onPicked(list.length == 1 ? list.single.id : null),
        aside: hidden > 0 ? _FolderAside(bin: bin, hidden: hidden, onShowAll: showAll) : _FolderTotals(bin: bin),
        infoTitle: bin == 0
            ? l10n.phoneInfoLibrary
            : (current?.name.isNotEmpty ?? false)
            ? current!.name
            : null,
        facts: [
          if (totals != null) ...[
            ResultsFact(l10n.phoneInfoItems, figures.formatDecimal(totals.assetCount)),
            if (running > 0) ResultsFact(tr.libDuration, formatTotalDuration(running)),
            ResultsFact(tr.libSize, formatBytesWeb(totals.storageSizeBytes)),
          ],
          if (hidden > 0)
            ResultsFact(
              l10n.phoneInfoHidden,
              figures.formatDecimal(hidden),
              action: l10n.libOptShowAll,
              onAction: showAll,
            ),
        ],
        factsNote: totals == null ? null : (when == null ? scope : '$scope · ${l10n.browseUpdatedWhen(relativeAge(when))}'),
        // Files uploading into this folder: cards in the grid, like the assets they become.
        leading: [
          for (final u in uploadsInto(ref.watch(cloudUploadsProvider), bin))
            if (!folder.assets.any((a) => a.name.toLowerCase() == u.name.toLowerCase()))
              (label) => UploadGridCard(key: ValueKey('upload-${u.id}'), upload: u, showLabel: label),
        ],
        folderItems: _folderItems(
          bins: folder.bins,
          actions: actions,
          onOpen: onOpen,
          edit: edit,
          ref: ref,
          parent: bin,
          onTransfer: onTransfer,
          options: o,
          // Subfolders as cards with the files, or only in the tree (Library options).
          showFolders: o.showFolders,
        ),
        backgroundMenu: (view) =>
            actions.backgroundMenu(here, [...view, libraryOptionsEntry(context, bin: bin, folderName: current?.name)]),
        empty: hidden > 0
            ? MamEmpty(
                title: tr.libOptAllHidden,
                body: tr.libOptAllHiddenBody,
                action: MamButton(label: tr.libOptShowAllTypes, size: MamButtonSize.sm, onPressed: showAll),
              )
            : LibraryEmptyState(
                library: false,
                onNewFolder: () => actions.create(here),
                onUpload: () => unawaited(actions.upload(here)),
              ),
      ),
    );
  }
}

/// The server's type of [a] ("Video", "Image" …) for the Library options' file types.
String _typeOf(CloudAsset a) => switch (a.raw['type']) {
  final String t when t.isNotEmpty => t,
  _ => switch (a.kind) {
    CloudMediaKind.video => 'Video',
    CloudMediaKind.image => 'Image',
    CloudMediaKind.audio => 'Audio',
    CloudMediaKind.other => 'Document',
  },
};

/// [a] is a shortcut to an asset that lives in another folder.
bool _isShortcut(CloudAsset a) => switch (a.raw['id_asset_shortcut']) {
  final num n => n != 0,
  final String s => (int.tryParse(s) ?? 0) != 0,
  _ => false,
};

/// The folder's totals, then how many files the Library options hide here, which shows them.
class _FolderAside extends StatelessWidget {
  const _FolderAside({required this.bin, required this.hidden, required this.onShowAll});
  final int bin;
  final int hidden;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _FolderTotals(bin: bin),
          const SizedBox(width: 8),
          Tooltip(
            message: tr.libOptHiddenTip,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onShowAll,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: c.surface3,
                    borderRadius: BorderRadius.circular(MamRadius.capsule),
                    border: Border.all(color: c.lineStrong),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.eyeOff, size: 12, color: c.fgMuted),
                      const SizedBox(width: 4),
                      Text(
                        tr.libOptNHidden(MaterialLocalizations.of(context).formatDecimal(hidden)),
                        style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A folder's totals (the web's `useProjectStatistics`).
final folderTotalsProvider = FutureProvider.family<FolderTotals?, int>((ref, bin) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  // Figures are a nicety: none when the server cannot give them.
  try {
    return await ref.read(cloudApiProvider).folderTotals(bin);
  } on Object {
    return null;
  }
});

/// The folder's size at a glance, subfolders included: assets, running time and space used
/// (`ProjectStatistics/Get` for the folder). Nothing while the server has no figures for it.
class _FolderTotals extends ConsumerWidget {
  const _FolderTotals({required this.bin});
  final int bin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(folderTotalsProvider(bin)).value;
    if (stats == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final duration = stats.videoDurationMs + stats.audioDurationMs;
    final parts = [
      l10n.browseNAssetsInAll(MaterialLocalizations.of(context).formatDecimal(stats.assetCount)),
      if (duration > 0) formatTotalDuration(duration),
      formatBytesWeb(stats.storageSizeBytes),
    ];
    final scope = bin > 0 ? l10n.browseThisFolderAndItsSubfolders : l10n.browseTheWholeLibrary;
    final when = stats.calculatedAt;
    return Flexible(
      child: Tooltip(
        message: when == null ? scope : '$scope · ${l10n.browseUpdatedWhen(relativeAge(when))}',
        waitDuration: const Duration(milliseconds: 700),
        child: Text(
          '· ${parts.join(' · ')}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: MamType.xs, color: context.mam.fgFaint),
        ),
      ),
    );
  }
}

/// A total running time in milliseconds, in words: "12 h 5 min", "3 min", "40 s", "0 min".
String formatTotalDuration(int ms) {
  if (ms < 0) return '—';
  final minutes = (ms / 60000).round();
  if (minutes == 0 && ms > 0) return '${(ms / 1000).round().clamp(1, 59)} s';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  return m > 0 ? '$h h $m min' : '$h h';
}

/// The Finder / Files folder was added but is still off: one line, with the way to turn it on.
class _DriveOffNotice extends ConsumerWidget {
  const _DriveOffNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drive = ref.watch(cloudDriveProvider);
    if (!drive.shown || drive.enabled) return const SizedBox.shrink();
    final l10n = context.l10n;
    final c = context.mam;
    final mobile = ref.watch(platformServicesProvider).isMobile;
    // Put away for good with ×: the same switch is in Settings.
    if (ref.watch(workspaceProvider).flag('library.driveNotice', fallback: true) == false) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.folderSymlink, size: 16, color: c.accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mobile ? l10n.cloudDriveOffFilesTitle : l10n.cloudDriveOffFinderTitle,
                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                ),
                const SizedBox(height: 2),
                Text(
                  mobile ? l10n.cloudDriveOffFiles : l10n.cloudDriveOffFinder,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
                const SizedBox(height: 6),
                MamButton(
                  label: mobile ? l10n.cloudDriveOpenFiles : l10n.cloudDriveTurnOn,
                  variant: MamButtonVariant.standard,
                  size: MamButtonSize.sm,
                  onPressed: () => unawaited(ref.read(cloudDriveProvider.notifier).openSettings()),
                ),
              ],
            ),
          ),
          MamButton.icon(
            icon: LucideIcons.x,
            tooltip: l10n.close,
            variant: MamButtonVariant.ghost,
            size: MamButtonSize.sm,
            onPressed: () => unawaited(ref.setPagePref('library.driveNotice', false)),
          ),
        ],
      ),
    );
  }
}
