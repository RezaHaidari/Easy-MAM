import 'dart:async';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../library/analysis_error.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/video_item.dart';
import '../../library/library_controller.dart';
import '../script_controller.dart';
import 'script_view.dart';
import '../../../shared/widgets/native_menu.dart';

/// The video's script: every described segment, spoken line, tag and safety
/// flag in time order, with the analysis controls on top.
///
/// Follows playback: entries under the playhead are highlighted (with their
/// progress), and the list keeps the current entry in view. Scrolling by hand
/// stops following until "Back to playhead", a click on an entry, or play.
class ScriptPanel extends ConsumerStatefulWidget {
  const ScriptPanel({
    super.key,
    required this.videoId,
    required this.position,
    required this.onSeek,
    this.playing,
    this.follow,
    this.onHoverEntry,
    this.filterText = '',
    this.onFilterTextChanged,
  });

  final String videoId;
  final ValueListenable<double> position;
  final ValueChanged<double> onSeek;
  final ValueListenable<bool>? playing;

  /// Whether the list follows the playhead (shared so the timeline can turn it back on).
  final ValueNotifier<bool>? follow;

  /// The entry under the mouse (null when none), to outline it on the timeline.
  final ValueChanged<String?>? onHoverEntry;

  /// Text filter (set from the Keywords tab).
  final String filterText;
  final ValueChanged<String>? onFilterTextChanged;

  @override
  ConsumerState<ScriptPanel> createState() => _ScriptPanelState();
}

class _ScriptPanelState extends ConsumerState<ScriptPanel> {
  var _filter = ScriptFilter.all;
  late final _text = TextEditingController(text: widget.filterText);
  final _scroll = ScrollController();
  late final ValueNotifier<bool> _follow = widget.follow ?? ValueNotifier(true);

  // Entries under the playhead. Derived from the position, but only changes when the
  // playhead crosses an entry boundary, so playback does not rebuild the list every frame.
  final _active = ValueNotifier<Set<String>>(const {});
  List<Annotation> _all = const [];
  List<Annotation> _visible = const [];
  final _keys = <String, GlobalKey>{};
  VideoAnalysis? _source;

