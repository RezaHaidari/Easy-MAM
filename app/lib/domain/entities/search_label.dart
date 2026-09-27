import 'package:emai_engine/emai_engine.dart' show SegmentResult, SegmentStatus;

import '../../core/json.dart';

enum SearchMode {
  /// Embedding stage only: instant, may include false positives.
  fast,

  /// Adds VLM verification of the candidates.
  accurate,
}

enum LabelStatus { searching, verifying, done, failed, cancelled }

/// Per-frame probabilities of one search, for the confidence curve.
class ScoreSeries {
  const ScoreSeries(this.times, this.values);
  final List<double> times;
  final List<double> values;
}

/// One search ("label") on a video with its result segments.
class SearchLabel {
  const SearchLabel({
    required this.id,
    required this.query,
    required this.colorIndex,
    required this.mode,
    required this.createdAt,
    this.status = LabelStatus.searching,
    this.error,
    this.segments = const [],
    this.feedback = const {},
    this.visible = true,
    this.progress,
    this.scores,
  });

  factory SearchLabel.fromJson(JsonMap j) => SearchLabel(
    id: j['id'] as String,
    query: j['query'] as String,
    colorIndex: asIntOr(j['color'], 0),
    mode: SearchMode.values.asNameMap()[j['mode']] ?? SearchMode.fast,
    createdAt: DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
    // Searches interrupted by closing the app are shown as cancelled.
    status: switch (LabelStatus.values.asNameMap()[j['status']]) {
      LabelStatus.done => LabelStatus.done,
      LabelStatus.failed => LabelStatus.failed,
      _ => LabelStatus.cancelled,
    },
    error: asStringOrNull(j['error']),
    segments: asJsonList(j['segments']).map((s) => SegmentResult.fromJson(asJsonMap(s))).toList(growable: false),
    feedback: asJsonMap(j['feedback']).map((k, v) => MapEntry(k, v == true)),
    visible: asBoolOr(j['visible'], true),
  );

  final String id;
  final String query;
  final int colorIndex;
  final SearchMode mode;
  final DateTime createdAt;
  final LabelStatus status;
  final String? error;
  final List<SegmentResult> segments;

  /// User feedback per segment id: true = correct, false = wrong.
  final Map<String, bool> feedback;
  final bool visible;

  /// 0..1 while running (not persisted).
  final double? progress;

  /// Confidence curve of the latest run (not persisted).
  final ScoreSeries? scores;

  bool get isRunning => status == LabelStatus.searching || status == LabelStatus.verifying;

  /// Segments worth showing: rejected ones are hidden unless asked for.
  List<SegmentResult> visibleSegments({bool includeRejected = false}) =>
      includeRejected ? segments : segments.where((s) => s.status != SegmentStatus.rejected).toList(growable: false);

  SearchLabel copyWith({
    LabelStatus? status,
    String? Function()? error,
    List<SegmentResult>? segments,
    Map<String, bool>? feedback,
    bool? visible,
    SearchMode? mode,
    double? Function()? progress,
    ScoreSeries? Function()? scores,
  }) => SearchLabel(
    id: id,
    query: query,
    colorIndex: colorIndex,
    mode: mode ?? this.mode,
    createdAt: createdAt,
    status: status ?? this.status,
    error: error != null ? error() : this.error,
    segments: segments ?? this.segments,
    feedback: feedback ?? this.feedback,
    visible: visible ?? this.visible,
    progress: progress != null ? progress() : this.progress,
    scores: scores != null ? scores() : this.scores,
  );

  JsonMap toJson() => {
    'id': id,
    'query': query,
    'color': colorIndex,
    'mode': mode.name,
    'created_at': createdAt.toIso8601String(),
    'status': status.name,
    if (error != null) 'error': error,
    'segments': segments.map((s) => s.toJson()).toList(),
    'feedback': feedback,
    'visible': visible,
  };
}
