import 'dart:async';
import 'dart:math' as math;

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
import '../../shared/layout/compact_panel.dart';
import '../../shared/player/asset_timeline.dart';
import '../../shared/player/logging.dart';
import '../../shared/player/mam_player.dart';
import '../../shared/player/player_parts.dart' show ClipRow;
import '../../shared/ui/results/asset_card.dart' show resolutionClass;
import '../../shared/ui/ui.dart';
import '../../shared/widgets/menu_entries.dart';
import '../image_edit/open_image_editor.dart';
import '../library/library_controller.dart';
import '../workspace/playback_clock.dart';
import 'cloud_account.dart';
import 'cloud_asset_details.dart';
import 'cloud_asset_ocr.dart';
import 'cloud_asset_people.dart';
import 'cloud_asset_rating.dart';
import 'cloud_asset_tabs.dart';
import 'cloud_asset_transcript.dart';
import 'cloud_asset_viewers.dart';
import 'cloud_asset_vision.dart';
import 'cloud_capabilities.dart';
import 'cloud_clipboard.dart' show refreshCloudFrom;
import 'cloud_downloads.dart';
import 'metadata_copy.dart' show copiedMetadataProvider, copyMetadataOf;
import 'search/media_search.dart' show MediaEngine, mediaEngineProvider, mediaSearchProvider;
import 'widgets/asset_panels.dart';
import 'widgets/cloud_collection_panels.dart';
import 'widgets/cloud_publish.dart';
import 'widgets/cloud_share.dart';
import 'widgets/cloud_widgets.dart';
import 'widgets/mark_batch_trims.dart';
import 'widgets/mark_owner.dart';
import 'widgets/paste_metadata_dialog.dart' show showPasteMetadata;

enum _Download { original, preview, library }

/// Light, like the other lanes, so the dark label reads on it in both themes (`hsl(200 85% 72%)`).
const _speechLaneColor = Color(0xFF85CFF5);

/// What was picked on the timeline, for its tab to show (`n` tells a new pick from an old one).
typedef _Focus = ({String kind, int id, int n});

