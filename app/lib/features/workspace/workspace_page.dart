import 'dart:async';
import 'dart:io';

import 'package:emai_engine/emai_engine.dart' show Annotation, SegmentResult, SegmentStatus, VideoAnalysis;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../app/l10n.dart';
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
import '../models/models_controller.dart';
import '../script/script_controller.dart';
import '../script/widgets/keywords_panel.dart';
import '../script/widgets/script_panel.dart';
import '../settings/settings_controller.dart';
import 'widgets/search_panel.dart';
import 'widgets/timeline.dart';
import 'workspace_controller.dart';

class WorkspacePage extends ConsumerStatefulWidget {
  const WorkspacePage({super.key, required this.videoId, this.initialTime});
  final String videoId;

  /// Seek here once the video is open (deep links from library search).
  final double? initialTime;

  @override
  ConsumerState<WorkspacePage> createState() => _WorkspacePageState();
}

/// Side panel tabs.
enum _Tab { search, script, keywords }

/// Script lanes drawn under the search lanes on the timeline.
const _scriptLanes = ['scene', 'speech', 'safety'];

class _WorkspacePageState extends ConsumerState<WorkspacePage> with SingleTickerProviderStateMixin {
  late final MediaPlayer _player;
  late final TabController _tabs;
  String _scriptFilter = '';
  final _position = ValueNotifier<double>(0);
  final _searchFocus = FocusNode();
  final _pageFocus = FocusNode();
  StreamSubscription<Duration>? _positionSub;
  SearchMode? _mode;

  @override
  void initState() {
    super.initState();
    _player = ref.read(mediaPlayerFactoryProvider)();
    final video = ref.read(libraryProvider).byId(widget.videoId);
    final start = widget.initialTime;
    // Open on the script when the video has one (or when arriving from a search hit).
    final initialTab = (start != null || (video?.analyzedDepth != null)) ? _Tab.script : _Tab.search;
    _tabs = TabController(length: _Tab.values.length, vsync: this, initialIndex: initialTab.index);
    if (video != null && File(video.path).existsSync()) {
      unawaited(_player.open(video.path).then((_) => start == null ? null : _seek(start)));
    }
    if (start != null) _position.value = start;
    _positionSub = _player.positionStream.listen((d) => _position.value = d.inMilliseconds / 1000);
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _tabs.dispose();
    unawaited(_player.dispose());
    _position.dispose();
    _searchFocus.dispose();
    _pageFocus.dispose();
    super.dispose();
  }

  WorkspaceController get _controller => ref.read(workspaceProvider(widget.videoId).notifier);

  void _seek(double seconds) {
    _position.value = seconds;
    unawaited(_player.seek(Duration(milliseconds: (seconds * 1000).round())));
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

  Future<void> _export(ExportFormat format, VideoItem video, List<SearchLabel> labels) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final name = '${p.basenameWithoutExtension(video.name)}.labels.${format.extension}';
    final location = await getSaveLocation(suggestedName: name);
    if (location == null) return;
    final content = const ResultExporter().export(format, video, labels.where((l) => l.segments.isNotEmpty).toList());
    await File(location.path).writeAsString(content);
    messenger.showSnackBar(SnackBar(content: Text(l10n.exportedTo(location.path))));
  }

