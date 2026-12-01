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
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../domain/services/media_player.dart';
import '../../shared/player/asset_timeline.dart';
import '../../shared/player/logging.dart';
import '../../shared/player/mam_player.dart';
import '../../shared/player/player_parts.dart' show ClipRow;
import '../../shared/ui/ui.dart';
import '../../shared/widgets/menu_entries.dart';
import '../library/library_controller.dart';
import '../workspace/playback_clock.dart';
import 'cloud_account.dart';
import 'cloud_asset_details.dart';
import 'cloud_clipboard.dart' show refreshCloudFrom;
import 'cloud_downloads.dart';
import 'cloud_favorites.dart';
import 'widgets/asset_panels.dart';
import 'widgets/cloud_collection_panels.dart';
import 'widgets/cloud_publish.dart';
import 'widgets/cloud_share.dart';
import 'widgets/cloud_widgets.dart';
import 'widgets/mark_owner.dart';

enum _Download { original, preview, library }

/// A cloud file's page, as the web's asset page (components/asset/asset-page.tsx): a header
/// (back, type, name with its media ID and folder, state, resolution and facts, Share,
/// Download, ⋯), then the media (player and timeline for what plays) beside resizable side
/// tabs (Markers, Info, Metadata, Collection & CC, Versions); on phones the media on top.
class CloudAssetPage extends ConsumerStatefulWidget {
  const CloudAssetPage({super.key, required this.assetId, this.initial, this.startAt});

  final int assetId;

  /// As listed (shown at once while the latest is read).
  final CloudAsset? initial;

  /// Seconds to start at (the marker a search matched).
  final double? startAt;

  @override
  ConsumerState<CloudAssetPage> createState() => _CloudAssetPageState();
}

class _CloudAssetPageState extends ConsumerState<CloudAssetPage> with TickerProviderStateMixin {
  CloudAsset? _asset;
  String? _error;
  MediaPlayer? _player;
  PlaybackClock? _clock;
  final _playerKey = GlobalKey<MamPlayerState>();
  late final AssetLogging _logging;
  String? _tab;
  MarkDraft? _draft;
  int? _selectedMark;
  double _mediaDuration = 0;
  String? _folder;

  MarkOwner get _owner => CloudMarkOwner(widget.assetId);
  List<CloudMark> get _marks => ref.read(cloudAssetDetailsProvider(widget.assetId)).marks.value ?? const [];