/// A cloud file's page, as the web's asset page (components/asset/asset-page.tsx): a header
/// (back, type, name with its media ID and folder, rating, state, resolution and facts, Edit,
/// Share, Download, ⋯), then the media (player and timeline for what plays, the photo viewer,
/// the document viewer) beside resizable side tabs (Markers, Info, Metadata, Transcript, People,
/// OCR, Collection & CC, Versions, each where it applies); on phones the media on top. Phones
/// under 600 pt keep one header row (back, name, ⋯), a 16:9 picture and the tabs under it.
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
  String? _openedSource;
  PlaybackClock? _clock;
  final _playerKey = GlobalKey<MamPlayerState>();
  late final AssetLogging _logging;

  /// Holds the focus of the tabs' fields (tags, metadata, a marker's name…): typing in one on a
  /// phone gives the tabs the room above the keyboard.
  late final FocusNode _tabsFocus = FocusNode(canRequestFocus: false, skipTraversal: true)
    ..addListener(() => setState(() {}));

  /// The phone page's scroll (back to the top while typing: the field's room is the window's).
  final _phoneScroll = ScrollController();

  /// The tab picked (or asked for with `&tab=`); null: the one the asset has most to show in.
  String? _tab;
  String? _askedTab;
  int? _seenMarks;
  MarkDraft? _draft;

  /// The draft was opened from the timeline (Esc closes it; it does not take the keyboard).
  bool _quietDraft = false;
  int? _selectedMark;
  _Focus? _focus;
  double _mediaDuration = 0;
  String? _folder;

  /// The folder's rights (`auth`), which count for the asset too.
  Map<String, dynamic> _folderAuth = const {};

  /// The caption track picked in Collection & CC, and its cues.
  ({int? id, List<PlayerCaption> cues}) _captions = (id: null, cues: const []);

  /// The playhead while there is no player (photos, documents).
  final _still = ValueNotifier<double>(0);

  MarkOwner get _owner => CloudMarkOwner(widget.assetId);
  List<CloudMark> get _marks => ref.read(cloudAssetDetailsProvider(widget.assetId)).marks.value ?? const [];

  @override
  void initState() {
    super.initState();
    _asset = widget.initial;
    _logging = AssetLogging(
      canEdit: true,
      save: (m) => saveMarkOf(ref, _owner, m),
      remove: (m) => deleteMarkOf(ref, _owner, m),
      marks: () => _marks,
      say: (text) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      },
      notify: (n) {
        if (mounted) showLoggingNotice(context, n);
      },
      fps: () => _fps,
    )..addListener(() => setState(() {}));
    _open();
    unawaited(_load());
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A link to another tab of the open asset switches to it (old names: captions → collection, tags → metadata).
    String? asked;
    try {
      asked = GoRouterState.of(context).uri.queryParameters['tab'];
    } on GoError {
      asked = null;
    }
    if (asked != _askedTab) {
      _askedTab = asked;
      if (asked != null && asked.isNotEmpty) _tab = asked;
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _tabsFocus.dispose();
    _phoneScroll.dispose();
    _logging.dispose();
    _clock?.dispose();
    _still.dispose();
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
      if (mounted && found.isNotEmpty) {
        final auth = found.first.raw['auth'];
        setState(() {
          _folder = found.first.name;
          _folderAuth = auth is Map ? auth.cast<String, dynamic>() : const {};
        });
      }
    } on CloudException {
      // The folder's name is a nicety; the page works without it.
    }
  }

  bool get _playable {
    final a = _asset;
    return a != null && (a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio);
  }

  /// Rights on the asset (the web's `useAssetAccess`): any of its own as listed, as read by id,
  /// or its folder's grants it.
  bool _may(String key) {
    Map<Object?, Object?>? of(Object? a) => a is Map ? a.cast<Object?, Object?>() : null;
    final sources = [
      of(widget.initial?.raw['authorization']),
      of(_asset?.raw['authorization']),
      if (_folderAuth.isNotEmpty) _folderAuth,
    ].whereType<Map<Object?, Object?>>().toList();
    return sources.any((s) => s[key] == true);
  }

  bool get _canEdit => _may('canEdit') || _may('canWrite');
  bool get _canDownload => _may('canDownload');

  /// The HLS rendition to play, when there is one the app may use.
  String? get _source {
    final asset = _asset;
    if (asset == null || !asset.ready) return null;
    final client = ref.read(cloudClientProvider);
    return [
      ...asset.hlsUrls,
      ?asset.proxyUrl,
    ].map(client.absolute).where((url) => isPublicMediaUrl(url, client.server)).firstOrNull;
  }

  /// What plays: its player (once), with the timeline, even while there is nothing to play yet.
  void _open() {
    final asset = _asset;
    if (asset == null || !_playable || !asset.ready) return;
    final client = ref.read(cloudClientProvider);
    final player = _player ??= ref.read(mediaPlayerFactoryProvider)();
    _clock ??= PlaybackClock(player, vsync: this, duration: asset.durationSec);
    _mediaDuration = asset.durationSec;
    final url = _source;
    if (url == null || _openedSource != null) return;
    _openedSource = url;
    unawaited(
      player.openUrl(url, headers: client.mediaHeaders(url)).then((_) {
        final start = widget.startAt;
        if (mounted && start != null && start > 0) _clock?.seek(start);
      }),
    );
  }

  /// A signed address can expire while the page is open: read the asset again and reopen.
  Future<void> _retry() async {
    final player = _player;
    if (player == null) return;
    try {
      final asset = await ref.read(cloudApiProvider).asset(widget.assetId);
      if (!mounted) return;
      setState(() => _asset = asset);
      final client = ref.read(cloudClientProvider);
      final url = _source;
      if (url == null) return;
      _openedSource = url;
      await player.openUrl(url, headers: client.mediaHeaders(url));
    } on CloudException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go('/library');

  bool get _typing {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null && focused.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Esc returns to the results (not while typing, with a dialog or menu open, nor with a mark
  /// being written); a mark opened from the timeline closes first; with the logging bar open it
  /// closes that instead. Del, F2 and Enter act on the mark picked on the timeline or the list.
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (_typing) return false;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_draft != null && _quietDraft) {
        setState(() => _draft = null);
        return true;
      }
      if (_draft != null || (_playerKey.currentState?.fullscreen ?? false)) return false;
      if (_logging.quick != null) {
        _logging.close();
      } else {
        _back();
      }
      return true;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) return false;
    final m = _selectedMark == null ? null : _marks.where((x) => x.id == _selectedMark).firstOrNull;
    if (m == null) return false;
    if ((key == LogicalKeyboardKey.delete || key == LogicalKeyboardKey.backspace) && _canEdit) {
      unawaited(
        removeMarks(context, ref, owner: _owner, marks: [m]).then((gone) {
          if (!gone || !mounted) return;
          setState(() {
            if (_selectedMark == m.id) _selectedMark = null;
            if (_draft?.id == m.id) _draft = null;
          });
          // A deleted trim's range stops being in and out.
          if (!m.marker) {
            if (_logging.inPoint == m.start) _logging.setIn(null);
            if (_logging.outPoint == m.end) _logging.setOut(null);
          }
        }),
      );
      return true;
    }
    if (key == LogicalKeyboardKey.f2 && _canEdit) {
      unawaited(renameMark(context, ref, owner: _owner, mark: m));
      return true;
    }
    if (key == LogicalKeyboardKey.enter) {
      _selectMark(m);
      _playerKey.currentState?.play();
      return true;
    }
    return false;
  }

  double get _playhead => _clock?.position.value ?? 0;
  void _seek(double s) => _clock?.seek(s);
  double get _fps => (_asset?.fps ?? 25) > 0 ? _asset!.fps : 25;

  void _editMark(CloudMark m) {
    if (!_canEdit) return;
    setState(() {
      _tab = 'markers';
      _draft = MarkDraft.of(m);
      _quietDraft = false;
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

  /// A marker or trim picked on the timeline: its list, with it open for editing without taking
  /// the keyboard from the player. Changes not yet saved to another one stay.
  void _pickMark(CloudMark m) {
    _selectMark(m);
    setState(() => _tab = 'markers');
    if (!_canEdit) return;
    final draft = _draft;
    final before = draft == null || draft.id <= 0 ? null : _marks.where((x) => x.id == draft.id).firstOrNull;
    final untouched =
        draft == null ||
        (before != null &&
            draft.name == before.name &&
            draft.description == before.description &&
            (draft.inS * 1000).round() == (before.start * 1000).round() &&
            (draft.marker || (draft.outS * 1000).round() == (before.end * 1000).round()));
    if (untouched) {
      setState(() {
        _draft = MarkDraft.of(m, quiet: true);
        _quietDraft = true;
      });
    }
  }

  /// Text in the picture, speech or a face picked on the timeline: its tab, at that item.
  void _pickItem(String lane, Object id) {
    if (lane != 'text' && lane != 'speech' && lane != 'people') return;
    final n = id is num ? id.toInt() : int.tryParse('$id');
    if (n == null) return;
    setState(() {
      _tab = lane == 'speech' ? 'transcript' : lane;
      _focus = (kind: lane, id: n, n: (_focus?.n ?? 0) + 1);
    });
  }

  void _setInOut(double a, double b) {
    _logging
      ..setIn(a)
      ..setOut(b);
    _seek(a);
  }

  Future<void> _makeTrims(String name, List<({double start, double end})> ranges) =>
      makeTrims(context, ref, owner: _owner, name: name, ranges: ranges, fps: _fps);

  void _copy(String text) => unawaited(Clipboard.setData(ClipboardData(text: text)));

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

  void _copyLink(CloudAsset asset) {
    final server = ref.read(cloudClientProvider).server;
    _copy('$server/asset/?id=${asset.id}');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.assetLinkCopied), duration: const Duration(seconds: 2)));
  }

  List<MenuEntry> _moreMenu() {
    final l10n = context.l10n;
    final asset = _asset!;
    final fingerprint = ref.read(mediaEngineProvider) == MediaEngine.fingerprint;
    final missing = asset.raw['has_fingerprint'] is bool
        ? asset.raw['has_fingerprint'] != true
        : asset.raw.containsKey('fingerprintId') && (asset.raw['fingerprintId'] ?? '') == '';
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
      MenuItem(
        label: l10n.assetCopyMediaId,
        icon: LucideIcons.copy,
        onSelect: () {
          _copy(asset.details.mediaId.isNotEmpty ? asset.details.mediaId : '${asset.id}');
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l10n.assetCopied), duration: const Duration(seconds: 1)));
        },
      ),
      MenuItem(label: l10n.assetCopyLink, icon: LucideIcons.link2, onSelect: () => _copyLink(asset)),
      if (_playable && fingerprint)
        MenuItem(
          label: missing ? '${l10n.assetFindSimilar} · ${l10n.assetNoFingerprint}' : l10n.assetFindSimilar,
          icon: LucideIcons.searchCheck,
          enabled: !missing,
          onSelect: () {
            unawaited(ref.read(mediaSearchProvider.notifier).byAsset(asset));
            context.go('/search?fp=1');
          },
        ),
      // The app keeps a copy on this device (not on the web).
      if (_localId == null)
        MenuItem(
          label: l10n.cloudDownloadToLibrary,
          icon: LucideIcons.hardDrive,
          onSelect: () => unawaited(_download(_Download.library)),
        )
      else
        MenuItem(label: l10n.assetOpenLocal, icon: LucideIcons.laptop, onSelect: _openLocal),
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
    final publishReason = !asset.ready
        ? l10n.assetNotShareableYet
        : !_canDownload
        ? null
        : null;
    return [
      MenuItem(
        label: l10n.assetShareLink,
        icon: LucideIcons.link2,
        onSelect: () => unawaited(shareCloudItem(context, id: asset.id, folder: false, name: asset.name)),
      ),
      if (asset.isVideo && ref.read(socialPublishingProvider))
        MenuItem(
          label: l10n.assetPublish,
          icon: LucideIcons.megaphone,
          enabled: publishReason == null && _canDownload,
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

  /// The phone header's one "⋯" menu: share, edit, copy and paste metadata and the folder, then
  /// what the larger header's ⋯ has.
  List<MenuEntry> _phoneMenu() {
    final l10n = context.l10n;
    final asset = _asset!;
    final folder = _folder;
    final copied = ref.read(copiedMetadataProvider);
    return [
      if (asset.ready) ..._shareMenu(),
      if (isEditableAsset(asset))
        MenuItem(
          label: l10n.assetEdit,
          icon: LucideIcons.crop,
          onSelect: () => unawaited(openImageEditor(context, asset)),
        ),
      MenuItem(
        label: l10n.libCopyMetadata,
        icon: LucideIcons.clipboardCopy,
        onSelect: () => unawaited(copyMetadataOf(ScaffoldMessenger.of(context), ref, asset)),
      ),
      if (_canEdit)
        MenuItem(
          label: l10n.libPasteMetadata,
          icon: LucideIcons.clipboardPaste,
          enabled: copied != null,
          onSelect: () => unawaited(showPasteMetadata(context, ref, targets: [asset])),
        ),
      if (folder != null && (asset.binId ?? 0) > 0)
        MenuItem(
          label: l10n.assetPhoneOpenFolder(folder),
          icon: LucideIcons.folder,
          onSelect: () => context.go('/library?bin=${asset.binId}'),
        ),
      const MenuSeparator(),
      ..._moreMenu(),
    ];
  }

  /// Right-click on empty timeline: logging at that exact time.
  List<MenuEntry> _timelineMenu(double s) {
    final l10n = context.l10n;
    final inP = _logging.inPoint, outP = _logging.outPoint;
    return [
      MenuItem(
        label: l10n.assetPlayFromHere,
        icon: LucideIcons.play,
        onSelect: () {
          _seek(s);
          _playerKey.currentState?.play();
        },
      ),
      MenuItem(label: l10n.assetGoToFrame, icon: LucideIcons.arrowRightSquare, onSelect: () => _seek(s)),
      if (_canEdit) ...[
        const MenuSeparator(),
        MenuItem(
          label: l10n.assetAddMarkerHere,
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
          MenuItem(label: l10n.assetClearInOut, icon: LucideIcons.x, shortcut: 'X', onSelect: _logging.clearMarks),
        if (inP != null && outP != null && outP > inP)
          MenuItem(
            label: l10n.assetTrimInToOut,
            icon: LucideIcons.scissors,
            onSelect: () => _logging.addTrim(context, outP),
          ),
      ],
      const MenuSeparator(),
      MenuItem(label: l10n.assetCopyTimecode, icon: LucideIcons.copy, onSelect: () => _copy(timecode(s, _fps))),
    ];
  }

  // ---- what the server saw and heard ----------------------------------------------------------

  /// The lanes under the marks: people on screen, what is said, then the text in the picture
  /// (busiest, so last). Each item turns into trims in one click.
  List<TimelineLane> _lanes({
    required List<PersonRow> people,
    required List<TranscriptSegment> speech,
    required List<OcrSegment> text,
    required bool trimmable,
  }) {
    final l10n = context.l10n;
    return [
      if (people.isNotEmpty)
        TimelineLane(
          id: 'people',
          label: l10n.assetLanePeople,
          items: [
            for (final p in people)
              for (final f in p.faces)
                TimelineLaneItem(
                  id: f.id,
                  start: f.start,
                  end: f.end,
                  label: p.name ?? l10n.assetUnknownPerson,
                  color: personColor(p.personId),
                ),
          ],
          menu: (item) {
            final person = people.where((p) => p.faces.any((f) => f.id == item.id)).firstOrNull;
            if (person == null) return const [];
            return [
              MenuItem(
                label: l10n.assetShowInPeople,
                icon: LucideIcons.users,
                onSelect: () => setState(() => _tab = 'people'),
              ),
              MenuItem(
                label: l10n.assetEverywhereTheyAppear,
                icon: LucideIcons.users,
                onSelect: () => unawaited(context.push('/people?id=${person.personId}')),
              ),
              if (trimmable)
                MenuItem(
                  label: l10n.assetTrimsFromAppearances,
                  icon: LucideIcons.scissors,
                  onSelect: () => unawaited(
                    _makeTrims(person.name ?? l10n.assetUnknownPerson, [
                      for (final f in person.faces) (start: f.start, end: f.end),
                    ]),
                  ),
                ),
            ];
          },
        ),
      if (speech.isNotEmpty)
        TimelineLane(
          id: 'speech',
          label: l10n.assetLaneSpeech,
          items: [
            for (final x in speech)
              TimelineLaneItem(id: x.id, start: x.start, end: x.end, label: x.text, color: _speechLaneColor),
          ],
          menu: (item) => [
            MenuItem(
              label: l10n.assetShowInTranscript,
              icon: LucideIcons.waves,
              onSelect: () => setState(() => _tab = 'transcript'),
            ),
            MenuItem(label: l10n.assetCopyText, icon: LucideIcons.copy, onSelect: () => _copy(item.label)),
            if (trimmable)
              MenuItem(
                label: l10n.assetTrimOfLine,
                icon: LucideIcons.scissors,
                onSelect: () => unawaited(_makeTrims(item.label, [(start: item.start, end: item.end)])),
              ),
          ],
        ),
      if (text.isNotEmpty)
        TimelineLane(
          id: 'text',
          label: l10n.assetLaneOcr,
          items: [
            for (final l in text)
              TimelineLaneItem(
                id: l.id,
                start: l.start,
                end: l.end > l.start + 0.5 ? l.end : l.start + 0.5,
                label: l.text,
                color: context.mam.typeCaption,
              ),
          ],
          menu: (item) => [
            MenuItem(label: l10n.assetCopyText, icon: LucideIcons.copy, onSelect: () => _copy(item.label)),
            if (trimmable)
              MenuItem(
                label: l10n.assetTrimsWhereTextShows,
                icon: LucideIcons.scissors,
                onSelect: () => unawaited(
                  _makeTrims(item.label, [
                    for (final l in text)
                      if (l.text == item.label) (start: l.start, end: l.end > l.start + 0.5 ? l.end : l.start + 0.5),
                  ]),
                ),
              ),
          ],
        ),
    ];
  }

  // ---- building -----------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final asset = _asset;
    if (asset == null) {
      return Scaffold(
        backgroundColor: c.surface0,
        body: _error != null
            ? MamErrorState(message: _error!, what: l10n.assetThisAsset, onRetry: () => unawaited(_load()))
            : MamLoading(label: l10n.assetOpening),
      );
    }
    final panel = CompactPanelHost.active(context);
    final phone = assetPhone(context);
    final playable = _playable;
    final canEdit = _canEdit;
    final marksState = ref.watch(cloudAssetDetailsProvider(asset.id).select((d) => d.marks));
    final marks = playable ? marksState.value ?? const <CloudMark>[] : const <CloudMark>[];
    // Logging a marker or trim shows it in its list, unless someone picked another tab.
    if (playable && marksState.value != null) {
      final n = marks.length;
      if (_seenMarks != null && n > _seenMarks! && _tab == null) _tab = 'markers';
      _seenMarks = n;
    }

    // People on screen and text in the picture, where the server has them for this project.
    final fileId = fileIdOf(asset.raw);
    final seeable = asset.kind == CloudMediaKind.video || asset.kind == CloudMediaKind.image;
    final facesOn = ref.watch(faceAvailableProvider).value ?? false;
    final ocrOn = (ref.watch(ocrAvailableProvider).value ?? false) && seeable && fileId != null;
    final faces = facesOn && seeable && fileId != null
        ? ref.watch(fileFacesProvider(fileId)).value ?? const <AssetFace>[]
        : const <AssetFace>[];
    final people = groupFaces(faces).rows;
    final ocr = ocrOn ? ref.watch(ocrSegmentsProvider(fileId)).value ?? const <OcrSegment>[] : const <OcrSegment>[];
    // Speech to text: the transcript, its lane, and captions from it on the picture.
    final hearable = playable && ref.watch(speechAvailableProvider);
    final transcript = hearable
        ? ref.watch(transcriptProvider(asset.id)).value ?? const []
        : const <TranscriptSegment>[];
    final vision = ref.watch(visionViewProvider);
    final transcriptView = ref.watch(transcriptViewProvider);
    final trimmable = canEdit && playable;

    final header = _AssetHeader(
      asset: asset,
      phone: phone,
      phoneMenu: _phoneMenu,
      folder: _folder,
      canDownload: _canDownload,
      onBack: _back,
      onFolder: () => context.go('/library?bin=${asset.binId}'),
      shareMenu: _shareMenu,
      downloadMenu: _downloadMenu,
      moreMenu: _moreMenu,
      downloading: ref
          .watch(cloudDownloadsProvider)
          .any((d) => d.assetId == asset.id && d.stage == DownloadStage.running),
    );

    // ---- the media
    final faceIndex = asset.kind == CloudMediaKind.video && facesOn && fileId != null
        ? FaceIndex.of(faces)
        : FaceIndex.empty;
    final faceOption = asset.kind == CloudMediaKind.video && facesOn && fileId != null && faceIndex.tracks.isNotEmpty;
    final player = _player, clock = _clock;
    Widget stage;
    if (playable) {
      final server = ref.watch(cloudClientProvider.select((c) => c.server));
      final poster = AssetThumb(asset: asset);
      final unavailable = _source != null
          ? null
          : hasMediaError(asset, server)
          ? l10n.assetPreviewUnavailable
          : l10n.assetNoProxyYet;
      final captions = hearable && transcriptView.onVideo && transcript.isNotEmpty
          ? [for (final q in toCues(transcript)) PlayerCaption(q.start, q.end, q.text)]
          : _captions.cues;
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
              captions: captions,
              keys: PlayerKeys.window,
              // Phones give the picture the width: no meter column beside it.
              meter: !phone,
              audio: asset.kind == CloudMediaKind.audio,
              poster: poster,
              fileName: asset.name,
              unavailable: unavailable,
              pictureSize: asset.width > 0 && asset.height > 0
                  ? Size(asset.width.toDouble(), asset.height.toDouble())
                  : null,
              onRetry: _retry,
              onDuration: (d) => setState(() => _mediaDuration = d),
              overlays: [
                if (faceOption)
                  PlayerOverlayOption(
                    id: 'faces',
                    label: l10n.assetOverlayFaces,
                    icon: LucideIcons.scanFace,
                    on: vision.showFaces,
                    onToggle: () => ref.read(visionViewProvider.notifier).set(showFaces: !vision.showFaces),
                  ),
                if (ocrOn && ocr.isNotEmpty)
                  PlayerOverlayOption(
                    id: 'text',
                    label: l10n.assetOverlayText,
                    icon: LucideIcons.scanLine,
                    on: vision.showText,
                    onToggle: () => ref.read(visionViewProvider.notifier).set(showText: !vision.showText),
                  ),
                if (hearable && transcript.isNotEmpty)
                  PlayerOverlayOption(
                    id: 'transcript',
                    label: l10n.assetOverlayTranscript,
                    icon: LucideIcons.waves,
                    on: transcriptView.onVideo,
                    onToggle: () => ref.read(transcriptViewProvider.notifier).set(onVideo: !transcriptView.onVideo),
                  ),
              ],
              frameOverlay: (ocrOn && ocr.isNotEmpty && vision.showText) || (faceOption && vision.showFaces)
                  ? (context, picture, time) => Stack(
                      fit: StackFit.expand,
                      children: [
                        if (ocrOn && ocr.isNotEmpty && vision.showText)
                          OcrBoxesOverlay(lines: ocr, time: time, picture: picture),
                        if (faceOption && vision.showFaces)
                          FaceBoxesOverlay(
                            index: faceIndex,
                            time: time,
                            picture: picture,
                            onPick: (id) => _pickItem('people', id),
                          ),
                      ],
                    )
                  : null,
            );
    } else if (asset.kind == CloudMediaKind.image || const {'CG_Item', 'VGX', 'VMY'}.contains(asset.raw['type'])) {
      stage = asset.ready
          ? AssetImageViewer(asset: asset)
          : ColoredBox(
              color: c.stage,
              child: Center(
                child: Text(l10n.cloudProcessing, style: const TextStyle(color: Colors.white70)),
              ),
            );
    } else {
      stage = AssetDocumentViewer(asset: asset, onDownload: () => unawaited(_download(_Download.original)));
    }
    final timeline = playable && clock != null
        ? AssetTimeline(
            compact: panel || phone,
            duration: _mediaDuration > 0 ? _mediaDuration : 1,
            fps: _fps,
            time: clock.position,
            marks: marks,
            inPoint: _logging.inPoint,
            outPoint: _logging.outPoint,
            selectedMark: _selectedMark,
            onSeek: _seek,
            onSelectMark: _pickMark,
            onEditMark: _editMark,
            onInPoint: _logging.markIn,
            onOutPoint: _logging.moveOut,
            lanes: _lanes(
              people: facesOn ? people : const [],
              speech: hearable ? transcript : const [],
              text: ocrOn ? ocr : const [],
              trimmable: trimmable,
            ),
            onSelectItem: (lane, item) => _pickItem(lane, item.id),
            markMenu: (m) => markMenu(
              context,
              ref,
              owner: _owner,
              mark: m,
              fps: _fps,
              canEdit: canEdit,
              onPlay: _selectMark,
              onEdit: _editMark,
            ),
            bodyMenu: _timelineMenu,
          )
        : null;
    final media = ColoredBox(
      color: c.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: stage),
          ?timeline,
        ],
      ),
    );

    // ---- the side tabs
    final time = clock?.position ?? _still;
    final local = _localId != null;
    final duration = _mediaDuration > 0 ? _mediaDuration : asset.durationSec;
    final tabs = <AssetSideTab>[
      if (playable)
        AssetSideTab(
          value: 'markers',
          label: l10n.assetTabMarkers,
          content: AssetMarksPanel(
            owner: _owner,
            name: asset.name,
            fps: _fps,
            canEdit: canEdit,
            selected: _selectedMark,
            onSelect: _selectMark,
            onSeek: _seek,
            draft: _draft,
            setDraft: (d) => setState(() {
              _draft = d;
              _quietDraft = false;
            }),
            playhead: () => _playhead,
            onAddMarker: canEdit && _player != null ? () => _logging.addMarker(_playhead) : null,
            onAddTrim: canEdit && _player != null ? () => _logging.addTrim(context, _playhead) : null,
          ),
        ),
      AssetSideTab(
        value: 'info',
        hasTools: false,
        label: l10n.assetTabInfo,
        content: AssetInfoPanel(
          key: ValueKey('info ${asset.id} ${asset.name} ${asset.description}'),
          asset: asset,
          canEdit: canEdit,
          onSaved: () => unawaited(_load()),
          // Phones: the rating and the folder, which their one-row header leaves out.
          top: phone
              ? Row(
                  children: [
                    AssetRating(assetId: asset.id, name: asset.name),
                    if (_folder != null) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: _FolderLink(
                            name: _folder!,
                            onTap: () => context.go('/library?bin=${asset.binId}'),
                          ),
                        ),
                      ),
                    ],
                  ],
                )
              : null,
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
      AssetSideTab(
        value: 'metadata',
        hasTools: canEdit,
        label: l10n.assetTabMetadata,
        content: AssetMetadataAndTags(assetId: asset.id, asset: asset, canEdit: canEdit),
      ),
      if (hearable)
        AssetSideTab(
          value: 'transcript',
          hasTools: transcript.isNotEmpty,
          label: l10n.assetTabTranscript,
          content: AssetTranscriptPanel(
            asset: asset,
            fps: _fps,
            time: time,
            canEdit: canEdit,
            focus: _focus?.kind == 'speech' ? (id: _focus!.id, n: _focus!.n) : null,
            onSeek: _seek,
            onPlay: (s) {
              _seek(s);
              _playerKey.currentState?.play();
            },
            onInOut: _setInOut,
          ),
        ),
      if (facesOn && seeable && fileId != null)
        AssetSideTab(
          value: 'people',
          hasTools: people.isNotEmpty,
          label: l10n.assetTabPeople,
          count: people.length,
          content: AssetPeoplePanel(
            asset: asset,
            fps: _fps,
            duration: duration,
            time: time,
            onSeek: _seek,
            canEdit: canEdit,
            focus: _focus?.kind == 'people' ? (id: _focus!.id, n: _focus!.n) : null,
          ),
        ),
      if (ocrOn)
        AssetSideTab(
          value: 'text',
          hasTools: ocr.isNotEmpty,
          label: l10n.assetTabOcr,
          count: ocr.length,
          content: AssetOcrPanel(
            asset: asset,
            fps: _fps,
            time: time,
            onSeek: _seek,
            canEdit: canEdit,
            focus: _focus?.kind == 'text' ? (id: _focus!.id, n: _focus!.n) : null,
            onInOut: _setInOut,
            onDescriptionSaved: () => unawaited(_load()),
          ),
        ),
      // Files that belong with the asset, and its history, come last.
      AssetSideTab(
        value: 'collection',
        label: l10n.assetTabCollection,
        content: CollectionPanel(
          assetId: asset.id,
          player: _player,
          activeTrack: _captions.id,
          fps: _fps,
          name: asset.name,
          canEdit: canEdit,
          onTrack: (id, cues) => setState(() => _captions = (id: id, cues: cues)),
        ),
      ),
      AssetSideTab(
        value: 'versions',
        label: l10n.assetTabVersions,
        content: VersionsPanel(assetId: asset.id),
      ),
    ];
    // The first tab with something in it: what is said, then the log, then who and what is on
    // screen. It follows the data as it loads, but never moves once someone has picked a tab.
    final autoTab = !playable
        ? facesOn && people.isNotEmpty
              ? 'people'
              : ocrOn && ocr.isNotEmpty
              ? 'text'
              : 'info'
        : transcript.isNotEmpty
        ? 'transcript'
        : marks.isNotEmpty
        ? 'markers'
        : facesOn && people.isNotEmpty
        ? 'people'
        : ocrOn && ocr.isNotEmpty
        ? 'text'
        : 'markers';
    final wanted = switch (_tab) {
      null => autoTab,
      'captions' => 'collection',
      'tags' => 'metadata',
      final t => t,
    };
    // A tab that is not there (an old link, a module the server does not have) shows the first one.
    final shown = tabs.any((t) => t.value == wanted) ? wanted : tabs.first.value;
    final side = Focus(
      focusNode: _tabsFocus,
      child: Material(
        color: c.surface1,
        child: AssetSideTabs(tabs: tabs, value: shown, onChanged: (v) => setState(() => _tab = v)),
      ),
    );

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
                  if (panel) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: math.min(box.maxWidth * 9 / 16 + (playable ? 50 : 0), box.maxHeight * .48),
                          child: stage,
                        ),
                        ?timeline,
                        Expanded(child: side),
                      ],
                    );
                  }
                  if (phone) {
                    // Phones: the picture at 16:9 of the width with its one-row transport, the
                    // timeline folded to its header, and the tabs in the rest (scrolling past it
                    // when the timeline is open).
                    final mediaHeight = playable
                        ? box.maxWidth * 9 / 16 + _playerChrome
                        : box.maxWidth * 3 / 4;
                    // Typing (the keyboard is up), the field stays in view above it. In the tabs
                    // (tags, metadata, a marker's name) the picture and timeline step aside and
                    // the tabs take the room; in the quick bar over the picture (a trim's name)
                    // the picture stays and the tabs give way. One tree either way, so the field
                    // keeps its focus and the video plays on.
                    // The keyboard is up: the view's own insets (the app frame takes it out of the
                    // page's), read here as the frame shrinks the page for it.
                    final keyboard = View.of(context).viewInsets.bottom > 0;
                    final typingInTabs = keyboard && _tabsFocus.hasFocus;
                    final shownMedia = typingInTabs ? 0.0 : math.min(mediaHeight, box.maxHeight);
                    final sideHeight = keyboard
                        ? math.max(0.0, box.maxHeight - shownMedia)
                        : (box.maxHeight - mediaHeight - (timeline != null ? 24 : 0)).clamp(360.0, double.infinity);
                    if (keyboard && _phoneScroll.hasClients && _phoneScroll.offset != 0) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_phoneScroll.hasClients) _phoneScroll.jumpTo(0);
                      });
                    }
                    return SingleChildScrollView(
                      controller: _phoneScroll,
                      physics: keyboard ? const NeverScrollableScrollPhysics() : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Offstage(
                            offstage: typingInTabs,
                            child: SizedBox(height: shownMedia, child: ColoredBox(color: c.stage, child: stage)),
                          ),
                          if (timeline != null)
                            Offstage(offstage: keyboard, child: ColoredBox(color: c.stage, child: timeline)),
                          SizedBox(height: sideHeight, child: side),
                        ],
                      ),
                    );
                  }
                  if (box.maxWidth < 768) {
                    // Phones: the media (picture and timeline) at 16:9, then the side tabs (420 px at
                    // least). As on the web, the box grows past 16:9 so the picture keeps 144 px
                    // while the timeline takes its 45 %.
                    final mediaHeight = math.max(box.maxWidth * 9 / 16, playable ? 144 / 0.55 : 0.0);
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: mediaHeight, child: media),
                          SizedBox(height: (box.maxHeight - mediaHeight).clamp(420.0, double.infinity), child: side),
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

