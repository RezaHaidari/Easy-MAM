import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/entities/search_label.dart';
import '../../domain/services/analysis_engine.dart';
import '../library/library_controller.dart';
import '../library/media_files.dart';

class WorkspaceState {
  const WorkspaceState({
    this.labels = const [],
    this.loaded = false,
    this.selectedLabelId,
    this.selectedSegmentId,
    this.showRejected = false,
    this.notice,
  });

  /// Newest first.
  final List<SearchLabel> labels;
  final bool loaded;
  final String? selectedLabelId;
  final String? selectedSegmentId;
  final bool showRejected;

  /// One-off message for the user (warnings from the engine, errors).
  final String? notice;

  SearchLabel? get selectedLabel => labels.where((l) => l.id == selectedLabelId).firstOrNull;
  bool get isBusy => labels.any((l) => l.isRunning);

  WorkspaceState copyWith({
    List<SearchLabel>? labels,
    bool? loaded,
    String? Function()? selectedLabelId,
    String? Function()? selectedSegmentId,
    bool? showRejected,
    String? Function()? notice,
  }) => WorkspaceState(
    labels: labels ?? this.labels,
    loaded: loaded ?? this.loaded,
    selectedLabelId: selectedLabelId != null ? selectedLabelId() : this.selectedLabelId,
    selectedSegmentId: selectedSegmentId != null ? selectedSegmentId() : this.selectedSegmentId,
    showRejected: showRejected ?? this.showRejected,
    notice: notice != null ? notice() : this.notice,
  );
}

final workspaceProvider = NotifierProvider.autoDispose.family<WorkspaceController, WorkspaceState, String>(
  WorkspaceController.new,
);

/// Searches of one video: runs query jobs and applies their streamed events.
class WorkspaceController extends Notifier<WorkspaceState> {
  WorkspaceController(this.videoId);

  final String videoId;
  final _jobs = <String, AnalysisJob<QueryResult>>{};
  var _nextId = 0;

  @override
  WorkspaceState build() {
    ref.onDispose(() {
      for (final job in _jobs.values) {
        job.cancel();
      }
    });
    Future.microtask(_load);
    return const WorkspaceState();
  }

  Future<void> _load() async {
    final labels = await ref.read(libraryRepositoryProvider).loadLabels(videoId);
    if (!ref.mounted) return;
    state = state.copyWith(labels: labels, loaded: true, selectedLabelId: () => labels.firstOrNull?.id);
  }

  Future<void> _persist() => ref.read(libraryRepositoryProvider).saveLabels(videoId, state.labels);

  void _update(String labelId, SearchLabel Function(SearchLabel l) change) {
    if (!ref.mounted) return;
    state = state.copyWith(labels: [for (final l in state.labels) l.id == labelId ? change(l) : l]);
  }

  int _nextColor() {
    final used = state.labels.map((l) => l.colorIndex).toSet();
    for (var i = 0; i < 64; i++) {
      if (!used.contains(i)) return i;
    }
    return state.labels.length;
  }

  /// Start a new search. Indexes the video first when needed.
  Future<void> search(String query, SearchMode mode) async {
    final text = query.trim();
    if (text.isEmpty) return;
    final label = SearchLabel(
      id: 'l${DateTime.now().microsecondsSinceEpoch}-${_nextId++}',
      query: text,
      colorIndex: _nextColor(),
      mode: mode,
      createdAt: DateTime.now(),
      progress: 0,
    );
    state = state.copyWith(
      labels: [label, ...state.labels],
      selectedLabelId: () => label.id,
      selectedSegmentId: () => null,
    );
    await _run(label.id);
  }

  /// Re-run an existing search, optionally in another mode.
  Future<void> rerun(String labelId, {SearchMode? mode}) async {
    _jobs.remove(labelId)?.cancel();
    _update(
      labelId,
      (l) => l.copyWith(
        mode: mode,
        status: LabelStatus.searching,
        error: () => null,
        progress: () => 0,
        feedback: const {},
        segments: const [],
      ),
    );
    await _run(labelId);
  }