  @override
  void initState() {
    super.initState();
    _asset = widget.initial;
    _logging = AssetLogging(
      canEdit: true,
      save: (m) => saveMarkOf(ref, _owner, m),
      marks: () => _marks,
      say: (text) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      },
    )..addListener(() => setState(() {}));
    _open();
    unawaited(_load());
    HardwareKeyboard.instance.addHandler(_escape);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_escape);
    _logging.dispose();
    _clock?.dispose();
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final asset = await ref.read(cloudApiProvider).asset(widget.assetId);
      if (!mounted) return;
      setState(() => _asset = asset);
      _open();
      unawaited(_loadFolder(asset));
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _loadFolder(CloudAsset asset) async {
    final bin = asset.binId;
    if (bin == null || bin <= 0) return;
    try {
      final found = await ref.read(cloudApiProvider).binsById([bin]);
      if (mounted && found.isNotEmpty) setState(() => _folder = found.first.name);
    } on CloudException {
      // The folder's name is a nicety; the page works without it.
    }
  }

  bool get _playable {
    final a = _asset;
    return a != null && (a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio);
  }

  /// What plays, with its preview ready: its player (once).
  void _open() {
    final asset = _asset;
    if (_player != null || asset == null || !_playable || !asset.ready || asset.hlsUrls.isEmpty) return;
    final client = ref.read(cloudClientProvider);
    final url = client.absolute(asset.hlsUrls.first);
    final player = _player = ref.read(mediaPlayerFactoryProvider)();
    _clock = PlaybackClock(player, vsync: this, duration: asset.durationSec);
    _mediaDuration = asset.durationSec;
    unawaited(
      player.openUrl(url, headers: client.mediaHeaders(url)).then((_) {
        final start = widget.startAt;
        if (start != null && start > 0) _clock?.seek(start);
      }),
    );
  }

  /// A signed address can expire while the page is open: read the asset again and reopen.
  Future<void> _retry() async {
    final player = _player;
    if (player == null) return;
    try {
      final asset = await ref.read(cloudApiProvider).asset(widget.assetId);
      if (!mounted || asset.hlsUrls.isEmpty) return;
      setState(() => _asset = asset);
      final client = ref.read(cloudClientProvider);
      final url = client.absolute(asset.hlsUrls.first);
      await player.openUrl(url, headers: client.mediaHeaders(url));
    } on CloudException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go('/library');

  /// Esc returns to the results (not while typing, with a dialog or menu open, nor with the
  /// mark form open); with the logging bar open it closes that instead.
  bool _escape(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape || !mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (_draft != null || (_playerKey.currentState?.fullscreen ?? false)) return false;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null && focused.findAncestorWidgetOfExactType<EditableText>() != null) return false;
    if (_logging.quick != null) {
      _logging.close();
    } else {
      _back();
    }
    return true;
  }

  double get _playhead => _clock?.position.value ?? 0;
  void _seek(double s) => _clock?.seek(s);
  double get _fps => (_asset?.fps ?? 25) > 0 ? _asset!.fps : 25;

  void _editMark(CloudMark m) {
    setState(() {
      _tab = 'markers';
      _draft = MarkDraft.of(m);
    });
  }

  void _selectMark(CloudMark m) {
    setState(() => _selectedMark = m.id);
    _seek(m.start);
    if (!m.marker) {
      _logging
        ..setIn(m.start)
        ..setOut(m.end);
    }
  }

  // ---- downloads -----------------------------------------------------------------------------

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
    if (item != null) unawaited(context.push(item.isImage ? '/local/image/${item.id}' : '/local/video/${item.id}'));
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

  // ---- the header's menus ---------------------------------------------------------------------

  Future<void> _moveOrCopy(bool move) async {
    final l10n = context.l10n;
    final asset = _asset;
    if (asset == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final target = await pickCloudFolder(
      context,
      ref,
      title: move ? l10n.cloudMoveTo : l10n.cloudCopyTo,
      confirmLabel: move ? l10n.cloudMoveHere : l10n.cloudCopyHere,
    );
    if (target == null || !mounted) return;
    final api = ref.read(cloudApiProvider);
    try {
      move ? await api.moveAssets([asset.id], target.$1) : await api.copyAssets([asset.id], target.$1);
      messenger.showSnackBar(SnackBar(content: Text(move ? l10n.cloudMoved(1) : l10n.cloudCopied(1))));
      refreshCloudFrom(ref);
      if (move) unawaited(_load());
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _remove() async {
    final l10n = context.l10n;
    final asset = _asset;
    if (asset == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirmAction(
      context,
      title: l10n.cloudDeleteTitle(asset.name),
      message: l10n.cloudDeleteText,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(cloudApiProvider).deleteAssets([asset.id]);
      refreshCloudFrom(ref);
      if (mounted) _back();
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  List<MenuEntry> _moreMenu() {
    final l10n = context.l10n;
    final asset = _asset!;
    return [
      MenuItem(
        label: l10n.assetDownloadOriginal,
        icon: LucideIcons.download,
        onSelect: () => unawaited(_download(_Download.original)),
      ),
      MenuItem(
        label: l10n.assetDownloadProxy,
        icon: LucideIcons.download,
        enabled: asset.hasPreview,
        onSelect: () => unawaited(_download(_Download.preview)),
      ),
      if (_localId == null)
        MenuItem(
          label: l10n.cloudDownloadToLibrary,
          icon: LucideIcons.hardDrive,
          onSelect: () => unawaited(_download(_Download.library)),
        )
      else
        MenuItem(label: l10n.assetOpenLocal, icon: LucideIcons.laptop, onSelect: _openLocal),
      MenuItem(
        label: l10n.assetCopyMediaId,
        icon: LucideIcons.copy,
        onSelect: () {
          unawaited(
            Clipboard.setData(
              ClipboardData(text: asset.details.mediaId.isNotEmpty ? asset.details.mediaId : '${asset.id}'),
            ),
          );
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l10n.assetCopied), duration: const Duration(seconds: 1)));
        },
      ),
      const MenuSeparator(),
      MenuItem(label: l10n.assetMoveTo, icon: LucideIcons.folderInput, onSelect: () => unawaited(_moveOrCopy(true))),
      MenuItem(label: l10n.assetCopyTo, icon: LucideIcons.files, onSelect: () => unawaited(_moveOrCopy(false))),
      const MenuSeparator(),
      MenuItem(
        label: l10n.assetMoveToBin,
        icon: LucideIcons.trash2,
        danger: true,
        onSelect: () => unawaited(_remove()),
      ),
    ];
  }

  List<MenuEntry> _shareMenu() {
    final l10n = context.l10n;
    final asset = _asset!;
    return [
      MenuItem(
        label: l10n.assetShareLink,
        icon: LucideIcons.link2,
        onSelect: () => unawaited(shareCloudItem(context, id: asset.id, folder: false, name: asset.name)),
      ),
      if (asset.isVideo)
        MenuItem(
          label: l10n.assetPublish,
          icon: LucideIcons.megaphone,
          onSelect: () => unawaited(
            showPublishDialog(
              context,
              asset: asset,
              trims: [
                for (final m in _marks)
                  if (!m.marker) m,
              ],
            ),
          ),
        ),
    ];
  }

  List<MenuEntry> _downloadMenu() {
    final l10n = context.l10n;
    final asset = _asset!;
    return [
      MenuItem(
        label: l10n.assetOriginalFile,
        icon: LucideIcons.fileVideo,
        onSelect: () => unawaited(_download(_Download.original)),
      ),
      MenuItem(
        label: l10n.assetProxyFile,
        icon: LucideIcons.film,
        enabled: asset.hasPreview,
        onSelect: () => unawaited(_download(_Download.preview)),
      ),
    ];
  }

  /// Right-click on empty timeline: logging at that exact time.
  List<MenuEntry> _timelineMenu(double s) {
    final l10n = context.l10n;
    final inP = _logging.inPoint, outP = _logging.outPoint;
    return [
      MenuItem(
        label: l10n.timelinePlayFromHere,
        icon: LucideIcons.play,
        onSelect: () {
          _seek(s);
          _playerKey.currentState?.play();
        },
      ),
      MenuItem(label: l10n.assetGoToFrame, icon: LucideIcons.arrowRightSquare, onSelect: () => _seek(s)),
      const MenuSeparator(),
      MenuItem(
        label: l10n.playerAddMarkerHere,
        icon: LucideIcons.bookmark,
        shortcut: 'M',
        onSelect: () {
          _seek(s);
          _logging.addMarker(s);
        },
      ),
      MenuItem(
        label: l10n.assetSetInHere,
        icon: LucideIcons.arrowRightSquare,
        shortcut: 'I',
        onSelect: () {
          _seek(s);
          _logging.markIn(s);
        },
      ),
      MenuItem(
        label: inP != null && s > inP ? l10n.assetSetOutAndName : l10n.assetSetOutHere,
        icon: LucideIcons.arrowLeftSquare,
        shortcut: 'O',
        enabled: !(inP != null && s <= inP),
        onSelect: () {
          _seek(s);
          _logging.markOut(context, s);
        },
      ),
      if (inP != null || outP != null)
        MenuItem(label: l10n.playerClearInOut, icon: LucideIcons.x, shortcut: 'X', onSelect: _logging.clearMarks),
      if (inP != null && outP != null && outP > inP)
        MenuItem(
          label: l10n.playerMakeTrim,
          icon: LucideIcons.scissors,
          onSelect: () => _logging.addTrim(context, outP),
        ),
      const MenuSeparator(),
      MenuItem(
        label: l10n.copyTimecode,
        icon: LucideIcons.copy,
        onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: timecode(s, _fps)))),
      ),
    ];
  }

  // ---- building -----------------------------------------------------------------------------

  ({Widget stage, Widget? timeline}) _media(BuildContext context, CloudAsset asset, List<CloudMark> marks) {
    final c = context.mam;
    final l10n = context.l10n;
    final player = _player, clock = _clock;
    Widget stage;
    if (_playable) {
      final poster = CloudThumbnail(asset: asset, fit: BoxFit.contain, width: 1024);
      stage = player == null || clock == null
          ? PlayerUnavailable(poster: poster, message: asset.ready ? l10n.assetNoProxyYet : l10n.cloudProcessing)
          : MamPlayer(
              key: _playerKey,
              player: player,
              clock: clock,
              duration: asset.durationSec,
              fps: _fps,
              marks: marks,
              inPoint: _logging.inPoint,
              outPoint: _logging.outPoint,
              onMarkIn: _logging.markIn,
              onMarkOut: (s) => _logging.markOut(context, s),
              onAddMarker: _logging.addMarker,
              onAddTrim: (s) => _logging.addTrim(context, s),
              onClearMarks: _logging.clearMarks,
              overlay: _logging.overlay(context, _fps),
              keys: PlayerKeys.window,
              audio: asset.kind == CloudMediaKind.audio,
              poster: poster,
              fileName: asset.name,
              onRetry: _retry,
              onDuration: (d) => setState(() => _mediaDuration = d),
            );
    } else {
      stage = ColoredBox(
        color: c.stage,
        child: !asset.ready
            ? Center(
                child: Text(l10n.cloudProcessing, style: const TextStyle(color: Colors.white70)),
              )
            : asset.kind == CloudMediaKind.other
            ? _DocumentStage(asset: asset)
            : InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: CloudThumbnail(asset: asset, fit: BoxFit.contain, width: 2048),
                ),
              ),
      );
    }
    final timeline = _playable && clock != null
        ? AssetTimeline(
            duration: _mediaDuration > 0 ? _mediaDuration : 1,
            fps: _fps,
            time: clock.position,
            marks: marks,
            inPoint: _logging.inPoint,
            outPoint: _logging.outPoint,
            selectedMark: _selectedMark,
            onSeek: _seek,
            onSelectMark: _selectMark,
            onEditMark: _editMark,
            onInPoint: _logging.markIn,
            onOutPoint: _logging.moveOut,
            markMenu: (m) => markMenu(
              context,
              ref,
              owner: _owner,
              mark: m,
              fps: _fps,
              canEdit: true,
              onPlay: _selectMark,
              onEdit: _editMark,
            ),
            bodyMenu: _timelineMenu,
          )
        : null;
    return (stage: stage, timeline: timeline);
  }

  Widget _side(BuildContext context, CloudAsset asset) {
    final c = context.mam;
    final l10n = context.l10n;
    final local = _localId != null;
    final tabs = <(String, MamTab, Widget)>[
      if (_playable)
        (
          'markers',
          MamTab(label: l10n.assetTabMarkers),
          AssetMarksPanel(
            owner: _owner,
            name: asset.name,
            fps: _fps,
            canEdit: true,
            selected: _selectedMark,
            onSelect: _selectMark,
            onSeek: _seek,
            draft: _draft,
            setDraft: (d) => setState(() => _draft = d),
            playhead: () => _playhead,
            onAddMarker: _player == null ? null : () => _logging.addMarker(_playhead),
            onAddTrim: _player == null ? null : () => _logging.addTrim(context, _playhead),
          ),
        ),
      (
        'info',
        MamTab(label: l10n.assetTabInfo),
        AssetInfoPanel(
          key: ValueKey('info ${asset.id} ${asset.name} ${asset.description}'),
          asset: asset,
          canEdit: true,
          onSaved: () => unawaited(_load()),
          extra: local
              ? Row(
                  children: [
                    Icon(LucideIcons.laptop, size: 14, color: c.fgMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(l10n.cloudOnThisDeviceText, style: TextStyle(fontSize: 12, color: c.fgMuted)),
                    ),
                    MamButton(label: l10n.open, size: MamButtonSize.xs, onPressed: _openLocal),
                  ],
                )
              : null,
        ),
      ),
      ('metadata', MamTab(label: l10n.assetTabMetadata), AssetMetadataAndTags(assetId: asset.id, canEdit: true)),
      ('collection', MamTab(label: l10n.assetTabCollection), CollectionPanel(assetId: asset.id, player: _player)),
      ('versions', MamTab(label: l10n.assetTabVersions), VersionsPanel(assetId: asset.id)),
    ];
    final wanted = _tab ?? (_playable ? 'markers' : 'info');
    final index = tabs.indexWhere((t) => t.$1 == wanted).clamp(0, tabs.length - 1);
    return Material(
      color: c.surface1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MamTabs(
            tabs: [for (final t in tabs) t.$2],
            selected: index,
            moreLabel: l10n.tabMore,
            minTabWidth: 64,
            onSelected: (i) => setState(() => _tab = tabs[i].$1),
          ),
          Expanded(
            child: IndexedStack(index: index, children: [for (final t in tabs) t.$3]),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final asset = _asset;
    if (asset == null) {
      return Scaffold(
        backgroundColor: c.surface0,
        body: Center(
          child: _error != null
              ? Text(_error!, style: TextStyle(color: c.fgMuted))
              : const CircularProgressIndicator.adaptive(),
        ),
      );
    }
    final marks = _playable
        ? ref.watch(cloudAssetDetailsProvider(asset.id).select((d) => d.marks.value)) ?? const <CloudMark>[]
        : const <CloudMark>[];
    final downloading = ref
        .watch(cloudDownloadsProvider)
        .any((d) => d.assetId == asset.id && d.stage == DownloadStage.running);
    final header = _AssetHeader(
      asset: asset,
      folder: _folder,
      onBack: _back,
      onFolder: () => context.go('/library'),
      shareMenu: _shareMenu,
      downloadMenu: _downloadMenu,
      moreMenu: _moreMenu,
      downloading: downloading,
    );
    final parts = _media(context, asset, marks);
    final media = ColoredBox(
      color: c.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: parts.stage),
          ?parts.timeline,
        ],
      ),
    );
    final side = _side(context, asset);
    return Scaffold(
      backgroundColor: c.surface0,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  if (box.maxWidth < 768) {
                    // Phones: the media at 16:9, then the side panel (420 px at least).
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // (The web puts the timeline inside the 16:9 box too; on an iPhone the
                          // picture keeps the 16:9 and the timeline follows it.)
                          AspectRatio(aspectRatio: 16 / 9, child: parts.stage),
                          ?parts.timeline,
                          SizedBox(
                            height: (box.maxHeight - box.maxWidth * 9 / 16).clamp(420.0, double.infinity),
                            child: side,
                          ),
                        ],
                      ),
                    );
                  }
                  return _AssetSplit(main: media, side: side);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The web's resizable panels for the asset page: the media at least 45 %, the side 32 % by