/// The player's scrubber (20) and its compact one-row control bar (34) under the picture.
const _playerChrome = 54.0;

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

/// Ready / processing / error state of an asset's media, in broadcast tally colours (the web's
/// `mediaState`); null when it is merely available.
(String, Color)? _mediaState(BuildContext context, CloudAsset a, String server) {
  final c = context.mam;
  final l10n = context.l10n;
  final raw = a.raw;
  final playable = a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio;
  if (hasMediaError(a, server)) {
    return (l10n.assetStateMediaError, c.danger);
  }
  if (raw['archived'] == true) return (l10n.assetStateArchived, c.info);
  if (!a.ready || (playable && a.proxyUrl == null && a.hlsUrls.isEmpty && !a.details.completed)) {
    return (l10n.assetStateProcessing, c.cued);
  }
  if (a.details.completed) return (l10n.assetStateReady, c.ready);
  return null;
}

/// Frame size · frame rate · audio · format (the web's `cardFacts`), then the duration.
String assetFacts(CloudAsset a) {
  final raw = a.raw;
  final fps = raw['fps'] is num ? (raw['fps'] as num).toDouble() : 0.0;
  final frame = a.width > 0 && a.height > 0 ? '${a.width}×${a.height}' : '';
  final rate = fps > 0 ? '${fpsLabel(a.fps)}p' : '';
  final audio = a.details.audioChannels > 0 ? '${a.details.audioChannels} ch' : '';
  final kind = a.format;
  final size = a.size > 0 ? formatBytes(a.size) : '';
  final parts = switch (a.kind) {
    CloudMediaKind.video => [frame, rate, audio, kind],
    CloudMediaKind.image => [frame, kind],
    CloudMediaKind.audio => [audio, kind, size],
    CloudMediaKind.other => [kind, size],
  };
  final playable = a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio;
  return [
    ...parts.where((s) => s.isNotEmpty),
    if (playable && a.durationSec > 0) timecode(a.durationSec, a.fps),
  ].join(' · ');
}

