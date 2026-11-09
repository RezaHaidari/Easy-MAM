import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart' show Annotation, SegmentResult, SegmentStatus, VideoAnalysis;
import 'package:flutter/foundation.dart';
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
import '../library/widgets/item_menu.dart';
import '../library/media_files.dart';
import '../models/models_controller.dart';
import '../script/script_controller.dart';
import '../script/widgets/keywords_panel.dart';
import '../script/widgets/script_panel.dart';
import '../settings/settings_controller.dart';
import 'playback_clock.dart';
import 'widgets/search_panel.dart';
import 'widgets/phone_player.dart';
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
enum _Tab { search, script, transcript, keywords, onScreen, people }

/// Script lanes drawn under the search lanes on the timeline.
const _scriptLanes = ['scene', 'speech', 'safety'];

class _WorkspacePageState extends ConsumerState<WorkspacePage> with TickerProviderStateMixin {
  late final MediaPlayer _player;
  late final PlaybackClock _clock;
  late final TabController _tabs;
  String _scriptFilter = '';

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

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fileMissing)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.md),
            child: NoticeBanner(tone: NoticeTone.error, message: l10n.fileMissing(video.path)),
          ),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: video.aspectRatio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ItemContextMenu(
                  item: video,
                  child: ColoredBox(color: Colors.black, child: _player.buildView(context)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        _PlayerControls(
          clock: _clock,
          duration: video.durationSec,
          onPrev: () => _jumpSegment(-1),
          onNext: () => _jumpSegment(1),
          source: _proxyAvailable(video)
              ? _PreviewSource(
                  usingProxy: _usingProxy,
                  proxyHeight: video.proxyHeight,
                  onChanged: (proxy) => unawaited(_setPreviewSource(video, proxy)),
                )
              : null,
        ),
        const SizedBox(height: Gap.sm),
        timeline(compact: false),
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
    void back() => context.canPop() ? context.pop() : context.go('/');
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
                    main: Padding(padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.lg, Gap.xl), child: main),
                    side: side,
                  );
                }
                // Tablets upright: the player above, the panels below.
                return Column(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Padding(padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md), child: main),
                    ),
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
          const SingleActivator(LogicalKeyboardKey.space): () => unawaited(_clock.togglePlay()),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _nudge(-5),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _nudge(5),
          const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () => _nudge(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () => _nudge(1),
          const SingleActivator(LogicalKeyboardKey.comma): () => unawaited(_clock.stepFrame(forward: false)),
          const SingleActivator(LogicalKeyboardKey.period): () => unawaited(_clock.stepFrame()),
          const SingleActivator(LogicalKeyboardKey.home): () => _seek(0),
          const SingleActivator(LogicalKeyboardKey.end): () => _seek(video.durationSec),
          const SingleActivator(LogicalKeyboardKey.keyJ): () => _jumpSegment(-1),
          const SingleActivator(LogicalKeyboardKey.keyK): () => _jumpSegment(1),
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

class _PlayerControls extends StatelessWidget {
  const _PlayerControls({
    required this.clock,
    required this.duration,
    required this.onPrev,
    required this.onNext,
    this.source,
  });

  final PlaybackClock clock;
  final double duration;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  /// Proxy / original switch; null when the video has no proxy.
  final Widget? source;

  static const _rates = [0.25, 0.5, 1.0, 1.25, 1.5, 2.0];

  static String _rateLabel(double r) => '${r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString()}×';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    // Touch screens: no keyboard hints. Narrow screens: no frame stepping (the timeline
    // scrubs precisely), so the essentials fit an iPhone SE.
    final touch = isTouchPlatform(context);
    String hint(String label, String key) => touch ? label : '$label ($key)';
    return LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 440;
        return Row(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: clock.playing,
              builder: (context, playing, _) => IconButton.filledTonal(
                tooltip: hint(l10n.playPause, 'Space'),
                onPressed: () => unawaited(clock.togglePlay()),
                icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
              ),
            ),
            const SizedBox(width: Gap.xs),
            if (!narrow) ...[
              IconButton(
                tooltip: hint(l10n.previousFrame, ','),
                onPressed: () => unawaited(clock.stepFrame(forward: false)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: hint(l10n.nextFrame, '.'),
                onPressed: () => unawaited(clock.stepFrame()),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              const SizedBox(width: Gap.xs),
            ],
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _Clock(position: clock.position, duration: duration, color: muted),
                ),
              ),
            ),
            if (source != null) ...[source!, const SizedBox(width: Gap.sm)],
            ValueListenableBuilder<double>(
              valueListenable: clock.rate,
              builder: (context, rate, _) => PopupMenuButton<double>(
                tooltip: l10n.playbackSpeed,
                initialValue: rate,
                onSelected: (r) => unawaited(clock.setRate(r)),
                itemBuilder: (context) => [for (final r in _rates) NativeMenuItem(value: r, label: _rateLabel(r))],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: Gap.xs),
                  child: Text(
                    _rateLabel(rate),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: rate == 1 ? muted : Theme.of(context).colorScheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: hint(l10n.previousMoment, 'J'),
              onPressed: onPrev,
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            IconButton(
              tooltip: hint(l10n.nextMoment, 'K'),
              onPressed: onNext,
              icon: const Icon(Icons.skip_next_rounded),
            ),
          ],
        );
      },
    );
  }
}

/// "1:23.4 / 5:00": tenths of a second while paused or scrubbing, so frame steps are visible.
class _Clock extends StatelessWidget {
  const _Clock({required this.position, required this.duration, required this.color});
  final ValueListenable<double> position;
  final double duration;
  final Color color;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: position,
    builder: (context, t, _) {
      final tenths = ((t - t.floorToDouble()) * 10).floor().clamp(0, 9);
      return Text(
        '${formatClock(t)}.$tenths / ${formatClock(duration)}',
        style: TextStyle(color: color, fontFeatures: const [FontFeature.tabularFigures()], fontSize: 13),
      );
    },
  );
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

/// Compact switch between the proxy and the original file.
class _PreviewSource extends StatelessWidget {
  const _PreviewSource({required this.usingProxy, required this.proxyHeight, required this.onChanged});
  final bool usingProxy;
  final int proxyHeight;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Tooltip(
      message: l10n.previewSourceTooltip,
      child: MamSegmented<bool>(
        segments: [
          MamSegment(value: true, label: l10n.previewProxy(proxyHeight)),
          MamSegment(value: false, label: l10n.previewOriginal),
        ],
        selected: usingProxy,
        onChanged: (s) => onChanged(s),
      ),
    );
  }
}
