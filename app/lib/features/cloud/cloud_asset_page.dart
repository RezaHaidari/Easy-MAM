import 'dart:io' show FileSystemException;
import 'dart:async';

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
import '../../domain/services/media_player.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/widgets/notice_banner.dart';
import '../library/library_controller.dart';
import 'cloud_account.dart';
import 'cloud_asset_details.dart';
import 'cloud_downloads.dart';
import 'cloud_favorites.dart';
import 'widgets/cloud_details_panels.dart';
import 'widgets/cloud_marks.dart';
import 'widgets/mark_owner.dart';
import 'widgets/cloud_share.dart';
import 'widgets/cloud_widgets.dart';
import '../../shared/ui/ui.dart';
import 'widgets/cloud_collection_panels.dart';
import 'cloud_clipboard.dart' show refreshCloudFrom;
import '../../data/cloud/cloud_api_features.dart';
import 'widgets/cloud_publish.dart';

enum _Download { original, preview, library }

/// A cloud file: its preview (streamed; nothing is downloaded), and in tabs its details,
/// tags, metadata and (videos) markers and trims, added under the player. Shared by a link,
/// downloaded as the original or the preview copy. When the file is also in the library
/// here, that copy can be opened.
class CloudAssetPage extends ConsumerStatefulWidget {
  const CloudAssetPage({super.key, required this.assetId, this.initial});

  final int assetId;

  /// As listed (shown at once while the latest is read).
  final CloudAsset? initial;

  @override
  ConsumerState<CloudAssetPage> createState() => _CloudAssetPageState();
}

class _CloudAssetPageState extends ConsumerState<CloudAssetPage> {
  /// The side tab open (Markers first for videos).
  var _tab = 0;
  CloudAsset? _asset;
  String? _error;
  MediaPlayer? _player;