/// default, at least 320 px and at most 50 %, with a 4 px separator that turns the accent.
class _AssetSplit extends StatefulWidget {
  const _AssetSplit({required this.main, required this.side});
  final Widget main;
  final Widget side;

  static double? _remembered;

  @override
  State<_AssetSplit> createState() => _AssetSplitState();
}

class _AssetSplitState extends State<_AssetSplit> {
  double _fraction = _AssetSplit._remembered ?? 0.32;
  bool _hover = false;
  bool _drag = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return LayoutBuilder(
      builder: (context, box) {
        final total = box.maxWidth;
        final max = total * 0.5;
        final min = (320.0).clamp(0.0, total * 0.55);
        final side = (total * _fraction).clamp(min, max < min ? min : max);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: widget.main),
            MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => setState(() => _drag = true),
                onHorizontalDragEnd: (_) => setState(() => _drag = false),
                onHorizontalDragUpdate: (d) => setState(() {
                  _fraction = ((side - d.delta.dx) / total).clamp(min / total, 0.5);
                  _AssetSplit._remembered = _fraction;
                }),
                onDoubleTap: () => setState(() => _fraction = _AssetSplit._remembered = 0.32),
                child: Container(
                  width: 4,
                  color: _drag
                      ? c.accent
                      : _hover
                      ? c.accent.withValues(alpha: 0.6)
                      : c.surface0,
                ),
              ),
            ),
            SizedBox(width: side, child: widget.side),
          ],
        );
      },
    );
  }
}