  Future<void> _exportScript(ScriptFormat format, VideoItem video, VideoAnalysis analysis) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final name = '${p.basenameWithoutExtension(video.name)}.script.${format.extension}';
    final location = await getSaveLocation(suggestedName: name);
    if (location == null) return;
    await File(location.path).writeAsString(const ScriptExporter().export(format, video, analysis));
    messenger.showSnackBar(SnackBar(content: Text(l10n.exportedTo(location.path))));
  }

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
    final library = ref.watch(libraryProvider);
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
    final fileMissing = !File(video.path).existsSync();

    ref.listen(workspaceProvider(widget.videoId).select((s) => s.notice), (_, notice) {
      if (notice == null) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
      _controller.clearNotice();
    });

    final analysis = ref.watch(videoAnalysisProvider(widget.videoId));
    final timelineLabels = [
      ...ws.labels.where((l) => l.visible || l.id == ws.selectedLabelId),
      ..._annotationLanes(analysis.annotations),
    ];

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
                child: ColoredBox(color: Colors.black, child: _player.buildView(context)),
              ),
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        _PlayerControls(
          player: _player,
          position: _position,
          duration: video.durationSec,
          onPrev: () => _jumpSegment(-1),
          onNext: () => _jumpSegment(1),
        ),
        const SizedBox(height: Gap.sm),
        TimelineView(
          duration: video.durationSec > 0 ? video.durationSec : 1,
          labels: timelineLabels,
          position: _position,
          cuts: video.cuts,
          thumbnails: video.thumbnails,
          selectedLabelId: ws.selectedLabelId,
          selectedSegmentId: ws.selectedSegmentId,
          showRejected: ws.showRejected,
          emptyHint: l10n.timelineEmpty,
          onSeek: _seek,
          onSegmentTap: (label, segment) {
            if (label.id.startsWith('@')) {
              _tabs.animateTo(_Tab.script.index);
            } else {
              _controller.selectSegment(label.id, segment.id);
            }
            _seek(segment.start);
          },
        ),
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l10n.tabSearch, height: 42),
            Tab(text: l10n.tabScript, height: 42),
            Tab(text: l10n.tabKeywords, height: 42),
          ],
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
                filterText: _scriptFilter,
                onFilterTextChanged: (v) => _scriptFilter = v,
              ),
              KeywordsPanel(videoId: widget.videoId, onKeyword: _showInScript),
            ],
          ),
        ),
      ],
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () => unawaited(_player.playOrPause()),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _seek((_position.value - 5).clamp(0, video.durationSec)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _seek((_position.value + 5).clamp(0, video.durationSec)),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                video: video,
                indexState: indexState,
                indexFraction: indexProgress?.fraction,
                exportEnabled: ws.labels.any((l) => l.segments.isNotEmpty),
                scriptExportEnabled: analysis.annotations.isNotEmpty,
                onBack: () => context.go('/'),
                onExport: (format) => _export(format, video, ws.labels),
                onExportScript: (format) => _exportScript(format, video, analysis.analysis!),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final wide = c.maxWidth >= 980;
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Padding(padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.lg, Gap.xl), child: main),
                          ),
                          const VerticalDivider(width: 1),
                          SizedBox(width: 360, child: side),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Padding(padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md), child: main),
                        ),
                        const Divider(),
                        Expanded(flex: 2, child: side),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.video,
    required this.indexState,
    required this.indexFraction,
    required this.exportEnabled,
    required this.scriptExportEnabled,
    required this.onBack,
    required this.onExport,
    required this.onExportScript,
  });

  final VideoItem video;
  final IndexState indexState;
  final double? indexFraction;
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.xl, Gap.md),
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
                      indexing ? l10n.indexingVideo(formatPercent(indexFraction ?? 0)) : meta,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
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
                    if (exportEnabled) const PopupMenuDivider(),
                  ],
                  if (exportEnabled)
                    for (final f in ExportFormat.values)
                      PopupMenuItem<Object>(value: f, child: Text(l10n.exportAs(f.label))),
                ],
                child: IgnorePointer(
                  child: OutlinedButton.icon(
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
    required this.player,
    required this.position,
    required this.duration,
    required this.onPrev,
    required this.onNext,
  });

  final MediaPlayer player;
  final ValueNotifier<double> position;
  final double duration;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        StreamBuilder<bool>(
          stream: player.playingStream,
          initialData: player.isPlaying,
          builder: (context, snap) => IconButton.filledTonal(
            tooltip: l10n.playPause,
            onPressed: () => unawaited(player.playOrPause()),
            icon: Icon((snap.data ?? false) ? Icons.pause_rounded : Icons.play_arrow_rounded),
          ),
        ),
        const SizedBox(width: Gap.sm),
        ValueListenableBuilder<double>(
          valueListenable: position,
          builder: (context, t, _) => Text(
            '${formatClock(t)} / ${formatClock(duration)}',
            style: TextStyle(color: muted, fontFeatures: const [FontFeature.tabularFigures()], fontSize: 13),
          ),
        ),
        const Spacer(),
        IconButton(tooltip: l10n.previousMoment, onPressed: onPrev, icon: const Icon(Icons.skip_previous_rounded)),
        IconButton(tooltip: l10n.nextMoment, onPressed: onNext, icon: const Icon(Icons.skip_next_rounded)),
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
