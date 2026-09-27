import 'package:emai_engine/emai_engine.dart' show AnalysisDepth, Thumbnail;

import '../../core/json.dart';

/// A video in the user's library.
class VideoItem {
  const VideoItem({
    required this.id,
    required this.path,
    required this.name,
    required this.addedAt,
    this.durationSec = 0,
    this.width = 0,
    this.height = 0,
    this.posterPath,
    this.indexedWith,
    this.frames = 0,
    this.shots = 0,
    this.cuts = const [],
    this.thumbnails = const [],
    this.lastError,
    this.depth,
    this.analyzedDepth,
    this.annotationCount = 0,
  });

  factory VideoItem.fromJson(JsonMap j) => VideoItem(
    id: j['id'] as String,
    path: j['path'] as String,
    name: j['name'] as String? ?? j['path'] as String,
    addedAt: DateTime.tryParse(j['added_at'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    durationSec: asDoubleOr(j['duration_sec'], 0),
    width: asIntOr(j['width'], 0),
    height: asIntOr(j['height'], 0),
    posterPath: asStringOrNull(j['poster']),
    indexedWith: asStringOrNull(j['indexed_with']),
    frames: asIntOr(j['frames'], 0),
    shots: asIntOr(j['shots'], 0),
    cuts: asJsonList(j['cuts']).whereType<num>().map((n) => n.toDouble()).toList(growable: false),
    thumbnails: asJsonList(j['thumbnails']).map((t) => Thumbnail.fromJson(asJsonMap(t))).toList(growable: false),
    lastError: asStringOrNull(j['last_error']),
    depth: j['depth'] is String ? AnalysisDepth.parse(j['depth'] as String) : null,
    analyzedDepth: j['analyzed_depth'] is String ? AnalysisDepth.parse(j['analyzed_depth'] as String) : null,
    annotationCount: asIntOr(j['annotations'], 0),
  );

  final String id;
  final String path;
  final String name;
  final DateTime addedAt;
  final double durationSec;
  final int width;
  final int height;
  final String? posterPath;

  /// Frame encoder id the current index was built with (null = not indexed).
  final String? indexedWith;
  final int frames;
  final int shots;

  /// Shot cut times (seconds), drawn on the timeline.
  final List<double> cuts;
  final List<Thumbnail> thumbnails;
  final String? lastError;

  /// Analysis depth chosen for this video (null = the settings default).
  final AnalysisDepth? depth;

  /// Depth of the last completed analysis (null = never analyzed).
  final AnalysisDepth? analyzedDepth;
  final int annotationCount;

  double get aspectRatio => (width > 0 && height > 0) ? width / height : 16 / 9;

  VideoItem copyWith({
    double? durationSec,
    int? width,
    int? height,
    String? posterPath,
    String? Function()? indexedWith,
    int? frames,
    int? shots,
    List<double>? cuts,
    List<Thumbnail>? thumbnails,
    String? Function()? lastError,
    AnalysisDepth? Function()? depth,
    AnalysisDepth? Function()? analyzedDepth,
    int? annotationCount,
  }) => VideoItem(
    id: id,
    path: path,
    name: name,
    addedAt: addedAt,
    durationSec: durationSec ?? this.durationSec,
    width: width ?? this.width,
    height: height ?? this.height,
    posterPath: posterPath ?? this.posterPath,
    indexedWith: indexedWith != null ? indexedWith() : this.indexedWith,
    frames: frames ?? this.frames,
    shots: shots ?? this.shots,
    cuts: cuts ?? this.cuts,
    thumbnails: thumbnails ?? this.thumbnails,
    lastError: lastError != null ? lastError() : this.lastError,
    depth: depth != null ? depth() : this.depth,
    analyzedDepth: analyzedDepth != null ? analyzedDepth() : this.analyzedDepth,
    annotationCount: annotationCount ?? this.annotationCount,
  );

  JsonMap toJson() => {
    'id': id,
    'path': path,
    'name': name,
    'added_at': addedAt.toIso8601String(),
    'duration_sec': durationSec,
    'width': width,
    'height': height,
    if (posterPath != null) 'poster': posterPath,
    if (indexedWith != null) 'indexed_with': indexedWith,
    'frames': frames,
    'shots': shots,
    'cuts': cuts,
    'thumbnails': thumbnails.map((t) => t.toJson()).toList(),
    if (lastError != null) 'last_error': lastError,
    if (depth != null) 'depth': depth!.name,
    if (analyzedDepth != null) 'analyzed_depth': analyzedDepth!.name,
    'annotations': annotationCount,
  };
}

/// Where a video stands with respect to the active frame encoder.
enum IndexState { waitingForModel, notIndexed, queued, indexing, ready, outdated, failed }

/// Where a video stands with respect to its script (scene/speech/tag analysis).
enum AnalysisState { notAnalyzed, queued, analyzing, analyzed, failed }