/// The page's header (the web's `AssetHeader`).
class _AssetHeader extends ConsumerWidget {
  const _AssetHeader({
    required this.asset,
    required this.folder,
    required this.onBack,
    required this.onFolder,
    required this.shareMenu,
    required this.downloadMenu,
    required this.moreMenu,
    required this.downloading,
  });
  final CloudAsset asset;
  final String? folder;
  final VoidCallback onBack;
  final VoidCallback onFolder;
  final List<MenuEntry> Function() shareMenu;
  final List<MenuEntry> Function() downloadMenu;
  final List<MenuEntry> Function() moreMenu;
  final bool downloading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final width = MediaQuery.sizeOf(context).width;
    final md = width >= 768, lg = width >= 1024, sm = width >= 640;
    final (icon, tone) = switch (asset.kind) {
      CloudMediaKind.video => (LucideIcons.film, c.typeVideo),
      CloudMediaKind.image => (LucideIcons.image, c.typeImage),
      CloudMediaKind.audio => (LucideIcons.music, c.typeAudio),
      CloudMediaKind.other => (LucideIcons.fileText, c.typeDoc),
    };
    final f = asset.details;
    final playable = asset.kind == CloudMediaKind.video || asset.kind == CloudMediaKind.audio;
    // Ready / processing, in broadcast tally colours (nothing when merely available).
    final (String, Color)? state = !asset.ready || (playable && asset.hlsUrls.isEmpty && !f.completed)
        ? (l10n.assetStateProcessing, c.cued)
        : f.completed || asset.hasPreview
        ? (l10n.assetStateReady, c.ready)
        : null;
    final res = resolutionClass(asset.width, asset.height);
    final facts = [
      if (asset.kind == CloudMediaKind.video) ...[
        if (asset.width > 0 && asset.height > 0) '${asset.width}×${asset.height}',
        '${fpsLabel(asset.fps)}p',
        if (f.audioChannels > 0) '${f.audioChannels} ch',
        if (asset.format.isNotEmpty) asset.format,
      ] else if (asset.kind == CloudMediaKind.image) ...[
        if (asset.width > 0 && asset.height > 0) '${asset.width}×${asset.height}',
        if (asset.format.isNotEmpty) asset.format,
      ] else if (asset.kind == CloudMediaKind.audio) ...[
        if (f.audioChannels > 0) '${f.audioChannels} ch',
        if (asset.format.isNotEmpty) asset.format,
        if (asset.size > 0) formatBytes(asset.size),
      ] else ...[
        if (asset.format.isNotEmpty) asset.format,
        if (asset.size > 0) formatBytes(asset.size),
      ],
      if (playable && asset.durationSec > 0) timecode(asset.durationSec, asset.fps),
    ].join(' · ');
    final starred = ref.watch(cloudFavoritesProvider.select((list) => list.any((a) => a.id == asset.id)));
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.symmetric(horizontal: md ? 12 : 8),
      decoration: BoxDecoration(
        color: c.surface0,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: ClipRow(
        children: [
          _GhostIcon(icon: LucideIcons.arrowLeft, tooltip: l10n.assetBackEsc, onTap: onBack),
          const SizedBox(width: 8),
          Icon(icon, size: 16, color: tone),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: asset.name,
                  waitDuration: MamMotion.tooltip,
                  child: SelectableText(
                    asset.name,
                    maxLines: 1,
                    style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg, height: 1.4),
                  ),
                ),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        f.mediaId.isNotEmpty ? f.mediaId : '#${asset.id}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MamType.mono(size: 11, color: c.fgFaint),
                      ),
                    ),
                    if (folder != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: _FolderLink(name: folder!, onTap: onFolder),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (md) ...[
            const SizedBox(width: 8),
            if (state != null) ...[Pill(label: state.$1, color: state.$2, dot: true), const SizedBox(width: 6)],
            if (res.isNotEmpty) ...[Pill(label: res), const SizedBox(width: 6)],
            if (lg && facts.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width * 0.3),
                child: Tooltip(
                  message: l10n.assetFactsTip,
                  waitDuration: MamMotion.tooltip,
                  child: Text(
                    facts,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MamType.mono(size: 11, color: c.fgMuted),
                  ),
                ),
              ),
          ],
          const SizedBox(width: 8),
          _GhostIcon(
            icon: starred ? Icons.star_rounded : Icons.star_border_rounded,
            color: starred ? c.warn : null,
            tooltip: starred ? l10n.removeFromFavorites : l10n.addToFavorites,
            onTap: () => ref.read(cloudFavoritesProvider.notifier).toggle(asset),
          ),
          if (sm) ...[
            const SizedBox(width: 8),
            Builder(
              builder: (anchor) => MamButton(
                label: l10n.assetShare,
                icon: LucideIcons.share2,
                trailingIcon: LucideIcons.chevronDown,
                onPressed: asset.ready
                    ? () => unawaited(showMenuEntriesAt(anchor, shareMenu(), alignEnd: false))
                    : null,
              ),
            ),
            const SizedBox(width: 8),
            Builder(
              builder: (anchor) => MamButton(
                label: l10n.assetDownload,
                icon: downloading ? null : LucideIcons.download,
                trailingIcon: LucideIcons.chevronDown,
                onPressed: downloading ? null : () => unawaited(showMenuEntriesAt(anchor, downloadMenu())),
              ),
            ),
          ],
          const SizedBox(width: 8),
          Builder(
            builder: (anchor) => _GhostIcon(
              icon: LucideIcons.moreHorizontal,
              tooltip: l10n.assetMore,
              onTap: () => unawaited(
                showMenuEntriesAt(anchor, [if (!sm) ...shareMenu(), if (!sm) const MenuSeparator(), ...moreMenu()]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A ghost icon button, 32 × 32 (the header's Back and ⋯).
class _GhostIcon extends StatefulWidget {
  const _GhostIcon({required this.icon, required this.tooltip, required this.onTap, this.color});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;

  @override
  State<_GhostIcon> createState() => _GhostIconState();
}

class _GhostIconState extends State<_GhostIcon> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = isDesktopPlatform ? 32.0 : 44.0;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: MamMotion.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(color: _hover ? c.surface4 : null, borderRadius: BorderRadius.circular(6)),
              child: Icon(
                widget.icon,
                size: isDesktopPlatform ? 16 : 20,
                color: widget.color ?? (_hover ? c.fg : c.fgMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FolderLink extends StatefulWidget {
  const _FolderLink({required this.name, required this.onTap});
  final String name;
  final VoidCallback onTap;

  @override
  State<_FolderLink> createState() => _FolderLinkState();
}

class _FolderLinkState extends State<_FolderLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final color = _hover ? c.fg : c.fgFaint;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.folder, size: 12, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A document on the stage: its kind, name and size, and the way to read it (Quick Look;
/// Space does the same).
class _DocumentStage extends ConsumerStatefulWidget {
  const _DocumentStage({required this.asset});
  final CloudAsset asset;

  @override
  ConsumerState<_DocumentStage> createState() => _DocumentStageState();
}

class _DocumentStageState extends ConsumerState<_DocumentStage> {
  var _busy = false;

  /// Reads the file (once, into a cache) and shows it in Quick Look.
  Future<void> _quickLook() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final path = await ref.read(cloudDownloadsProvider.notifier).fetchForPreview(widget.asset);
      await ref.read(platformServicesProvider).quickLook([path]);
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on FileSystemException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.cloudDownloadFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final asset = widget.asset;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.space): () => unawaited(_quickLook())},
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
                  icon: _busy ? null : LucideIcons.eye,
                  label: _busy ? l10n.cloudPreparingPreview(asset.name) : l10n.quickLook,
                  onPressed: _busy ? null : () => unawaited(_quickLook()),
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
