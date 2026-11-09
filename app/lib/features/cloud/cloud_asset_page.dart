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
import 'widgets/cloud_details_panels.dart';
import 'widgets/cloud_marks.dart';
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
        ? MarkBar(assetId: asset.id, player: player, fps: asset.fps, duration: duration)
        : null;

    // The web's tabs, in its order (Markers first for what plays); the rest goes into "More".
    final panes = asset == null
        ? const <(MamTab, Widget)>[]
        : <(MamTab, Widget)>[
            if (video)
              (
                MamTab(label: l10n.cloudTabMarks),
                MarksPanel(assetId: asset.id, fps: asset.fps, duration: duration, player: player),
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
            IconButton(
              tooltip: l10n.shareLink,
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => unawaited(shareCloudItem(context, id: asset.id, folder: false, name: asset.name)),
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

/// A cloud video streamed (HLS) with the account's token, with simple controls.
class _CloudVideo extends StatefulWidget {
  const _CloudVideo({required this.player});
  final MediaPlayer player;

  @override
  State<_CloudVideo> createState() => _CloudVideoState();
}

class _CloudVideoState extends State<_CloudVideo> {
  StreamSubscription<Duration>? _position;
  StreamSubscription<bool>? _playing;

  MediaPlayer get _player => widget.player;

  @override
  void initState() {
    super.initState();
    _position = _player.positionStream.listen((_) {
      if (mounted) setState(() {});
    });
    _playing = _player.playingStream.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(_position?.cancel());
    unawaited(_playing?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = _player.duration.inMilliseconds / 1000.0;
    final position = _player.position.inMilliseconds / 1000.0;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.space): () => unawaited(_player.playOrPause())},
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(onTap: () => unawaited(_player.playOrPause()), child: _player.buildView(context)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                color: Colors.black54,
                child: Row(
                  children: [
                    IconButton(
                      color: Colors.white,
                      icon: Icon(_player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      onPressed: () => unawaited(_player.playOrPause()),
                    ),
                    Text(formatClock(position), style: const TextStyle(color: Colors.white, fontSize: 12)),
                    Expanded(
                      child: Slider(
                        value: duration <= 0 ? 0 : position.clamp(0, duration),
                        max: duration <= 0 ? 1 : duration,
                        onChanged: duration <= 0
                            ? null
                            : (v) => unawaited(_player.seek(Duration(milliseconds: (v * 1000).round()), fast: true)),
                      ),
                    ),
                    Text(formatClock(duration), style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