  Future<void> _run(String labelId) async {
    final library = ref.read(libraryProvider.notifier);
    final ready = await library.ensureIndexed(videoId);
    if (!ref.mounted) return;
    final label = state.labels.where((l) => l.id == labelId).firstOrNull;
    if (label == null) return;
    if (!ready) {
      final reason = ref.read(libraryProvider).failed[videoId];
      _update(
        labelId,
        (l) => l.copyWith(status: LabelStatus.failed, error: () => reason ?? 'not_indexed', progress: () => null),
      );
      await _persist();
      return;
    }
    final video = ref.read(libraryProvider).byId(videoId)!;
    // Checking moments (accurate mode) reads frames, so Photos items are written out.
    final verify = label.mode == SearchMode.accurate;
    final local = verify ? await ref.read(mediaFilesProvider).local(video) : null;
    if (!ref.mounted) return;
    final job = ref
        .read(analysisEngineProvider)
        .query(QueryRequest(video: local ?? video.path, key: video.contentKey, query: label.query, verify: verify));
    _jobs[labelId] = job;
    final sub = job.events.listen((event) => _onEvent(labelId, event));
    try {
      final result = await job.result;
      _update(labelId, (l) => l.copyWith(segments: result.segments, status: LabelStatus.done, progress: () => null));
    } on EmaiException catch (e) {
      _update(
        labelId,
        (l) => l.copyWith(
          status: e.isCancelled ? LabelStatus.cancelled : LabelStatus.failed,
          error: () => e.isCancelled ? null : e.message,
          progress: () => null,
        ),
      );
    } finally {
      unawaited(sub.cancel());
      _jobs.remove(labelId);
    }
    if (ref.mounted) await _persist();
  }

  void _onEvent(String labelId, EngineEvent event) {
    switch (event) {
      case ScoresEvent(:final times, :final smoothed):
        _update(labelId, (l) => l.copyWith(scores: () => ScoreSeries(times, smoothed)));
      case SegmentsEvent(:final segments):
        _update(labelId, (l) => l.copyWith(segments: segments));
      case SegmentUpdatedEvent(:final segment):
        _update(labelId, (l) => l.copyWith(segments: [for (final s in l.segments) s.id == segment.id ? segment : s]));
      case ProgressEvent(:final stage, :final fraction):
        _update(
          labelId,
          (l) => l.copyWith(
            status: stage == 'verifying' || stage == 'loading_verifier' ? LabelStatus.verifying : LabelStatus.searching,
            progress: () => fraction,
          ),
        );
      case WarningEvent(:final message):
        if (ref.mounted) state = state.copyWith(notice: () => message);
      default:
        break;
    }
  }

  void cancel(String labelId) => _jobs[labelId]?.cancel();

  Future<void> remove(String labelId) async {
    _jobs.remove(labelId)?.cancel();
    final labels = state.labels.where((l) => l.id != labelId).toList();
    state = state.copyWith(
      labels: labels,
      selectedLabelId: () => state.selectedLabelId == labelId ? labels.firstOrNull?.id : state.selectedLabelId,
    );
    await _persist();
  }

  Future<void> toggleVisible(String labelId) async {
    _update(labelId, (l) => l.copyWith(visible: !l.visible));
    await _persist();
  }

  void selectLabel(String labelId) =>
      state = state.copyWith(selectedLabelId: () => labelId, selectedSegmentId: () => null);

  void selectSegment(String labelId, String segmentId) =>
      state = state.copyWith(selectedLabelId: () => labelId, selectedSegmentId: () => segmentId);

  /// Mark a segment as correct (true) / wrong (false); the same value again clears it.
  Future<void> setFeedback(String labelId, String segmentId, bool correct) async {
    _update(labelId, (l) {
      final next = {...l.feedback};
      if (next[segmentId] == correct) {
        next.remove(segmentId);
      } else {
        next[segmentId] = correct;
      }
      return l.copyWith(feedback: next);
    });
    await _persist();
  }

  void setShowRejected(bool value) => state = state.copyWith(showRejected: value);

  void clearNotice() => state = state.copyWith(notice: () => null);
}