/// The page's header (the web's `AssetHeader`).
class _AssetHeader extends ConsumerWidget {
  const _AssetHeader({
    required this.asset,
    required this.phone,
    required this.phoneMenu,
    required this.folder,
    required this.canDownload,
    required this.onBack,
    required this.onFolder,
    required this.shareMenu,
    required this.downloadMenu,
    required this.moreMenu,
    required this.downloading,
  });
  final CloudAsset asset;

  /// One row on phones: back, the name and one ⋯ menu ([phoneMenu]).
  final bool phone;
  final List<MenuEntry> Function() phoneMenu;
  final String? folder;
  final bool canDownload;
  final VoidCallback onBack;
  final VoidCallback onFolder;
  final List<MenuEntry> Function() shareMenu;
  final List<MenuEntry> Function() downloadMenu;
  final List<MenuEntry> Function() moreMenu;
  final bool downloading;

  /// Back, the name on one line, and ⋯ (share, edit, downloads, metadata, the folder and the rest).
  Widget _phoneRow(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: c.surface0,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          _GhostIcon(icon: LucideIcons.arrowLeft, tooltip: l10n.assetBackEsc, onTap: onBack),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              asset.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
            ),
          ),
          const SizedBox(width: 4),
          Builder(
            builder: (anchor) => _GhostIcon(
              icon: LucideIcons.moreHorizontal,
              tooltip: l10n.assetMore,
              onTap: () => unawaited(showMenuEntriesAt(anchor, phoneMenu())),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    if (phone) return _phoneRow(context);
    final width = MediaQuery.sizeOf(context).width;
    final md = width >= 768, lg = width >= 1024, sm = width >= 640;
    final (icon, tone) = switch (asset.kind) {
      CloudMediaKind.video => (LucideIcons.film, c.typeVideo),
      CloudMediaKind.image => (LucideIcons.image, c.typeImage),
      CloudMediaKind.audio => (LucideIcons.music, c.typeAudio),
      CloudMediaKind.other => (LucideIcons.fileText, c.typeDoc),
    };
    final f = asset.details;
    final state = _mediaState(context, asset, ref.watch(cloudClientProvider.select((c) => c.server)));
    final res = resolutionClass(asset.width, asset.height);
    final facts = assetFacts(asset);
    final gap = const SizedBox(width: 8);
    return Container(
      constraints: BoxConstraints(minHeight: CompactPanelHost.active(context) ? 38 : 48),
      padding: EdgeInsets.symmetric(horizontal: md ? 12 : 8),
      decoration: BoxDecoration(
        color: c.surface0,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: ClipRow(
        children: [
          _GhostIcon(icon: LucideIcons.arrowLeft, tooltip: l10n.assetBackEsc, onTap: onBack),
          gap,
          Icon(icon, size: 16, color: tone),
          gap,
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: asset.name,
                  waitDuration: MamMotion.tooltip,
                  child: Text(
                    asset.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
                        style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                      ),
                    ),
                    if (folder != null) ...[
                      gap,
                      Flexible(
                        child: _FolderLink(name: folder!, onTap: onFolder),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          gap,
          AssetRating(assetId: asset.id, name: asset.name),
          if (md) ...[
            gap,
            if (state != null) ...[Pill(label: state.$1, color: state.$2, dot: true), const SizedBox(width: 6)],
            if (res.isNotEmpty) Pill(label: res),
            if (lg && facts.isNotEmpty) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width * 0.3),
                child: Tooltip(
                  message: l10n.assetFactsTip,
                  waitDuration: MamMotion.tooltip,
                  child: Text(
                    facts,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                  ),
                ),
              ),
            ],
          ],
          if (sm && isEditableAsset(asset)) ...[
            gap,
            MamButton(
              label: l10n.assetEdit,
              icon: LucideIcons.crop,
              onPressed: () => unawaited(openImageEditor(context, asset)),
            ),
          ],
          if (sm) ...[
            gap,
            Builder(
              builder: (anchor) => Tooltip(
                message: asset.ready ? '' : l10n.assetNotShareableYet,
                child: MamButton(
                  label: l10n.assetShare,
                  icon: LucideIcons.share2,
                  trailingIcon: asset.ready ? LucideIcons.chevronDown : null,
                  onPressed: asset.ready ? () => unawaited(showMenuEntriesAt(anchor, shareMenu())) : null,
                ),
              ),
            ),
            gap,
            Builder(
              builder: (anchor) => MamButton(
                label: l10n.assetDownload,
                icon: downloading ? null : LucideIcons.download,
                trailingIcon: LucideIcons.chevronDown,
                onPressed: downloading ? null : () => unawaited(showMenuEntriesAt(anchor, downloadMenu())),
              ),
            ),
          ],
          gap,
          Builder(
            builder: (anchor) => _GhostIcon(
              icon: LucideIcons.moreHorizontal,
              tooltip: l10n.assetMore,
              onTap: () => unawaited(showMenuEntriesAt(anchor, moreMenu())),
            ),
          ),
        ],
      ),
    );
  }
}

/// A ghost icon button, 32 × 32 (the header's Back and ⋯).
class _GhostIcon extends StatefulWidget {
  const _GhostIcon({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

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
              child: Icon(widget.icon, size: isDesktopPlatform ? 16 : 20, color: _hover ? c.fg : c.fgMuted),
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
                style: TextStyle(fontSize: MamType.xs, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
