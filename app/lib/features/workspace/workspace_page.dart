import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart' show Annotation, SegmentResult, SegmentStatus, VideoAnalysis;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../app/l10n.dart';
import '../../shared/layout/breakpoints.dart';
import '../../platform/export_file.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/export/exporters.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../domain/entities/search_label.dart';
import '../../domain/entities/video_item.dart';
import '../../domain/services/media_player.dart';
import '../../shared/widgets/notice_banner.dart';
import '../library/library_controller.dart';
import '../library/media_files.dart';
import '../models/models_controller.dart';
import '../script/script_controller.dart';
import '../script/widgets/keywords_panel.dart';
import '../script/widgets/script_panel.dart';
import '../settings/settings_controller.dart';
import 'playback_clock.dart';
import 'widgets/search_panel.dart';
import 'widgets/phone_player.dart';
import '../cloud/widgets/cloud_marks.dart' show MarksPanel, editMark, newMarker, newTrim;
import '../cloud/widgets/asset_panels.dart' show markMenu;
import '../../data/cloud/cloud_models.dart' show CloudMark;
import '../../shared/player/asset_timeline.dart';
import '../../shared/player/logging.dart';
import '../../shared/player/mam_player.dart';
import '../../shared/player/player_parts.dart' show PlayerCtl;
import '../../shared/widgets/menu_entries.dart';
import '../cloud/widgets/mark_owner.dart';
import '../cloud/widgets/mark_timeline.dart';
import 'widgets/timeline.dart';
import 'workspace_controller.dart';
import '../../shared/ui/ui.dart';
import '../script/widgets/insight_panels.dart';

class WorkspacePage extends ConsumerStatefulWidget {
  const WorkspacePage({super.key, required this.videoId, this.initialTime});
  final String videoId;

  /// Seek here once the video is open (deep links from library search).
  final double? initialTime;

  @override
  ConsumerState<WorkspacePage> createState() => _WorkspacePageState();
}

/// Side panel tabs.
enum _Tab { search, script, transcript, keywords, onScreen, people, markers }

/// Script lanes drawn under the search lanes on the timeline.
const _scriptLanes = ['scene', 'speech', 'safety'];

class _WorkspacePageState extends ConsumerState<WorkspacePage> with TickerProviderStateMixin {
  late final MediaPlayer _player;
  late final PlaybackClock _clock;
  late final TabController _tabs;
  String _scriptFilter = '';

  /// In and Out (I / O) and the logging bar over the picture (M, O, T), as on the web.
  late final AssetLogging _logging;
  final _playerKey = GlobalKey<MamPlayerState>();
  int? _selectedMark;

  /// Library videos do not record their frame rate: timecodes and frame snapping count
  /// 25 frames a second (the player's own frame steps are exact).
  static const _fps = 25.0;

  MarkOwner get _owner => LocalMarkOwner(widget.videoId);

  double get _now => (_position.value * _fps).round() / _fps;

  double _durationOf(VideoItem v) => v.durationSec > 0 ? v.durationSec : _player.duration.inMilliseconds / 1000;

  void _selectMark(CloudMark m) {
    setState(() => _selectedMark = m.id);
    _seek(m.start);
    if (!m.marker) {
      _logging
        ..setIn(m.start)
        ..setOut(m.end);
    }
  }

  // Phones (no logging bar over their player): the marker and trim editors.
  Future<void> _marker(VideoItem v, [double? at]) =>
      newMarker(context, ref, _owner, at: at ?? _now, fps: _fps, duration: _durationOf(v), player: _player);

  Future<void> _trim(VideoItem v, [double? out]) async {
    final start = _logging.inPoint;
    if (start == null) return;
    final made = await newTrim(
      context,
      ref,
      _owner,
      start: start,
      end: out ?? _logging.outPoint ?? _now,
      fps: _fps,
      duration: _durationOf(v),
      player: _player,
    );
    if (!mounted) return;
    if (made) _logging.clearMarks();
  }

  /// Whether the player shows the proxy (lighter, smoother) or the original.
  bool _usingProxy = false;

