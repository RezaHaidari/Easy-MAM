import 'dart:async';

import '../../shared/ui/strings.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_library.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/layout/navigation.dart' show localLibraryProvider;
import '../../shared/ui/lucide_glyph.dart';
import '../../shared/ui/results/folder_items.dart';
import '../../shared/ui/results/preview_panel.dart' show ToolIcon;
import '../../shared/ui/results/result_cards.dart' show folderCardHeight;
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
import 'cloud_favorites.dart';
import 'cloud_folder.dart';
import 'cloud_library.dart';
import 'cloud_results.dart';
import 'widgets/cloud_diagnostics.dart';
import 'widgets/cloud_sign_in_view.dart';
import 'widgets/cloud_widgets.dart';
import '../../shared/layout/upload_button.dart';
import 'widgets/library_dialogs.dart';
import 'widgets/library_tree.dart';

/// The library opens its first folder once per run; after that, "Library" is the top level.
var _firstFolderOpened = false;

/// The cloud library (`library/library-page.tsx`): the folder tree beside a breadcrumb bar
/// and the open folder's folders and files in the shared results view.
class CloudPage extends ConsumerStatefulWidget {
  const CloudPage({super.key});

  @override
  ConsumerState<CloudPage> createState() => _CloudPageState();
}

class _CloudPageState extends ConsumerState<CloudPage> {
  /// The open folder (null: the top level) and its path from the top (null while loading).
  int? _bin;
  List<CloudBin>? _path;
  String? _reveal;

