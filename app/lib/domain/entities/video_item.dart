import 'package:emai_engine/emai_engine.dart' show AnalysisDepth, Thumbnail;

import '../../core/json.dart';

/// What a library item is.
enum MediaKind {
  video,
  image;

  static MediaKind parse(String? name) => name == 'image' ? image : video;
}

/// A video or still image in the user's library.
class VideoItem {
  const VideoItem({
    required this.id,
    required this.path,
    required this.name,
    required this.addedAt,
    this.kind = MediaKind.video,
    this.objectCount = 0,
    this.pendingAnalysis = false,
    this.analysisAttempts = 0,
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
    this.proxyPath,
    this.proxyHeight = 0,
    this.proxyBytes = 0,
    this.proxyStatus,
  });

  factory VideoItem.fromJson(JsonMap j) => VideoItem(
    id: j['id'] as String,
    path: j['path'] as String,
    name: j['name'] as String? ?? j['path'] as String,
    addedAt: DateTime.tryParse(j['added_at'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    kind: MediaKind.parse(j['kind'] as String?),
    objectCount: asIntOr(j['objects'], 0),
    pendingAnalysis: asBoolOr(j['pending'], false),
    analysisAttempts: asIntOr(j['attempts'], 0),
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
    proxyPath: asStringOrNull(j['proxy_path']),
    proxyHeight: asIntOr(j['proxy_height'], 0),
    proxyBytes: asIntOr(j['proxy_bytes'], 0),
    proxyStatus: asStringOrNull(j['proxy_status']),
  );

  final String id;
  final String path;
  final String name;
  final DateTime addedAt;
  final MediaKind kind;

  /// Located objects (images).
  final int objectCount;

  /// Imported and waiting for its automatic analysis (continued after a restart).
  final bool pendingAnalysis;

  /// Analyses started and not finished: the app was closed or stopped by the system
  /// (on phones, usually for memory) while it ran. Reset when one completes.
  final int analysisAttempts;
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

  /// Lightweight MP4 copy (preview and AI processing); null when there is none.
  final String? proxyPath;
  final int proxyHeight;
  final int proxyBytes;

  /// Last proxy outcome: built, cached, not_needed, disabled (null = not checked yet).
  final String? proxyStatus;

  bool get hasProxy => proxyPath != null && proxyPath!.isNotEmpty;
  bool get isImage => kind == MediaKind.image;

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
    int? objectCount,
    bool? pendingAnalysis,
    int? analysisAttempts,
    String? Function()? proxyPath,
    int? proxyHeight,
    int? proxyBytes,
    String? Function()? proxyStatus,
  }) => VideoItem(
    id: id,
    path: path,
    name: name,
    addedAt: addedAt,
    kind: kind,
    objectCount: objectCount ?? this.objectCount,
    pendingAnalysis: pendingAnalysis ?? this.pendingAnalysis,
    analysisAttempts: analysisAttempts ?? this.analysisAttempts,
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
    proxyPath: proxyPath != null ? proxyPath() : this.proxyPath,
    proxyHeight: proxyHeight ?? this.proxyHeight,
    proxyBytes: proxyBytes ?? this.proxyBytes,
    proxyStatus: proxyStatus != null ? proxyStatus() : this.proxyStatus,
  );

  JsonMap toJson() => {
    'id': id,
    'path': path,
    'name': name,
    'added_at': addedAt.toIso8601String(),
    if (kind == MediaKind.image) 'kind': 'image',
    if (objectCount > 0) 'objects': objectCount,
    if (pendingAnalysis) 'pending': true,
    if (analysisAttempts > 0) 'attempts': analysisAttempts,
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
    if (proxyPath != null) 'proxy_path': proxyPath,
    if (proxyPath != null) 'proxy_height': proxyHeight,
    if (proxyPath != null) 'proxy_bytes': proxyBytes,
    if (proxyStatus != null) 'proxy_status': proxyStatus,
  };
}

/// Where a video stands with respect to the active frame encoder.
enum IndexState { waitingForModel, notIndexed, queued, indexing, ready, outdated, failed }

/// Where a video stands with respect to its script (scene/speech/tag analysis).
enum AnalysisState { notAnalyzed, queued, analyzing, analyzed, failed }