  static bool _proxyAvailable(VideoItem v) => v.hasProxy && File(v.proxyPath!).existsSync();

  /// Switch between proxy and original, keeping the position and play state.
  Future<void> _setPreviewSource(VideoItem video, bool proxy) async {
    if (proxy == _usingProxy || (proxy && !_proxyAvailable(video))) return;
    final position = _clock.position.value;
    final playing = _clock.playing.value;
    setState(() => _usingProxy = proxy);
    final path = proxy ? video.proxyPath! : await ref.read(mediaFilesProvider).local(video);
    if (path == null || !mounted) return;
    await _player.open(path);
    _clock.seek(position);
    if (playing) await _player.play();
  }

  ValueNotifier<double> get _position => _clock.position;

  /// Script entry under the mouse, outlined on the timeline.
  final _hoveredEntry = ValueNotifier<String?>(null);

  /// Whether the script list follows the playhead.
  final _scriptFollow = ValueNotifier<bool>(true);
  final _searchFocus = FocusNode();
  final _pageFocus = FocusNode();
  SearchMode? _mode;

  // Timeline lanes built from the script, rebuilt only when the script changes.
  List<Annotation>? _lanesSource;
  List<SearchLabel> _lanes = const [];

  @override
  void initState() {
    super.initState();
    _player = ref.read(mediaPlayerFactoryProvider)();
    _logging = AssetLogging(
      canEdit: true,
      save: (m) async => saveMarkOf(ref, _owner, m),
      remove: (m) async => deleteMarkOf(ref, _owner, m),
      marks: () => ref.read(localMarksProvider(widget.videoId)),
      say: (text) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      },
      notify: (n) {
        if (mounted) showLoggingNotice(context, n);
      },
    )..addListener(() => setState(() {}));
    final video = ref.read(libraryProvider).byId(widget.videoId);
    if (video != null) ref.read(libraryProvider).store.markOpened(video.id); // "Recently opened"
    _clock = PlaybackClock(_player, vsync: this, duration: video?.durationSec ?? 0);
    final start = widget.initialTime;
    // Open on the script when the video has one (or when arriving from a search hit).
    final initialTab = (start != null || (video?.analyzedDepth != null)) ? _Tab.script : _Tab.search;
    _tabs = TabController(length: _Tab.values.length, vsync: this, initialIndex: initialTab.index);
    if (video != null) {
      _usingProxy = ref.read(settingsProvider).proxyPreview && _proxyAvailable(video);
      // Photos videos are written out first; files play where they are.
      final source = _usingProxy ? Future.value(video.proxyPath) : ref.read(mediaFilesProvider).local(video);
      unawaited(
        source.then((path) async {
          if (path == null || !mounted || !File(path).existsSync()) return;
          await _player.open(path);
          if (start != null) _seek(start);
        }),
      );
    }
    if (start != null) _position.value = start;
  }

  @override
  void dispose() {
    if (_fullscreen) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    unawaited(SystemChrome.setPreferredOrientations(const []));
    _tabs.dispose();
    _logging.dispose();
    _clock.dispose();
    unawaited(_player.dispose());
    _hoveredEntry.dispose();
    _scriptFollow.dispose();
    _searchFocus.dispose();
    _pageFocus.dispose();
    super.dispose();
  }

  WorkspaceController get _controller => ref.read(workspaceProvider(widget.videoId).notifier);

  void _seek(double seconds) => _clock.seek(seconds);

  void _nudge(double seconds) => _seek(_position.value + seconds);

  String _laneTitle(SearchLabel label) {
    final l10n = context.l10n;
    return switch (label.id) {
      '@scene' => l10n.kindScenes,
      '@speech' => l10n.kindSpeech,
      '@safety' => l10n.kindSafety,
      _ => label.query,
    };
  }

  void _jumpSegment(int direction) {
    final ws = ref.read(workspaceProvider(widget.videoId));
    final label = ws.selectedLabel;
    if (label == null) return;
    final segments = label.visibleSegments(includeRejected: ws.showRejected)
      ..sort((a, b) => a.start.compareTo(b.start));
    if (segments.isEmpty) return;
    final now = _position.value;
    final SegmentResult target = direction > 0
        ? segments.firstWhere((s) => s.start > now + 0.25, orElse: () => segments.first)
        : segments.lastWhere((s) => s.start < now - 0.75, orElse: () => segments.last);
    _controller.selectSegment(label.id, target.id);
    _seek(target.start);
  }

  Future<void> _export(ExportFormat format, VideoItem video, List<SearchLabel> labels) => exportTextFile(
    context,
    '${p.basenameWithoutExtension(video.name)}.labels.${format.extension}',
    const ResultExporter().export(format, video, labels.where((l) => l.segments.isNotEmpty).toList()),
  );

  Future<void> _exportScript(ScriptFormat format, VideoItem video, VideoAnalysis analysis) => exportTextFile(
    context,
    '${p.basenameWithoutExtension(video.name)}.script.${format.extension}',
    const ScriptExporter().export(format, video, analysis),
  );

  void _showInScript(String keyword) {
    setState(() => _scriptFilter = keyword);
    _tabs.animateTo(_Tab.script.index);
  }

  /// Script annotations as timeline lanes (scenes, speech, safety flags).
  static List<SearchLabel> _annotationLanes(List<Annotation> annotations) => [
    for (final kind in _scriptLanes)
      if (annotations.any((a) => a.kind == kind))
        SearchLabel(
          id: '@$kind',
          query: kind,
          colorIndex: AnnotationPalette.paletteIndex(kind),
          mode: SearchMode.fast,
          createdAt: DateTime.fromMillisecondsSinceEpoch(0),
          status: LabelStatus.done,
          segments: [
            for (final a in annotations.where((a) => a.kind == kind))
              SegmentResult(
                id: a.id,
                start: a.start,
                end: a.end,
                confidence: a.confidence,
                status: SegmentStatus.verified,
                caption: a.text,
              ),
          ],
        ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final library = watchLibraryItem(ref, widget.videoId);
    final video = library.byId(widget.videoId);
    if (video == null) {
      return Center(child: Text(l10n.videoNotFound));
    }
    final ws = ref.watch(workspaceProvider(widget.videoId));
    final settings = ref.watch(settingsProvider);
    final engine = ref.watch(analysisEngineProvider);
    final verifier = ref.watch(activeModelProvider(ModelRole.verifier));
    final accurateAvailable = verifier != null || !engine.requiresFrameEncoder;
    final mode = _mode ?? settings.defaultMode;
    final indexState = ref.read(libraryProvider.notifier).indexStateOf(video);
    final indexProgress = library.progress[video.id];
    final fileMissing = !ref.read(libraryProvider.notifier).fileExists(video);

    ref.listen(workspaceProvider(widget.videoId).select((s) => s.notice), (_, notice) {
      if (notice == null) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
      _controller.clearNotice();
    });

    final analysis = ref.watch(videoAnalysisProvider(widget.videoId));
    if (!identical(_lanesSource, analysis.annotations)) {
      _lanesSource = analysis.annotations;
      _lanes = _annotationLanes(analysis.annotations);
    }
    if (video.durationSec > 0) _clock.duration = video.durationSec;
    final localMarks = ref.watch(localMarksProvider(widget.videoId));
    final timelineLabels = [...ws.labels.where((l) => l.visible || l.id == ws.selectedLabelId), ..._lanes];

    Widget timeline({required bool compact}) => TimelineView(
      duration: video.durationSec > 0 ? video.durationSec : 1,
      labels: timelineLabels,
      position: _position,
      playing: _clock.playing,
      onScrubStart: _clock.beginScrub,
      onScrub: _clock.scrubTo,
      onScrubEnd: _clock.endScrub,
      highlightedSegmentId: _hoveredEntry,
      laneTitle: _laneTitle,
      cuts: video.cuts,
      thumbnails: video.thumbnails,
      selectedLabelId: ws.selectedLabelId,
      selectedSegmentId: ws.selectedSegmentId,
      showRejected: ws.showRejected,
      emptyHint: l10n.timelineEmpty,
      onSeek: _seek,
      compact: compact,
      marksTitle: l10n.tabMarkers,
      marks: (from, to) => ValueListenableBuilder<double>(
        valueListenable: _position,
        builder: (context, position, _) => MarkTimeline(
          owner: _owner,
          marks: localMarks,
          duration: video.durationSec > 0 ? video.durationSec : 1,
          position: position,
          fps: _fps,
          player: _player,
          pendingIn: _logging.inPoint,
          outPoint: _logging.outPoint,
          viewStart: from,
          viewEnd: to,
          showRuler: false,
          onSeek: _seek,
          onMarkIn: _logging.markIn,
          onMarkOut: (t) => unawaited(_trim(video, t)),
          onMarker: (t) => unawaited(_marker(video, t)),
        ),
      ),
      onSegmentTap: (label, segment) {
        if (label.id.startsWith('@')) {
          _tabs.animateTo(_Tab.script.index);
          _scriptFollow.value = true;
        } else {
          _controller.selectSegment(label.id, segment.id);
        }
        _seek(segment.start);
      },
    );

    // The web's asset page media: the player (picture, meter, control bar) over the editing
    // timeline, whose extra lanes are the searches and the script.
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fileMissing) NoticeBanner(tone: NoticeTone.error, message: l10n.fileMissing(video.path)),
        Expanded(
          child: MamPlayer(
            key: _playerKey,
            player: _player,
            clock: _clock,
            duration: _durationOf(video),
            fps: _fps,
            marks: localMarks,
            inPoint: _logging.inPoint,
            outPoint: _logging.outPoint,
            onMarkIn: _logging.markIn,
            onMarkOut: (s) => _logging.markOut(context, s),
            onAddMarker: _logging.addMarker,
            onAddTrim: (s) => _logging.addTrim(context, s),
            onClearMarks: _logging.clearMarks,
            overlay: _logging.overlay(context, _fps),
            keys: PlayerKeys.window,
            fileName: video.name,
            extra: [
              PlayerCtl(
                label: l10n.playerPreviousMoment,
                onTap: () => _jumpSegment(-1),
                child: const Icon(LucideIcons.skipBack),
              ),
              PlayerCtl(
                label: l10n.playerNextMoment,
                onTap: () => _jumpSegment(1),
                child: const Icon(LucideIcons.skipForward),
              ),
            ],
            menu: (_) => [
              // The lighter proxy or the original file (kept at the same moment).
              if (_proxyAvailable(video))
                MenuSub(
                  label: l10n.playerPreviewSource,
                  icon: LucideIcons.film,
                  items: [
                    MenuItem(
                      label: l10n.previewProxy(video.proxyHeight),
                      checked: _usingProxy,
                      onSelect: () => unawaited(_setPreviewSource(video, true)),
                    ),
                    MenuItem(
                      label: l10n.previewOriginal,
                      checked: !_usingProxy,
                      onSelect: () => unawaited(_setPreviewSource(video, false)),
                    ),
                  ],
                ),
              if (isDesktopPlatform)
                MenuItem(
                  label: l10n.showInFinder,
                  icon: LucideIcons.folderOpen,
                  onSelect: () => unawaited(ref.read(platformServicesProvider).reveal(video.path)),
                ),
            ],
          ),
        ),
        AssetTimeline(
          duration: _durationOf(video) > 0 ? _durationOf(video) : 1,
          fps: _fps,
          time: _position,
          marks: localMarks,
          inPoint: _logging.inPoint,
          outPoint: _logging.outPoint,
          selectedMark: _selectedMark,
          onSeek: _seek,
          onSelectMark: _selectMark,
          onEditMark: (m) => unawaited(editMark(context, ref, _owner, m, _fps, _durationOf(video), _player)),
          onInPoint: _logging.markIn,
          onOutPoint: _logging.moveOut,
          lanes: [
            for (final label in timelineLabels)
              TimelineLane(
                id: label.id,
                label: _laneTitle(label),
                items: [
                  for (final s in label.visibleSegments(includeRejected: ws.showRejected))
                    TimelineLaneItem(
                      id: s.id,
                      start: s.start,
                      end: s.end,
                      label: (s.caption ?? '').isNotEmpty ? s.caption! : label.query,
                      color: LabelPalette.of(label.colorIndex),
                    ),
                ],
                menu: (item) => [
                  MenuItem(
                    label: l10n.timelineShowInScript,
                    icon: LucideIcons.scrollText,
                    onSelect: () {
                      if (!label.id.startsWith('@')) _controller.selectSegment(label.id, '${item.id}');
                      _tabs.animateTo(label.id.startsWith('@') ? _Tab.script.index : _Tab.search.index);
                    },
                  ),
                ],
              ),
          ],
          markMenu: (m) => markMenu(
            context,
            ref,
            owner: _owner,
            mark: m,
            fps: _fps,
            canEdit: true,
            onPlay: _selectMark,
            onEdit: (x) => unawaited(editMark(context, ref, _owner, x, _fps, _durationOf(video), _player)),
          ),
        ),
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The web's tab strip: equal pills, the ones that do not fit under "More".
        ListenableBuilder(
          listenable: _tabs,
          builder: (context, _) => MamTabs(
            tabs: [
              MamTab(label: l10n.tabSearch),
              MamTab(label: l10n.tabScript),
              MamTab(label: l10n.tabTranscript),
              MamTab(label: l10n.tabKeywords),
              MamTab(label: l10n.tabOnScreen),
              MamTab(label: l10n.tabPeople),
              MamTab(label: l10n.tabMarkers),
            ],
            selected: _tabs.index,
            moreLabel: l10n.tabMore,
            minTabWidth: 84,
            onSelected: (i) => _tabs.animateTo(i),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _SidePanel(
                videoId: widget.videoId,
                state: ws,
                mode: mode,
                accurateAvailable: accurateAvailable,
                searchFocus: _searchFocus,
                searchEnabled: engine.isAvailable && indexState != IndexState.waitingForModel && !fileMissing,
                onModeChanged: (m) => setState(() => _mode = m),
                onSeek: _seek,
              ),
              ScriptPanel(
                videoId: widget.videoId,
                position: _position,
                onSeek: _seek,
                playing: _clock.playing,
                follow: _scriptFollow,
                onHoverEntry: (id) => _hoveredEntry.value = id,
                filterText: _scriptFilter,
                onFilterTextChanged: (v) => _scriptFilter = v,
              ),
              TranscriptPanel(videoId: widget.videoId, position: _position, onSeek: _seek),
              KeywordsPanel(videoId: widget.videoId, onKeyword: _showInScript),
              OnScreenPanel(videoId: widget.videoId, onSeek: _seek),
              PeoplePanel(videoId: widget.videoId, onSeek: _seek),
              MarksPanel(owner: _owner, fps: _fps, duration: _durationOf(video), player: _player),
            ],
          ),
        ),
      ],
    );

    // Phones: the player edge to edge with its controls over it; turned sideways (or
    // full screen), only the player, with the script and search in a side sheet.
    final screen = MediaQuery.sizeOf(context);
    final phone = screen.shortestSide < 600;
    final sideways = phone && screen.width > screen.height;
    void back() => context.canPop() ? context.pop() : context.go('/local');
    Widget phonePlayer({required bool fullscreen}) => PhonePlayer(
      view: _player.buildView(context),
      clock: _clock,
      duration: video.durationSec,
      aspectRatio: video.aspectRatio,
      fullscreen: fullscreen,
      onFullscreen: _setFullscreen,
      title: video.name,
      onBack: () => _fullscreen ? _setFullscreen(false) : back(),
      onPanel: () => _openPanel(side),
    );
    final Widget body;
    if (phone && (sideways || _fullscreen)) {
      body = phonePlayer(fullscreen: true);
    } else if (phone) {
      // Rebuilt when the keyboard comes up (the body shrinks), so the player can step aside.
      body = LayoutBuilder(
        builder: (context, _) {
          final typing = View.of(context).viewInsets.bottom > 0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                video: video,
                indexState: indexState,
                indexFraction: indexProgress?.fraction,
                indexStage: indexProgress?.stage,
                exportEnabled: ws.labels.any((l) => l.segments.isNotEmpty),
                scriptExportEnabled: analysis.annotations.isNotEmpty,
                onBack: back,
                onExport: (format) => _export(format, video, ws.labels),
                onExportScript: (format) => _exportScript(format, video, analysis.analysis!),
              ),
              if (fileMissing)
                Padding(
                  padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.sm),
                  child: NoticeBanner(tone: NoticeTone.error, message: l10n.fileMissing(video.name)),
                ),
              // While typing (keyboard up) the panel needs the room: the player steps aside.
              if (!typing)
                LayoutBuilder(
                  builder: (context, c) {
                    // A tall video would push everything off the screen: it gets at most 40% of it.
                    final height = math.min(c.maxWidth / math.max(video.aspectRatio, 1 / 3), screen.height * 0.4);
                    return SizedBox(height: height, child: phonePlayer(fullscreen: false));
                  },
                ),
              if (!typing)
                Padding(
                  padding: EdgeInsets.fromLTRB(context.gutter - Gap.xs, Gap.sm, context.gutter, Gap.xs),
                  child: timeline(compact: true),
                ),
              const Divider(height: 1),
              Expanded(child: side),
            ],
          );
        },
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            video: video,
            indexState: indexState,
            indexFraction: indexProgress?.fraction,
            indexStage: indexProgress?.stage,
            exportEnabled: ws.labels.any((l) => l.segments.isNotEmpty),
            scriptExportEnabled: analysis.annotations.isNotEmpty,
            onBack: back,
            onExport: (format) => _export(format, video, ws.labels),
            onExportScript: (format) => _exportScript(format, video, analysis.analysis!),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                if (c.maxWidth >= 980) {
                  // The panels beside the player, resizable as on the web.
                  return Splitter(
                    id: 'workspace-side',
                    initial: 0.36,
                    min: 0.28,
                    max: 0.55,
                    minSideWidth: 340,
                    minMainWidth: 520,
                    main: main,
                    side: side,
                  );
                }
                // Tablets upright: the player above, the panels below.
                return Column(
                  children: [
                    Expanded(flex: 3, child: main),
                    const Divider(height: 1),
                    Expanded(flex: 2, child: side),
                  ],
                );
              },
            ),
          ),
        ],
      );
    }

    // A page of its own (the route behind it must not show through).
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: CallbackShortcuts(
        bindings: {
          // The player takes the playback and logging keys (J / K / L, I / O, M, T, X …) where
          // it is on screen; phones keep these.
          if (phone) ...{
            const SingleActivator(LogicalKeyboardKey.space): () => unawaited(_clock.togglePlay()),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _nudge(-5),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () => _nudge(5),
            const SingleActivator(LogicalKeyboardKey.home): () => _seek(0),
            const SingleActivator(LogicalKeyboardKey.end): () => _seek(video.durationSec),
            const SingleActivator(LogicalKeyboardKey.keyI): () => _logging.markIn(_now),
            const SingleActivator(LogicalKeyboardKey.keyO): () => _logging.setOut(_now),
            const SingleActivator(LogicalKeyboardKey.keyT): () => unawaited(_trim(video)),
            const SingleActivator(LogicalKeyboardKey.keyM): () => unawaited(_marker(video)),
            const SingleActivator(LogicalKeyboardKey.keyX): _logging.clearMarks,
          },
          const SingleActivator(LogicalKeyboardKey.comma): () => unawaited(_clock.stepFrame(forward: false)),
          const SingleActivator(LogicalKeyboardKey.period): () => unawaited(_clock.stepFrame()),
          const SingleActivator(LogicalKeyboardKey.slash): () => _searchFocus.requestFocus(),
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): () => _searchFocus.requestFocus(),
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () => _searchFocus.requestFocus(),
        },
        child: Focus(
          focusNode: _pageFocus,
          autofocus: true,
          child: GestureDetector(
            onTap: () => _pageFocus.requestFocus(),
            behavior: HitTestBehavior.translucent,
            child: body,
          ),
        ),
      ),
    );
  }

  bool _fullscreen = false;

  /// Full screen on phones: sideways and without the system bars; back to upright after.
  void _setFullscreen(bool on) {
    setState(() => _fullscreen = on);
    if (on) {
      unawaited(
        SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]),
      );
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    } else {
      unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
      // Turning the phone sideways again shows the player full screen by itself.
      Future<void>.delayed(const Duration(seconds: 1), () {
        if (mounted && !_fullscreen) unawaited(SystemChrome.setPreferredOrientations(const []));
      });
    }
  }

  /// Full screen: the script, keywords and search slide in from the side.
  void _openPanel(Widget side) => unawaited(
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).closeButtonLabel,
      barrierColor: Colors.black38,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, _, _) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          elevation: 8,
          child: SafeArea(
            left: false,
            child: SizedBox(width: math.min(400, MediaQuery.sizeOf(context).width * 0.6), child: side),
          ),
        ),
      ),
      transitionBuilder: (context, animation, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.video,
    required this.indexState,
    required this.indexFraction,
    this.indexStage,
    required this.exportEnabled,
    required this.scriptExportEnabled,
    required this.onBack,
    required this.onExport,
    required this.onExportScript,
  });

  final VideoItem video;
  final IndexState indexState;
  final double? indexFraction;
  final String? indexStage;
  final bool exportEnabled;
  final bool scriptExportEnabled;
  final VoidCallback onBack;
  final ValueChanged<ExportFormat> onExport;
  final ValueChanged<ScriptFormat> onExportScript;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final meta = [
      if (video.durationSec > 0) formatClock(video.durationSec),
      if (video.width > 0) '${video.width}×${video.height}',
      if (video.shots > 0) l10n.shotsCount(video.shots),
    ].join('  ·  ');
    final indexing = indexState == IndexState.indexing || indexState == IndexState.queued;
    final compact = WindowSize.of(context).isCompact;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(Gap.xs, Gap.sm, compact ? Gap.xs : Gap.xl, Gap.sm),
          child: Row(
            children: [
              IconButton(tooltip: l10n.back, onPressed: onBack, icon: const Icon(Icons.arrow_back_rounded)),
              const SizedBox(width: Gap.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(video.name, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      indexing
                          ? (indexStage == 'proxy'
                                ? l10n.creatingProxy(formatPercent(indexFraction ?? 0))
                                : l10n.indexingVideo(formatPercent(indexFraction ?? 0)))
                          : meta,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<Object>(
                enabled: exportEnabled || scriptExportEnabled,
                tooltip: l10n.export,
                onSelected: (f) => switch (f) {
                  final ExportFormat f => onExport(f),
                  final ScriptFormat f => onExportScript(f),
                  _ => null,
                },
                itemBuilder: (context) => [
                  if (scriptExportEnabled) ...[
                    for (final f in ScriptFormat.values)
                      PopupMenuItem<Object>(value: f, child: Text(l10n.exportScriptAs(f.label))),
                    if (exportEnabled) NativeMenu.divider,
                  ],
                  if (exportEnabled)
                    for (final f in ExportFormat.values)
                      PopupMenuItem<Object>(value: f, child: Text(l10n.exportAs(f.label))),
                ],
                child: IgnorePointer(
                  child: compact
                      ? IconButton(
                          onPressed: exportEnabled || scriptExportEnabled ? () {} : null,
                          icon: const Icon(Icons.ios_share_rounded),
                        )
                      : OutlinedButton.icon(
                          onPressed: exportEnabled || scriptExportEnabled ? () {} : null,
                          icon: const Icon(Icons.ios_share_rounded, size: 18),
                          label: Text(l10n.export),
                        ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 2,
          child: indexing
              ? LinearProgressIndicator(value: indexState == IndexState.queued ? null : indexFraction)
              : null,
        ),
      ],
    );
  }
}

class _SidePanel extends ConsumerWidget {
  const _SidePanel({
    required this.videoId,
    required this.state,
    required this.mode,
    required this.accurateAvailable,
    required this.searchFocus,
    required this.searchEnabled,
    required this.onModeChanged,
    required this.onSeek,
  });

  final String videoId;
  final WorkspaceState state;
  final SearchMode mode;
  final bool accurateAvailable;
  final FocusNode searchFocus;
  final bool searchEnabled;
  final ValueChanged<SearchMode> onModeChanged;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final controller = ref.read(workspaceProvider(videoId).notifier);
    final effectiveMode = accurateAvailable ? mode : SearchMode.fast;
    final selected = state.selectedLabel;
    final segments = selected == null
        ? const <SegmentResult>[]
        : (selected.visibleSegments(includeRejected: state.showRejected)..sort((a, b) => a.start.compareTo(b.start)));
    final hasRejected = selected?.segments.length != selected?.visibleSegments().length;

    return ColoredBox(
      color: theme.colorScheme.surface,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, Gap.sm),
            sliver: SliverToBoxAdapter(
              child: SearchBox(
                focusNode: searchFocus,
                enabled: searchEnabled,
                mode: effectiveMode,
                accurateAvailable: accurateAvailable,
                onModeChanged: onModeChanged,
                onSearch: (q) => unawaited(controller.search(q, effectiveMode)),
              ),
            ),
          ),
          if (state.loaded && state.labels.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              sliver: SliverToBoxAdapter(
                child: SearchSuggestions(
                  onPick: searchEnabled ? (q) => unawaited(controller.search(q, effectiveMode)) : (_) {},
                ),
              ),
            ),
          if (state.labels.isNotEmpty) ...[
            _SectionTitle(title: l10n.searches, count: state.labels.length),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
              sliver: SliverList.builder(
                itemCount: state.labels.length,
                itemBuilder: (context, i) {
                  final label = state.labels[i];
                  return LabelTile(
                    key: ValueKey(label.id),
                    label: label,
                    selected: label.id == state.selectedLabelId,
                    onTap: () => controller.selectLabel(label.id),
                    onAction: (a) => switch (a) {
                      LabelAction.rerunFast => unawaited(controller.rerun(label.id, mode: SearchMode.fast)),
                      LabelAction.rerunAccurate => unawaited(controller.rerun(label.id, mode: SearchMode.accurate)),
                      LabelAction.toggleVisible => unawaited(controller.toggleVisible(label.id)),
                      LabelAction.cancel => controller.cancel(label.id),
                      LabelAction.remove => unawaited(controller.remove(label.id)),
                    },
                  );
                },
              ),
            ),
          ],
          if (selected != null) ...[
            _SectionTitle(
              title: l10n.momentsFor(selected.query),
              count: segments.length,
              trailing: hasRejected
                  ? TextButton(
                      onPressed: () => controller.setShowRejected(!state.showRejected),
                      child: Text(state.showRejected ? l10n.hideRejected : l10n.showRejected),
                    )
                  : null,
            ),
            if (segments.isEmpty && !selected.isRunning)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    l10n.noMoments,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.sm, 0, Gap.sm, Gap.xl),
              sliver: SliverList.builder(
                itemCount: segments.length,
                itemBuilder: (context, i) {
                  final s = segments[i];
                  return SegmentTile(
                    key: ValueKey('${selected.id}/${s.id}'),
                    segment: s,
                    color: LabelPalette.of(selected.colorIndex),
                    selected: s.id == state.selectedSegmentId,
                    feedback: selected.feedback[s.id],
                    onTap: () {
                      controller.selectSegment(selected.id, s.id);
                      onSeek(s.start);
                    },
                    onFeedback: (v) => unawaited(controller.setFeedback(selected.id, s.id, v)),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.count, this.trailing});
  final String title;
  final int count;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.md, Gap.xs),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            Flexible(
              child: Text(
                title.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: 0.6,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text('$count', style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const Spacer(),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