  @override
  void initState() {
    super.initState();
    _asset = widget.initial;
    _open();
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final asset = await ref.read(cloudApiProvider).asset(widget.assetId);
      if (!mounted) return;
      setState(() => _asset = asset);
      _open();
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// A video with its preview ready: its player (once).
  void _open() {
    final asset = _asset;
    if (_player != null || asset == null || !asset.isVideo || !asset.ready || asset.hlsUrls.isEmpty) return;
    final client = ref.read(cloudClientProvider);
    final url = client.absolute(asset.hlsUrls.first);
    _player = ref.read(mediaPlayerFactoryProvider)();
    unawaited(_player!.openUrl(url, headers: client.mediaHeaders(url)));
  }

  /// A document (Word, Excel, PowerPoint, PDF …): shown with the system's Quick Look.
  bool get _document => _asset?.kind == CloudMediaKind.other;
  var _previewing = false;

  /// Reads the file (once, into a cache) and shows it in Quick Look.
  Future<void> _quickLook() async {
    final asset = _asset;
    if (asset == null || _previewing) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _previewing = true);
    try {
      final path = await ref.read(cloudDownloadsProvider.notifier).fetchForPreview(asset);
      await ref.read(platformServicesProvider).quickLook([path]);
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on FileSystemException {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(context.l10n.cloudDownloadFailed)));
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  String? get _localId {
    final project = ref.read(cloudAccountProvider).project;
    if (project == null) return null;
    return ref
        .read(libraryProvider)
        .store
        .itemForCloudAsset(ref.read(cloudClientProvider).server, project.id, widget.assetId);
  }

  void _openLocal() {
    final id = _localId;
    final item = id == null ? null : ref.read(libraryProvider).store.get(id);
    if (item != null) unawaited(context.push(item.isImage ? '/image/${item.id}' : '/video/${item.id}'));
  }

  Future<void> _download(_Download kind) async {
    final asset = _asset;
    if (asset == null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final toLibrary = kind == _Download.library;
    messenger.showSnackBar(SnackBar(content: Text(l10n.cloudDownloading(asset.name))));
    final path = await ref
        .read(cloudDownloadsProvider.notifier)
        .download(asset, toLibrary: toLibrary, proxy: kind == _Download.preview);
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          path == null
              ? ref.read(cloudDownloadsProvider).lastOrNull?.error ?? l10n.cloudDownloadFailed
              : toLibrary
              ? l10n.cloudDownloadedToLibrary(asset.name)
              : l10n.cloudDownloaded(asset.name),
        ),
        persist: false,
        duration: const Duration(seconds: 6),
        action: path == null
            ? null
            : SnackBarAction(
                label: l10n.showInFolder,
                onPressed: () => unawaited(ref.read(platformServicesProvider).reveal(path)),
              ),
      ),
    );
    setState(() {});
  }

  List<PopupMenuEntry<_Download>> _downloadMenu(BuildContext context) {
    final l10n = context.l10n;
    final asset = _asset;
    return [
      NativeMenuItem(value: _Download.original, icon: Icons.download_rounded, label: l10n.downloadOriginal),
      if (asset != null && asset.hasPreview)
        NativeMenuItem(value: _Download.preview, icon: Icons.movie_filter_outlined, label: l10n.downloadPreview),
      if (_localId == null)
        NativeMenuItem(value: _Download.library, icon: Icons.library_add_outlined, label: l10n.cloudDownloadToLibrary),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final asset = _asset;
    final wide = WindowSize.of(context) == WindowSize.expanded;
    final downloading =
        asset != null &&
        ref.watch(cloudDownloadsProvider).any((d) => d.assetId == asset.id && d.stage == DownloadStage.running);
    final local = _localId != null;
    final player = _player;
    final video = asset != null && asset.isVideo;
    final duration = asset?.durationSec ?? 0;

    final preview = asset == null
        ? Center(
            child: _error != null
                ? Text(_error!, style: const TextStyle(color: Colors.white70))
                : const CircularProgressIndicator(),
          )
        : !asset.ready
        ? Center(
            child: Text(l10n.cloudProcessing, style: const TextStyle(color: Colors.white70)),
          )
        : player != null
        ? _CloudVideo(player: player)
        : _document
        ? _DocumentStage(asset: asset, busy: _previewing, onQuickLook: () => unawaited(_quickLook()))
        : InteractiveViewer(
            maxScale: 6,
            child: Center(
              child: CloudThumbnail(asset: asset, fit: BoxFit.contain, width: 2048),
            ),
          );

    final stage = ContextMenuRegion<_Download>(
      items: _downloadMenu,
      onSelected: (d) => unawaited(_download(d)),
      child: ColoredBox(color: Colors.black, child: preview),
    );
    final marks = asset != null && video && player != null
        ? MarkBar(owner: CloudMarkOwner(asset.id), player: player, fps: asset.fps, duration: duration)
        : null;

    // The web's tabs, in its order (Markers first for what plays); the rest goes into "More".
    final panes = asset == null
        ? const <(MamTab, Widget)>[]
        : <(MamTab, Widget)>[
            if (video)
              (
                MamTab(label: l10n.cloudTabMarks),
                MarksPanel(owner: CloudMarkOwner(asset.id), fps: asset.fps, duration: duration, player: player),
              ),
            (
              MamTab(label: l10n.cloudTabInfo),
              _Info(asset: asset, local: local, onOpenLocal: _openLocal, onSaved: () => unawaited(_load())),
            ),
            (MamTab(label: l10n.cloudTabMetadata), MetadataPanel(assetId: asset.id)),
            (MamTab(label: l10n.cloudTabTags), TagsPanel(assetId: asset.id)),
            (MamTab(label: l10n.collectionTab), CollectionPanel(assetId: asset.id, player: player)),
            (MamTab(label: l10n.versionsTab), VersionsPanel(assetId: asset.id)),
          ];
    final tab = _tab.clamp(0, panes.isEmpty ? 0 : panes.length - 1);
    final tabs = panes.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MamTabs(
                tabs: [for (final p in panes) p.$1],
                selected: tab,
                moreLabel: l10n.tabMore,
                onSelected: (i) => setState(() => _tab = i),
              ),
              Expanded(
                child: IndexedStack(index: tab, children: [for (final p in panes) p.$2]),
              ),
            ],
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(asset?.name ?? l10n.navCloud, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (local)
            IconButton(tooltip: l10n.cloudShowLocal, icon: const Icon(Icons.laptop_mac_rounded), onPressed: _openLocal),
          if (asset != null)
            Consumer(
              builder: (context, ref, _) {
                final on = ref.watch(cloudFavoritesProvider.select((f) => f.any((a) => a.id == asset.id)));
                return IconButton(
                  tooltip: on ? l10n.removeFromFavorites : l10n.addToFavorites,
                  icon: Icon(on ? Icons.star_rounded : Icons.star_border_rounded, color: on ? context.mam.warn : null),
                  onPressed: () => ref.read(cloudFavoritesProvider.notifier).toggle(asset),
                );
              },
            ),
          if (asset != null)
            IconButton(
              tooltip: l10n.shareLink,
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => unawaited(shareCloudItem(context, id: asset.id, folder: false, name: asset.name)),
            ),
          if (_document)
            IconButton(
              tooltip: l10n.quickLook,
              icon: const Icon(LucideIcons.eye),
              onPressed: _previewing ? null : () => unawaited(_quickLook()),
            ),
          if (asset != null && asset.isVideo)
            IconButton(
              tooltip: l10n.publishMenu,
              icon: const Icon(LucideIcons.send),
              onPressed: () => unawaited(
                showPublishDialog(
                  context,
                  asset: asset,
                  trims: [
                    for (final m in ref.read(cloudAssetDetailsProvider(asset.id)).marks.value ?? const <CloudMark>[])
                      if (!m.marker) m,
                  ],
                ),
              ),
            ),
          PopupMenuButton<_Download>(
            tooltip: l10n.cloudDownload,
            enabled: asset != null && !downloading,
            icon: downloading
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_rounded),
            onSelected: (d) => unawaited(_download(d)),
            itemBuilder: _downloadMenu,
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: wide
          ? Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: stage),
                      ?marks,
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                SizedBox(width: 380, child: tabs),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(aspectRatio: 16 / 9, child: stage),
                ?marks,
                Expanded(child: tabs),
              ],
            ),
    );
  }
}

