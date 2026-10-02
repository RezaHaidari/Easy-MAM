import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../library/library_controller.dart';

/// The script (time-coded annotations) of one video: loaded from the engine's
/// store, then kept current by [LibraryController] while an analysis runs.
final videoAnalysisProvider = NotifierProvider.autoDispose.family<VideoAnalysisController, VideoAnalysisState, String>(
  VideoAnalysisController.new,
);

class VideoAnalysisState {
  const VideoAnalysisState({this.analysis, this.loaded = false});
  final VideoAnalysis? analysis;
  final bool loaded;

  List<Annotation> get annotations => analysis?.annotations ?? const [];
  List<Annotation> of(String kind) => annotations.where((a) => a.kind == kind).toList(growable: false);
}

class VideoAnalysisController extends Notifier<VideoAnalysisState> {
  VideoAnalysisController(this.videoId);
  final String videoId;

  @override
  VideoAnalysisState build() {
    Future.microtask(reload);
    return const VideoAnalysisState();
  }

  Future<void> reload() async {
    final video = ref.read(libraryProvider).byId(videoId);
    VideoAnalysis? analysis;
    if (video != null) {
      try {
        analysis = await ref.read(analysisEngineProvider).analysis(video.path, key: video.contentKey);
      } catch (_) {
        analysis = null; // engine unavailable or unreadable file: show the empty state
      }
    }
    if (ref.mounted) state = VideoAnalysisState(analysis: analysis, loaded: true);
  }

  /// A new analysis started: stages that run again are replaced as their annotations arrive.
  void begin(List<String> stages) {
    final current = state.analysis;
    if (current == null) {
      state = const VideoAnalysisState(analysis: VideoAnalysis(), loaded: true);
      return;
    }
    state = VideoAnalysisState(
      analysis: VideoAnalysis(
        depth: current.depth,
        stages: current.stages,
        annotations: current.annotations.where((a) => !stages.contains(a.source)).toList(),
        keywords: current.keywords,
      ),
      loaded: true,
    );
  }

  void add(Annotation annotation) => addAll([annotation]);

  /// Appends a batch of live annotations (one rebuild per batch).
  void addAll(List<Annotation> batch) {
    if (batch.isEmpty) return;
    final current = state.analysis ?? const VideoAnalysis();
    final annotations = [...current.annotations, ...batch]..sort((a, b) => a.start.compareTo(b.start));
    state = VideoAnalysisState(
      analysis: VideoAnalysis(
        depth: current.depth,
        stages: current.stages,
        annotations: annotations,
        keywords: current.keywords,
      ),
      loaded: true,
    );
  }

  void replace(VideoAnalysis analysis) => state = VideoAnalysisState(analysis: analysis, loaded: true);
}