  /// The entries the list keeps in view: the visible ones under the playhead (first and last),
  /// or the last one that has started when nothing plays.
  (String, String)? _current;
  bool _programmaticScroll = false;

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_onPosition);
    widget.playing?.addListener(_onPlaying);
    _follow.addListener(_onFollow);
  }

  @override
  void didUpdateWidget(ScriptPanel old) {
    super.didUpdateWidget(old);
    if (widget.filterText != old.filterText && widget.filterText != _text.text) _text.text = widget.filterText;
    if (old.position != widget.position) {
      old.position.removeListener(_onPosition);
      widget.position.addListener(_onPosition);
    }
  }

  @override
  void dispose() {
    widget.position.removeListener(_onPosition);
    widget.playing?.removeListener(_onPlaying);
    _follow.removeListener(_onFollow);
    if (widget.follow == null) _follow.dispose();
    _active.dispose();
    _scroll.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onPlaying() {
    if (widget.playing?.value ?? false) _follow.value = true;
  }

  void _onFollow() {
    final c = _current;
    if (_follow.value && c != null) _reveal(c.$1, c.$2);
  }

  void _onPosition() {
    final t = widget.position.value;
    // _all is sorted by start: stop at the first entry that has not started.
    final active = <String>{};
    for (final a in _all) {
      if (a.start > t) break;
      if (t < a.end) active.add(a.id);
    }
    if (!setEquals(active, _active.value)) _active.value = active;

    String? first, last, started;
    for (final a in _visible) {
      if (a.start > t + 0.05) break;
      started = a.id;
      if (active.contains(a.id)) {
        first ??= a.id;
        last = a.id;
      }
    }
    final current = first != null ? (first, last!) : (started == null ? null : (started, started));
    if (current != _current) {
      _current = current;
      if (current != null && _follow.value) _reveal(current.$1, current.$2);
    }
  }

  /// Scrolls so that the entries [firstId]..[lastId] are in view, the first one near the top,
  /// unless they are already comfortably visible.
  void _reveal(String firstId, String lastId, {int attempt = 0}) {
    if (!_scroll.hasClients) return;
    final firstCtx = _keys[firstId]?.currentContext;
    final position = _scroll.position;
    if (firstCtx == null) {
      // Not built yet (far off screen): jump near it by index, then refine once it exists.
      final index = _visible.indexWhere((a) => a.id == firstId);
      if (index < 0 || attempt > 3) return;
      _programmaticScroll = true;
      _scroll.jumpTo(
        (position.maxScrollExtent * index / math.max(1, _visible.length - 1)).clamp(0, position.maxScrollExtent),
      );
      _programmaticScroll = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reveal(firstId, lastId, attempt: attempt + 1);
      });
      return;
    }
    double? topOf(BuildContext? ctx) {
      final box = ctx?.findRenderObject();
      if (box is! RenderBox || !box.attached) return null;
      return RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
    }

    final top = topOf(firstCtx);
    if (top == null) return;
    final lastCtx = _keys[lastId]?.currentContext;
    final lastBox = lastCtx?.findRenderObject();
    final bottom = (topOf(lastCtx) ?? top) + (lastBox is RenderBox ? lastBox.size.height : 0);
    final view = position.viewportDimension;
    final lead = view * 0.08;
    final inTop = top - position.pixels;
    final inBottom = bottom - position.pixels;
    if (attempt == 0 && inTop >= 0 && inBottom <= view * 0.9) return; // already in view
    // Start the group near the top; if it is taller than the view, keep its newest entry visible.
    final target = (bottom - top <= view - 2 * lead ? top - lead : bottom - view * 0.85)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((target - position.pixels).abs() < 2) return;
    _programmaticScroll = true;
    final done = attempt == 0 && (target - position.pixels).abs() < view * 2
        ? _scroll.animateTo(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic)
        : Future<void>.sync(() => _scroll.jumpTo(target));
    done.whenComplete(() => _programmaticScroll = false);
  }

  bool _onScrollNotification(UserScrollNotification n) {
    if (!_programmaticScroll && n.direction != ScrollDirection.idle) _follow.value = false;
    return false;
  }

  void _seekTo(Annotation a) {
    _follow.value = true;
    widget.onSeek(a.start);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final library = watchLibraryItem(ref, widget.videoId);
    final controller = ref.read(libraryProvider.notifier);
    final video = library.byId(widget.videoId);
    if (video == null) return const SizedBox.shrink();
    final analysis = ref.watch(videoAnalysisProvider(widget.videoId));
    final status = controller.analysisStateOf(video);
    final running = status == AnalysisState.analyzing || status == AnalysisState.queued;
    final all = analysis.annotations;
    if (!identical(analysis.analysis, _source)) {
      _source = analysis.analysis;
      _all = [...all]..sort((a, b) => a.start.compareTo(b.start));
    }
    final needle = _text.text.trim();
    final visible = all.where((a) => _filter.accepts(a) && annotationMatches(a, needle)).toList(growable: false);
    final changed = visible.length != _visible.length || !_sameIds(visible, _visible);
    _visible = visible;
    if (changed) {
      _current = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onPosition();
      });
    }
    int count(ScriptFilter f) => all.where(f.accepts).length;
    GlobalKey keyOf(String id) => _keys.putIfAbsent(id, GlobalKey.new);

    // Phones: one row (what to show, find, analyse again) instead of three; the filter
    // field opens from it.
    final compact = WindowSize.of(context).isCompact;
    final idle = !running && library.analysisFailed[video.id] == null && status == AnalysisState.analyzed;
    if (compact && all.isNotEmpty) {
      final filterField = Padding(
        padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.sm),
        child: TextField(
          controller: _text,
          autofocus: needle.isEmpty,
          onChanged: (v) {
            setState(() {});
            widget.onFilterTextChanged?.call(v);
          },
          decoration: InputDecoration(
            isDense: true,
            hintText: l10n.filterScript,
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            suffixIcon: IconButton(
              tooltip: l10n.clear,
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () {
                _text.clear();
                setState(() => _searching = false);
                widget.onFilterTextChanged?.call('');
              },
            ),
          ),
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!idle)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, 0),
              child: _AnalysisBar(
                video: video,
                depth: controller.depthOf(video),
                status: status,
                progress: library.analysis[video.id],
                error: library.analysisFailed[video.id],
                onDepth: (d) => unawaited(controller.setDepth(video.id, d)),
                onAnalyze: () => unawaited(controller.analyze(video.id)),
                onCancel: () => controller.cancelAnalysis(video.id),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.xs, Gap.xs, Gap.xs),
            child: Row(
              children: [
                PopupMenuButton<ScriptFilter>(
                  tooltip: l10n.filterScript,
                  initialValue: _filter,
                  onSelected: (f) => setState(() => _filter = f),
                  itemBuilder: (context) => [
                    for (final f in ScriptFilter.values)
                      NativeMenuItem(
                        value: f,
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 5,
                              backgroundColor: f == ScriptFilter.all
                                  ? theme.colorScheme.outline
                                  : AnnotationPalette.of(f.name),
                            ),
                            const SizedBox(width: Gap.md),
                            Expanded(child: Text(_filterLabel(context, f))),
                            Text('${count(f)}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                  ],
                  child: SizedBox(
                    height: 44,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${_filterLabel(context, _filter)} · ${count(_filter)}',
                            style: theme.textTheme.labelLarge,
                          ),
                          const Icon(Icons.arrow_drop_down_rounded),
                        ],
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: l10n.filterScript,
                  isSelected: _searching || needle.isNotEmpty,
                  onPressed: () => setState(() => _searching = !_searching || needle.isNotEmpty),
                  icon: const Icon(Icons.search_rounded),
                ),
                if (idle)
                  PopupMenuButton<AnalysisDepth>(
                    tooltip: l10n.reanalyze,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    onSelected: (d) => unawaited(controller.analyze(video.id, depth: d)),
                    itemBuilder: (context) => [
                      for (final d in AnalysisDepth.values)
                        NativeMenuItem(
                          value: d,
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('${l10n.reanalyze} · ${depthLabel(context, d)}'),
                            subtitle: Text(_AnalysisBar._depthHint(context, d)),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (_searching || needle.isNotEmpty) filterField,
          Expanded(child: _list(context, analysis, all, visible, running, needle, keyOf)),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, 0),
          child: _AnalysisBar(
            video: video,
            depth: controller.depthOf(video),
            status: status,
            progress: library.analysis[video.id],
            error: library.analysisFailed[video.id],
            onDepth: (d) => unawaited(controller.setDepth(video.id, d)),
            onAnalyze: () => unawaited(controller.analyze(video.id)),
            onCancel: () => controller.cancelAnalysis(video.id),
          ),
        ),
        if (all.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, 0),
            child: TextField(
              controller: _text,
              onChanged: (v) {
                setState(() {});
                widget.onFilterTextChanged?.call(v);
              },
              decoration: InputDecoration(
                isDense: true,
                hintText: l10n.filterScript,
                prefixIcon: const Icon(Icons.filter_list_rounded, size: 18),
                suffixIcon: needle.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l10n.clear,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _text.clear();
                          setState(() {});
                          widget.onFilterTextChanged?.call('');
                        },
                      ),
              ),
            ),
          ),
          _ChipRow(
            scroll: WindowSize.of(context).isCompact,
            children: [
              for (final f in ScriptFilter.values)
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text('${_filterLabel(context, f)} ${count(f)}'),
                  avatar: f == ScriptFilter.all
                      ? null
                      : CircleAvatar(radius: 4, backgroundColor: AnnotationPalette.of(f.name)),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
            ],
          ),
        ],
        Expanded(child: _list(context, analysis, all, visible, running, needle, keyOf)),
      ],
    );
  }

  /// Opened from the phone toolbar: the filter field.
  bool _searching = false;

  Widget _list(
    BuildContext context,
    VideoAnalysisState analysis,
    List<Annotation> all,
    List<Annotation> visible,
    bool running,
    String needle,
    GlobalKey Function(String id) keyOf,
  ) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return !analysis.loaded
        ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
        : all.isEmpty
        ? _EmptyScript(running: running)
        : visible.isEmpty
        ? Center(
            child: Text(
              l10n.noScriptMatches,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          )
        : Stack(
            children: [
              NotificationListener<UserScrollNotification>(
                onNotification: _onScrollNotification,
                child: ValueListenableBuilder<Set<String>>(
                  valueListenable: _active,
                  builder: (context, active, _) => ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(Gap.sm, 0, Gap.sm, 72),
                    itemCount: visible.length,
                    itemBuilder: (context, i) {
                      final a = visible[i];
                      final isActive = active.contains(a.id);
                      return ScriptEntry(
                        key: keyOf(a.id),
                        annotation: a,
                        active: isActive,
                        position: isActive ? widget.position : null,
                        onSeek: (_) => _seekTo(a),
                        onHover: widget.onHoverEntry == null
                            ? null
                            : (inside) => widget.onHoverEntry!(inside ? a.id : null),
                        onKeyword: (k) {
                          _text.text = k;
                          setState(() {});
                          widget.onFilterTextChanged?.call(k);
                        },
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: Gap.md,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _follow,
                  builder: (context, follow, _) => IgnorePointer(
                    ignoring: follow,
                    child: AnimatedOpacity(
                      opacity: follow ? 0 : 1,
                      duration: const Duration(milliseconds: 180),
                      child: Center(
                        child: FilledButton.tonalIcon(
                          onPressed: () => _follow.value = true,
                          icon: const Icon(Icons.my_location_rounded, size: 16),
                          label: Text(l10n.scriptBackToPlayhead),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
  }

  static bool _sameIds(List<Annotation> a, List<Annotation> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }
}

String _filterLabel(BuildContext context, ScriptFilter f) {
  final l10n = context.l10n;
  return switch (f) {
    ScriptFilter.all => l10n.filterAll,
    ScriptFilter.scene => l10n.kindScenes,
    ScriptFilter.speech => l10n.kindSpeech,
    ScriptFilter.tag => l10n.kindTags,
    ScriptFilter.safety => l10n.kindSafety,
  };
}

String depthLabel(BuildContext context, AnalysisDepth d) {
  final l10n = context.l10n;
  return switch (d) {
    AnalysisDepth.quick => l10n.depthQuick,
    AnalysisDepth.standard => l10n.depthStandard,
    AnalysisDepth.deep => l10n.depthDeep,
  };
}

String analysisStageLabel(BuildContext context, String stage) {
  final l10n = context.l10n;
  return switch (stage) {
    'tags' => l10n.stageTags,
    'loading_transcriber' || 'audio' || 'speech' => l10n.stageSpeech,
    'loading_describer' || 'scenes' => l10n.stageScenes,
    'queued' => l10n.statusQueued,
    _ => l10n.stagePreparing,
  };
}

/// Depth selector + analyze / progress / cancel.
class _AnalysisBar extends StatelessWidget {
  const _AnalysisBar({
    required this.video,
    required this.depth,
    required this.status,
    required this.progress,
    required this.error,
    required this.onDepth,
    required this.onAnalyze,
    required this.onCancel,
  });

  final VideoItem video;
  final AnalysisDepth depth;
  final AnalysisState status;
  final IndexProgress? progress;
  final String? error;
  final ValueChanged<AnalysisDepth> onDepth;
  final VoidCallback onAnalyze;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final running = status == AnalysisState.analyzing || status == AnalysisState.queued;
    final action = running
        ? OutlinedButton.icon(
            onPressed: onCancel,
            icon: const Icon(Icons.stop_circle_outlined, size: 18),
            label: Text(l10n.cancel),
          )
        : FilledButton.tonalIcon(
            onPressed: onAnalyze,
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: Text(status == AnalysisState.analyzed ? l10n.reanalyze : l10n.analyze),
          );
    final note = running
        ? '${analysisStageLabel(context, progress?.stage ?? 'queued')}'
              '${status == AnalysisState.queued ? '' : ' · ${formatPercent(progress?.fraction ?? 0)}'}'
        : null;
    // Phones: depth as a menu next to the button, one row instead of three.
    if (WindowSize.of(context).isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PopupMenuButton<AnalysisDepth>(
                tooltip: l10n.importDepthTooltip,
                enabled: !running,
                initialValue: depth,
                onSelected: onDepth,
                itemBuilder: (context) => [
                  for (final d in AnalysisDepth.values)
                    NativeMenuItem(
                      value: d,
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(depthLabel(context, d)),
                        subtitle: Text(_depthHint(context, d)),
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: Gap.sm),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(depthLabel(context, depth), style: theme.textTheme.labelLarge),
                      const Icon(Icons.arrow_drop_down_rounded),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(child: action),
            ],
          ),
          if (running) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: status == AnalysisState.queued ? null : progress?.fraction),
            const SizedBox(height: 2),
            Text(note!, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          ] else if (error != null)
            Text(
              l10n.analysisFailed(analysisErrorText(context, error!)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<AnalysisDepth>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [
            for (final d in AnalysisDepth.values)
              ButtonSegment(value: d, label: Text(depthLabel(context, d)), tooltip: _depthHint(context, d)),
          ],
          selected: {depth},
          onSelectionChanged: running ? null : (s) => onDepth(s.first),
        ),
        const SizedBox(height: Gap.sm),
        action,
        const SizedBox(height: 6),
        if (running) ...[
          LinearProgressIndicator(value: status == AnalysisState.queued ? null : progress?.fraction),
          const SizedBox(height: 4),
          Text(note!, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        ] else if (error != null)
          Text(
            l10n.analysisFailed(analysisErrorText(context, error!)),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
          )
        else if (video.analyzedDepth != null && video.analyzedDepth != depth)
          Text(
            l10n.analyzedAtDepth(depthLabel(context, video.analyzedDepth!)),
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
      ],
    );
  }

  static String _depthHint(BuildContext context, AnalysisDepth d) {
    final l10n = context.l10n;
    return switch (d) {
      AnalysisDepth.quick => l10n.depthQuickHint,
      AnalysisDepth.standard => l10n.depthStandardHint,
      AnalysisDepth.deep => l10n.depthDeepHint,
    };
  }
}

class _EmptyScript extends StatelessWidget {
  const _EmptyScript({required this.running});
  final bool running;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(running ? Icons.hourglass_top_rounded : Icons.subject_rounded, size: 36, color: muted),
            const SizedBox(height: Gap.md),
            Text(running ? l10n.scriptBeingWritten : l10n.scriptEmptyTitle, style: theme.textTheme.titleSmall),
            const SizedBox(height: Gap.xs),
            Text(
              l10n.scriptEmptyBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Filter chips: wrapped where there is room, one scrolling row on phones.
class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.scroll, required this.children});
  final bool scroll;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!scroll) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.sm),
        child: Wrap(spacing: 6, runSpacing: 6, children: children),
      );
    }
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) => children[i],
      ),
    );
  }
}