/// A document on the stage: its kind, name and size, and the way to read it (Quick Look;
/// Space does the same).
class _DocumentStage extends StatelessWidget {
  const _DocumentStage({required this.asset, required this.busy, required this.onQuickLook});
  final CloudAsset asset;
  final bool busy;
  final VoidCallback onQuickLook;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.space): onQuickLook},
      child: Focus(
        autofocus: true,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(Gap.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    const Icon(LucideIcons.fileText, size: 72, color: Colors.white54),
                    if (asset.format.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: _badgeColor(asset.format),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          asset.format,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: Gap.md),
                Text(
                  asset.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                ),
                if (asset.size > 0) Text(formatBytes(asset.size), style: MamType.mono(color: Colors.white54)),
                const SizedBox(height: Gap.lg),
                MamButton.primary(
                  icon: busy ? null : LucideIcons.eye,
                  label: busy ? l10n.cloudPreparingPreview(asset.name) : l10n.quickLook,
                  onPressed: busy ? null : onQuickLook,
                ),
                const SizedBox(height: Gap.sm),
                Text(
                  l10n.cloudQuickLookHint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The colour people know a format by (Word blue, Excel green, PowerPoint orange, PDF red).
  static Color _badgeColor(String format) => switch (format.toLowerCase()) {
    'doc' || 'docx' || 'docm' || 'dotx' || 'rtf' || 'odt' => const Color(0xFF2B6CC4),
    'xls' || 'xlsx' || 'xlsm' || 'xlsb' || 'ods' || 'csv' || 'tsv' => const Color(0xFF1F8A4C),
    'ppt' || 'pptx' || 'pptm' || 'ppsx' || 'odp' || 'key' => const Color(0xFFD2552B),
    'pdf' => const Color(0xFFC8211C),
    _ => const Color(0xFF5B6472),
  };
}

class _Info extends ConsumerWidget {
  const _Info({required this.asset, required this.local, required this.onOpenLocal, required this.onSaved});
  final CloudAsset asset;
  final bool local;
  final VoidCallback onOpenLocal;

  /// The name or description was changed (the page reads the asset again).
  final VoidCallback onSaved;

  static String _kind(BuildContext context, CloudMediaKind kind) => switch (kind) {
    CloudMediaKind.video => context.l10n.kindVideo,
    CloudMediaKind.image => context.l10n.kindImage,
    CloudMediaKind.audio => context.l10n.kindAudio,
    CloudMediaKind.other => context.l10n.kindFile,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final marks = ref.watch(cloudAssetDetailsProvider(asset.id).select((d) => d.marks.value?.length ?? 0));
    final tags = ref.watch(cloudAssetDetailsProvider(asset.id).select((d) => d.tags.value?.length ?? 0));
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        if (local) ...[
          NoticeBanner(
            tone: NoticeTone.info,
            icon: Icons.download_done_rounded,
            message: l10n.cloudOnThisDeviceText,
            action: TextButton(onPressed: onOpenLocal, child: Text(l10n.open)),
          ),
          const SizedBox(height: Gap.md),
        ],
        for (final (label, value) in [
          (l10n.cloudDetailType, [_kind(context, asset.kind), if (asset.format.isNotEmpty) asset.format].join(' · ')),
          if (asset.size > 0) (l10n.cloudDetailSize, formatBytes(asset.size)),
          if (asset.durationSec > 0) (l10n.cloudDetailDuration, formatClock(asset.durationSec)),
          if (asset.width > 0) (l10n.cloudDetailResolution, '${asset.width} × ${asset.height}'),
          if (asset.isVideo)
            (l10n.cloudDetailFrameRate, '${asset.fps.toStringAsFixed(asset.fps % 1 == 0 ? 0 : 3)} fps'),
          if (asset.created != null)
            (l10n.cloudDetailAdded, MaterialLocalizations.of(context).formatMediumDate(asset.created!.toLocal())),
          (l10n.cloudTabTags, '$tags'),
          if (asset.isVideo) (l10n.cloudTabMarks, '$marks'),
          (l10n.cloudDetailStatus, asset.ready ? l10n.cloudReady : l10n.cloudProcessing),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                Expanded(child: SelectableText(value, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: Gap.md),
        _NameEditor(key: ValueKey(asset.id), asset: asset, onSaved: onSaved),
        if (asset.isVideo) PublishedOn(key: ValueKey('posts ${asset.id}'), assetId: asset.id),
      ],
    );
  }
}

/// The asset's name and description, edited in place and saved together.
class _NameEditor extends ConsumerStatefulWidget {
  const _NameEditor({super.key, required this.asset, required this.onSaved});
  final CloudAsset asset;
  final VoidCallback onSaved;

  @override
  ConsumerState<_NameEditor> createState() => _NameEditorState();
}

class _NameEditorState extends ConsumerState<_NameEditor> {
  late final _name = TextEditingController(text: widget.asset.name);
  late final _description = TextEditingController(text: widget.asset.description);
  var _busy = false;

  bool get _changed => _name.text.trim() != widget.asset.name || _description.text.trim() != widget.asset.description;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await ref
          .read(cloudApiProvider)
          .renameAsset(widget.asset.id, _name.text.trim(), description: _description.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.cloudSaved)));
        refreshCloudFrom(ref);
        widget.onSaved();
      }
    } on CloudException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([_name, _description]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MamField(
            label: l10n.cloudRename,
            labelWidth: 110,
            child: TextField(controller: _name),
          ),
          const SizedBox(height: Gap.sm),
          MamField(
            label: l10n.cloudDescription,
            labelWidth: 110,
            child: TextField(controller: _description, minLines: 2, maxLines: 6),
          ),
          const SizedBox(height: Gap.sm),
          Align(
            alignment: Alignment.centerRight,
            child: MamButton.primary(
              label: l10n.save,
              size: MamButtonSize.sm,
              onPressed: _busy || !_changed || _name.text.trim().isEmpty ? null : () => unawaited(_save()),
            ),
          ),
        ],
      ),
    );
  }
}

/// A cloud video streamed (HLS) with the account's token; a click or Space plays and
/// pauses (the control bar is under it, with the timeline).
class _CloudVideo extends StatelessWidget {
  const _CloudVideo({required this.player});
  final MediaPlayer player;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.space): () => unawaited(player.playOrPause())},
    child: Focus(
      autofocus: true,
      child: GestureDetector(onTap: () => unawaited(player.playOrPause()), child: player.buildView(context)),
    ),
  );
}
