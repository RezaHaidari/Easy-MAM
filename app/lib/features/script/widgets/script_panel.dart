import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/video_item.dart';
import '../../library/library_controller.dart';
import '../script_controller.dart';
import 'script_view.dart';

/// The video's script: every described segment, spoken line, tag and safety
/// flag in time order, with the analysis controls on top.
class ScriptPanel extends ConsumerStatefulWidget {
  const ScriptPanel({
    super.key,
    required this.videoId,
    required this.position,
    required this.onSeek,
    this.filterText = '',
    this.onFilterTextChanged,
  });

  final String videoId;
  final ValueNotifier<double> position;
  final ValueChanged<double> onSeek;

  /// Text filter (set from the Keywords tab).
  final String filterText;
  final ValueChanged<String>? onFilterTextChanged;

  @override
  ConsumerState<ScriptPanel> createState() => _ScriptPanelState();
}

class _ScriptPanelState extends ConsumerState<ScriptPanel> {
  var _filter = ScriptFilter.all;
  late final _text = TextEditingController(text: widget.filterText);

  // The playing scene. Derived from the player position, but only changes when the
  // playhead enters another scene, so playback does not rebuild the list every frame.
  final _activeScene = ValueNotifier<String?>(null);
  List<Annotation> _scenes = const [];
  VideoAnalysis? _source;

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_updateActive);
  }

  void _updateActive() {
    final t = widget.position.value;
    String? id;
    var lo = 0, hi = _scenes.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final s = _scenes[mid];
      if (t < s.start) {
        hi = mid - 1;
      } else if (t >= s.end) {
        lo = mid + 1;
      } else {
        id = s.id;
        break;
      }
    }
    _activeScene.value = id;
  }

  @override
  void didUpdateWidget(ScriptPanel old) {
    super.didUpdateWidget(old);
    if (widget.filterText != old.filterText && widget.filterText != _text.text) _text.text = widget.filterText;
  }

  @override
  void dispose() {
    widget.position.removeListener(_updateActive);
    _activeScene.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final library = ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final video = library.byId(widget.videoId);
    if (video == null) return const SizedBox.shrink();
    final analysis = ref.watch(videoAnalysisProvider(widget.videoId));
    final status = controller.analysisStateOf(video);
    final running = status == AnalysisState.analyzing || status == AnalysisState.queued;
    final all = analysis.annotations;
    if (!identical(analysis.analysis, _source)) {
      _source = analysis.analysis;
      _scenes = [
        for (final a in all)
          if (a.kind == 'scene') a,
      ]; // sorted by start, non-overlapping
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateActive();
      });
    }
    final needle = _text.text.trim();
    final visible = all.where((a) => _filter.accepts(a) && annotationMatches(a, needle)).toList(growable: false);
    int count(ScriptFilter f) => all.where(f.accepts).length;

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
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.sm),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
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
          ),
        ],
        Expanded(
          child: !analysis.loaded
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
              : ValueListenableBuilder<String?>(
                  valueListenable: _activeScene,
                  builder: (context, activeId, _) => ListView.builder(
                    padding: const EdgeInsets.fromLTRB(Gap.sm, 0, Gap.sm, Gap.xl),
                    itemCount: visible.length,
                    itemBuilder: (context, i) {
                      final a = visible[i];
                      return ScriptEntry(
                        key: ValueKey(a.id),
                        annotation: a,
                        active: a.id == activeId,
                        onSeek: widget.onSeek,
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
      ],
    );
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
        if (running)
          OutlinedButton.icon(
            onPressed: onCancel,
            icon: const Icon(Icons.stop_circle_outlined, size: 18),
            label: Text(l10n.cancel),
          )
        else
          FilledButton.tonalIcon(
            onPressed: onAnalyze,
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: Text(status == AnalysisState.analyzed ? l10n.reanalyze : l10n.analyze),
          ),
        const SizedBox(height: 6),
        if (running) ...[
          LinearProgressIndicator(value: status == AnalysisState.queued ? null : progress?.fraction),
          const SizedBox(height: 4),
          Text(
            '${analysisStageLabel(context, progress?.stage ?? 'queued')}'
            '${status == AnalysisState.queued ? '' : ' · ${formatPercent(progress?.fraction ?? 0)}'}',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ] else if (error != null)
          Text(l10n.analysisFailed(error!), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error))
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
      child: Padding(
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