  CloudBin? get _current => _path?.lastOrNull;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeReveal());
  }

  void _takeReveal() {
    if (!mounted) return;
    final r = ref.read(cloudRevealProvider);
    if (r == null) return;
    ref.read(cloudRevealProvider.notifier).done();
    _firstFolderOpened = true;
    _openId(r.$1, reveal: 'a${r.$2}:0');
  }

  void _openId(int id, {String? reveal}) {
    setState(() {
      _bin = id;
      _path = null;
      _reveal = reveal;
    });
    unawaited(_loadPath(id));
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
    setState(() {
      _bin = b.id;
      _path = known;
      _reveal = null;
    });
    if (known == null) {
      unawaited(_loadPath(b.id));
    } else {
      ref.read(libraryScopeProvider.notifier).set(b);
    }
    // A new folder waits only in the folder it was started in.
    final edit = ref.read(folderEditProvider);
    if (edit.creating != null && edit.creating != b.id) ref.read(folderEditProvider.notifier).stop();
  }

  void _top() {
    setState(() {
      _bin = null;
      _path = const [];
    });
    ref.read(libraryScopeProvider.notifier).set(null);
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
    ref.listen(cloudRevealProvider, (_, next) {
      if (next != null) _takeReveal();
    });
    // First visit: open the first top-level folder, as a file browser does.
    if (!_firstFolderOpened && _bin == null) {
      final top = ref.watch(cloudBinsProvider(null));
      if (top case AsyncData(:final value)) {
        _firstFolderOpened = true;
        if (value.isNotEmpty && ref.read(folderEditProvider).creating != -1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _bin == null) _open(value.first);
          });
        }
      }
    }
    final ws = ref.watch(workspaceProvider);
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1024;
    final treeOpen = ws.flag('library.tree');
    final edit = ref.watch(folderEditProvider);
    final actions = _actions();
    final quota = account.quota;

    final tree = LibraryTree(
      selected: _bin,
      expanded: _path == null ? null : [for (final b in _path!.take(_path!.isEmpty ? 0 : _path!.length - 1)) b.id],
      onSelect: (b) {
        _open(b);
        if (!desktop) Navigator.maybePop(context);
      },
      menu: (b) => actions.menu(b, RenameWhere.tree),
      renaming: edit.renamingIn(RenameWhere.tree),
      onRename: (b, name) => unawaited(actions.commitRename(b, name)),
      onCancelRename: ref.read(folderEditProvider.notifier).stop,
      accepts: (b, items) => b.canWrite && !items.bins.contains(b.id),
      onDrop: (b, items, copy) => unawaited(_transfer(items, b, copy: copy)),
    );

    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The toolbar's Upload goes into the folder open here (the web's upload scope).
        UploadScope(folder: _current == null ? null : (_current!.id, _current!.name), child: const SizedBox()),
        _Breadcrumbs(
          path: _path,
          bin: _bin,
          treeActive: desktop && treeOpen,
          onTree: () => desktop ? unawaited(ref.setPagePref('library.tree', !treeOpen)) : unawaited(_treeSheet(tree)),
          onTop: _top,
          onOpen: _open,
          actions: actions,
          renaming: edit.renamingIn(RenameWhere.crumb),
          onDrop: (items, b) => unawaited(_transfer(items, b, copy: CloudDragItems.copying)),
        ),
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
                  bin: _bin!,
                  current: _current,
                  actions: actions,
                  onOpen: _open,
                  reveal: _reveal,
                  onTransfer: _transfer,
                ),
        ),
      ],
    );

    return CallbackShortcuts(
      bindings: {
        primaryShortcut(LogicalKeyboardKey.keyV): () {
          final current = _current;
          if (current != null && !ref.read(cloudClipboardProvider).isEmpty) unawaited(actions.paste(current));
        },
        primaryShortcut(LogicalKeyboardKey.keyU): () => unawaited(actions.upload(_current)),
      },
      child: desktop && treeOpen
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: width >= 1280 ? 288 : 256,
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
                      Expanded(child: tree),
                    ],
                  ),
                ),
                Expanded(child: page),
              ],
            )
          : page,
    );
  }

  Future<void> _treeSheet(Widget tree) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => SizedBox(
      height: MediaQuery.sizeOf(sheet).height * 0.7,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              tr.libFolders,
              style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: tree),
        ],
      ),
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
          const SizedBox(width: 6),
          const UploadProgressChip(),
          MamButton.primary(
            icon: LucideIcons.uploadCloud,
            label: sm ? tr.libUpload : null,
            size: MamButtonSize.sm,
            onPressed: () => unawaited(actions.upload(current)),
          ),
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
}) {
  CloudBin of(FolderEntry f) => bins.firstWhere((b) => b.id == f.id);
  return FolderItems(
    folders: [for (final b in bins) _entry(b)],
    onOpen: (f) => onOpen(of(f)),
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
        items: () => actions.backgroundMenu(null),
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
                    final cols = ((inner + 12) / (200 + 12)).floor().clamp(1, 99);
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
    this.reveal,
  });

  final int bin;
  final CloudBin? current;
  final CloudFolderActions actions;
  final ValueChanged<CloudBin> onOpen;
  final Future<void> Function(CloudDragItems items, CloudBin target, {required bool copy}) onTransfer;
  final String? reveal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id: bin, name: current?.name ?? '');
    final folder = ref.watch(cloudFolderProvider(key));
    final edit = ref.watch(folderEditProvider);
    final here = current ?? CloudBin(id: bin, name: '');
    final favorites = ref.watch(cloudFavoritesProvider);
    final starred = {for (final f in favorites) f.id};
    if (folder.error != null && folder.bins.isEmpty && folder.assets.isEmpty) {
      final c = context.mam;
      return Center(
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
    }
    final assets = CloudResultActions(context, ref, currentBin: bin);
    return ResultsView<CloudAsset>(
      page: 'library',
      items: folder.assets,
      asset: (a) => cloudResult(a, favorite: starred.contains(a.id)),
      actions: assets,
      media: CloudResultMedia(ref),
      total: folder.total,
      loading: folder.loading && folder.assets.isEmpty && folder.bins.isEmpty,
      fetchingMore: folder.loadingMore,
      hasMore: folder.hasMore,
      loadMore: () => unawaited(ref.read(cloudFolderProvider(key).notifier).loadMore()),
      ranked: false,
      defaultSort: ResultsSort.name,
      initialFocus: reveal,
      folderItems: _folderItems(
        bins: folder.bins,
        actions: actions,
        onOpen: onOpen,
        edit: edit,
        ref: ref,
        parent: bin,
        onTransfer: onTransfer,
      ),
      backgroundMenu: (view) => actions.backgroundMenu(here, view),
      empty: LibraryEmptyState(
        library: false,
        onNewFolder: () => actions.create(here),
        onUpload: () => unawaited(actions.upload(here)),
      ),
    );
  }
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
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(color: c.surfaceSel, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          Icon(LucideIcons.folderX, size: 16, color: c.fgMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              mobile ? l10n.cloudDriveOffFiles : l10n.cloudDriveOffFinder,
              style: TextStyle(fontSize: MamType.sm, color: c.fg),
            ),
          ),
          MamButton(
            label: l10n.cloudDriveTurnOn,
            variant: MamButtonVariant.ghost,
            size: MamButtonSize.sm,
            onPressed: () => unawaited(ref.read(cloudDriveProvider.notifier).openSettings()),
          ),
        ],
      ),
    );
  }
}
