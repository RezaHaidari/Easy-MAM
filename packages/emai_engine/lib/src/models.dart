import 'dart:typed_data';

import 'json.dart';

/// Metadata of a video file.
class VideoInfo {
  const VideoInfo({
    required this.path,
    required this.durationSec,
    required this.fps,
    required this.width,
    required this.height,
    this.container = '',
    this.videoCodec = '',
    this.frameCount = 0,
    this.hasAudio = false,
    this.isImage = false,
  });

  factory VideoInfo.fromJson(JsonMap j) => VideoInfo(
    path: asString(j['path']),
    durationSec: asDouble(j['duration_sec']),
    fps: asDouble(j['fps']),
    width: asInt(j['width']),
    height: asInt(j['height']),
    container: asString(j['container']),
    videoCodec: asString(j['video_codec']),
    frameCount: asInt(j['frame_count']),
    hasAudio: asBool(j['has_audio']),
    isImage: asBool(j['is_image']),
  );

  final String path;
  final double durationSec;
  final double fps;
  final int width;
  final int height;
  final String container;
  final String videoCodec;
  final int frameCount;
  final bool hasAudio;

  /// A still image (analysed with `analyzeImage`).
  final bool isImage;

  JsonMap toJson() => {
    'path': path,
    'duration_sec': durationSec,
    'fps': fps,
    'width': width,
    'height': height,
    'container': container,
    'video_codec': videoCodec,
    'frame_count': frameCount,
    'has_audio': hasAudio,
    if (isImage) 'is_image': true,
  };
}

class Thumbnail {
  const Thumbnail(this.timeSec, this.path);
  factory Thumbnail.fromJson(JsonMap j) => Thumbnail(asDouble(j['time_sec']), asString(j['path']));
  final double timeSec;
  final String path;
  JsonMap toJson() => {'time_sec': timeSec, 'path': path};
}

/// Result of an indexing job.
class IndexResult {
  const IndexResult({
    required this.fingerprint,
    required this.cacheDir,
    required this.info,
    required this.encoder,
    required this.frames,
    required this.shots,
    required this.thumbnails,
    required this.cached,
    required this.elapsedSec,
    this.cuts = const [],
    this.proxy,
    this.proxyStatus = 'disabled',
    this.decodedFromProxy = false,
  });

  factory IndexResult.fromJson(JsonMap j) => IndexResult(
    fingerprint: asString(j['fingerprint']),
    cacheDir: asString(j['cache_dir']),
    info: VideoInfo.fromJson(asMap(j['info'])),
    encoder: asString(j['encoder']),
    frames: asInt(j['frames']),
    shots: asInt(j['shots']),
    thumbnails: asList(j['thumbnails']).map((t) => Thumbnail.fromJson(asMap(t))).toList(growable: false),
    cached: asBool(j['cached']),
    elapsedSec: asDouble(j['elapsed_sec']),
    cuts: asDoubles(j['cuts']),
    proxy: j['proxy'] is Map ? ProxyFile.fromJson(asMap(j['proxy'])) : null,
    proxyStatus: asString(j['proxy_status'], 'disabled'),
    decodedFromProxy: j['decoded_from'] == 'proxy',
  );

  final String fingerprint;
  final String cacheDir;
  final VideoInfo info;
  final String encoder;
  final int frames;
  final int shots;

  /// Shot cut times in seconds.
  final List<double> cuts;
  final List<Thumbnail> thumbnails;
  final bool cached;
  final double elapsedSec;

  /// The lightweight copy of the video, or null when there is none.
  final ProxyFile? proxy;

  /// `built`, `cached`, `not_needed` (the original is already light) or `disabled`.
  final String proxyStatus;

  /// Whether the AI pipeline decoded the proxy instead of the original.
  final bool decodedFromProxy;
}

/// A lightweight MP4 copy of a video (for preview and fast AI processing).
class ProxyFile {
  const ProxyFile({
    required this.path,
    required this.width,
    required this.height,
    this.fps = 0,
    this.bytes = 0,
    this.encoder = '',
    this.hasAudio = false,
  });

  factory ProxyFile.fromJson(JsonMap j) => ProxyFile(
    path: asString(j['path']),
    width: asInt(j['width']),
    height: asInt(j['height']),
    fps: asDouble(j['fps']),
    bytes: asInt(j['bytes']),
    encoder: asString(j['encoder']),
    hasAudio: asBool(j['has_audio']),
  );

  final String path;
  final int width;
  final int height;
  final double fps;
  final int bytes;
  final String encoder;
  final bool hasAudio;

  JsonMap toJson() => {
    'path': path,
    'width': width,
    'height': height,
    'fps': fps,
    'bytes': bytes,
    'encoder': encoder,
    'has_audio': hasAudio,
  };
}

enum SegmentStatus {
  /// Found by the embedding stage, not (yet) checked by the verifier.
  candidate,

  /// Confirmed by the verifier.
  verified,

  /// Rejected by the verifier.
  rejected;

  static SegmentStatus parse(String s) =>
      SegmentStatus.values.firstWhere((v) => v.name == s, orElse: () => SegmentStatus.candidate);
}

/// A time range where the searched concept appears.
class SegmentResult {
  const SegmentResult({
    required this.id,
    required this.start,
    required this.end,
    required this.confidence,
    this.peak = 0,
    this.status = SegmentStatus.candidate,
    this.caption,
    this.verifierConfidence,
    this.refined = false,
  });

  factory SegmentResult.fromJson(JsonMap j) => SegmentResult(
    id: asString(j['id']),
    start: asDouble(j['start']),
    end: asDouble(j['end']),
    confidence: asDouble(j['confidence']),
    peak: asDouble(j['peak']),
    status: SegmentStatus.parse(asString(j['status'], 'candidate')),
    caption: j['caption'] as String?,
    verifierConfidence: j['verifier_confidence'] is num ? asDouble(j['verifier_confidence']) : null,
    refined: asBool(j['refined']),
  );

  final String id;
  final double start;
  final double end;
  final double confidence;
  final double peak;
  final SegmentStatus status;
  final String? caption;
  final double? verifierConfidence;
  final bool refined;

  double get duration => end - start;

  /// Best available confidence (verifier when present, else embedding stage).
  double get displayConfidence => verifierConfidence ?? confidence;

  JsonMap toJson() => {
    'id': id,
    'start': start,
    'end': end,
    'confidence': confidence,
    'peak': peak,
    'status': status.name,
    if (caption != null) 'caption': caption,
    if (verifierConfidence != null) 'verifier_confidence': verifierConfidence,
    'refined': refined,
  };
}

/// Result of a search job.
class QueryResult {
  const QueryResult({
    required this.query,
    required this.prompts,
    required this.durationSec,
    required this.fps,
    required this.encoder,
    required this.verified,
    required this.segments,
    required this.candidates,
    required this.verifiedCount,
    required this.rejectedCount,
    required this.elapsedSec,
  });

  factory QueryResult.fromJson(JsonMap j) {
    final stats = asMap(j['stats']);
    return QueryResult(
      query: asString(j['query']),
      prompts: asList(j['prompts']).whereType<String>().toList(growable: false),
      durationSec: asDouble(j['duration']),
      fps: asDouble(j['fps']),
      encoder: asString(j['encoder']),
      verified: asBool(j['verified']),
      segments: asList(j['segments']).map((s) => SegmentResult.fromJson(asMap(s))).toList(growable: false),
      candidates: asInt(stats['candidates']),
      verifiedCount: asInt(stats['verified']),
      rejectedCount: asInt(stats['rejected']),
      elapsedSec: asDouble(j['elapsed_sec']),
    );
  }

  final String query;
  final List<String> prompts;
  final double durationSec;
  final double fps;
  final String encoder;
  final bool verified;
  final List<SegmentResult> segments;
  final int candidates;
  final int verifiedCount;
  final int rejectedCount;
  final double elapsedSec;
}

class ValidationCheck {
  const ValidationCheck(this.name, this.ok, this.detail);
  factory ValidationCheck.fromJson(JsonMap j) =>
      ValidationCheck(asString(j['name']), asBool(j['ok']), asString(j['detail']));
  final String name;
  final bool ok;
  final String detail;
}

class ModelValidationReport {
  const ModelValidationReport(this.ok, this.checks);
  factory ModelValidationReport.fromJson(JsonMap j) => ModelValidationReport(
    asBool(j['ok']),
    asList(j['checks']).map((c) => ValidationCheck.fromJson(asMap(c))).toList(growable: false),
  );
  final bool ok;
  final List<ValidationCheck> checks;
}

class BackendInfo {
  const BackendInfo(this.kind, this.id, this.description);
  factory BackendInfo.fromJson(JsonMap j) =>
      BackendInfo(asString(j['kind']), asString(j['id']), asString(j['description']));
  final String kind;
  final String id;
  final String description;
}

class ThumbnailResult {
  const ThumbnailResult(this.path, this.width, this.height, this.timeSec, this.info);
  factory ThumbnailResult.fromJson(JsonMap j) => ThumbnailResult(
    asString(j['path']),
    asInt(j['width']),
    asInt(j['height']),
    asDouble(j['time_sec']),
    VideoInfo.fromJson(asMap(j['info'])),
  );
  final String path;
  final int width;
  final int height;
  final double timeSec;
  final VideoInfo info;
}

/// One piece of extracted knowledge about a time range: a scene description,
/// a transcribed utterance, a vocabulary tag or a content-safety flag.
class Annotation {
  const Annotation({
    required this.id,
    required this.kind,
    required this.start,
    required this.end,
    this.source = '',
    this.confidence = 1,
    this.text = '',
    this.label = '',
    this.category = '',
    this.keywords = const [],
    this.scene,
    this.region,
  });

  factory Annotation.fromJson(JsonMap j) => Annotation(
    id: asString(j['id']),
    kind: asString(j['kind']),
    source: asString(j['source']),
    start: asDouble(j['start']),
    end: asDouble(j['end']),
    confidence: asDouble(j['confidence'], 1),
    text: asString(j['text']),
    label: asString(j['label']),
    category: asString(j['category']),
    keywords: asStrings(j['keywords']),
    scene: j['data'] is Map && asString(j['kind']) != 'object' ? SceneDetails.fromJson(asMap(j['data'])) : null,
    region: asString(j['kind']) == 'object' && j['data'] is Map ? ObjectRegion.fromJson(asMap(j['data'])) : null,
  );

  final String id;

  /// Where an `object` annotation is in its image (box and mask), else null.
  final ObjectRegion? region;

  /// `scene`, `speech`, `tag`, `safety`, or `object` (images).
  final String kind;

  /// Stage that produced it: `tags`, `speech` or `scenes`.
  final String source;
  final double start;
  final double end;
  final double confidence;
  final String text;
  final String label;
  final String category;
  final List<String> keywords;

  /// Structured fields for `scene` annotations.
  final SceneDetails? scene;

  JsonMap toJson() => {
    'id': id,
    'kind': kind,
    'source': source,
    'start': start,
    'end': end,
    'confidence': confidence,
    'text': text,
    if (label.isNotEmpty) 'label': label,
    if (category.isNotEmpty) 'category': category,
    'keywords': keywords,
    if (scene != null) 'data': scene!.toJson(),
  };
}

/// What a vision-language model saw in one segment.
class SceneDetails {
  const SceneDetails({
    this.summary = '',
    this.setting = '',
    this.actions = const [],
    this.people = const [],
    this.animals = const [],
    this.objects = const [],
    this.text = const [],
    this.sport = '',
    this.teams = const [],
    this.score = '',
    this.safety = const [],
    this.tags = const [],
  });

  factory SceneDetails.fromJson(JsonMap j) => SceneDetails(
    summary: asString(j['summary']),
    setting: asString(j['setting']),
    actions: asStrings(j['actions']),
    people: asStrings(j['people']),
    animals: asStrings(j['animals']),
    objects: asStrings(j['objects']),
    text: asStrings(j['text']),
    sport: asString(j['sport']),
    teams: asStrings(j['teams']),
    score: asString(j['score']),
    safety: asStrings(j['safety']),
    tags: asStrings(j['tags']),
  );

  final String summary;
  final String setting;
  final List<String> actions;
  final List<String> people;
  final List<String> animals;
  final List<String> objects;

  /// Readable on-screen text (captions, scoreboards, jerseys).
  final List<String> text;
  final String sport;
  final List<String> teams;
  final String score;
  final List<String> safety;
  final List<String> tags;

  JsonMap toJson() => {
    'summary': summary,
    'setting': setting,
    'actions': actions,
    'people': people,
    'animals': animals,
    'objects': objects,
    'text': text,
    'sport': sport,
    'teams': teams,
    'score': score,
    'safety': safety,
    'tags': tags,
  };
}

class KeywordCount {
  const KeywordCount(this.keyword, this.count, this.first);
  factory KeywordCount.fromJson(JsonMap j) =>
      KeywordCount(asString(j['keyword']), asInt(j['count']), asDouble(j['first']));
  final String keyword;
  final int count;

  /// First occurrence in seconds.
  final double first;
  JsonMap toJson() => {'keyword': keyword, 'count': count, 'first': first};
}

/// Everything extracted from one video.
class VideoAnalysis {
  const VideoAnalysis({this.depth = '', this.stages = const [], this.annotations = const [], this.keywords = const []});

  factory VideoAnalysis.fromJson(JsonMap j) => VideoAnalysis(
    depth: asString(j['depth']),
    stages: asStrings(j['stages']),
    annotations: asList(j['annotations']).map((a) => Annotation.fromJson(asMap(a))).toList(growable: false),
    keywords: asList(j['keywords']).map((k) => KeywordCount.fromJson(asMap(k))).toList(growable: false),
  );

  final String depth;
  final List<String> stages;

  /// Sorted by start time.
  final List<Annotation> annotations;

  /// Most frequent first.
  final List<KeywordCount> keywords;

  JsonMap toJson() => {
    'depth': depth,
    'stages': stages,
    'annotations': [for (final a in annotations) a.toJson()],
    'keywords': [for (final k in keywords) k.toJson()],
  };
}

/// Where an object is in an image: a box and, when a segmenter ran, its exact mask.
class ObjectRegion {
  const ObjectRegion({required this.left, required this.top, required this.right, required this.bottom, this.mask});
  factory ObjectRegion.fromJson(JsonMap j) {
    final b = asList(j['box']).map((v) => asDouble(v)).toList();
    return ObjectRegion(
      left: b.isNotEmpty ? b[0] : 0,
      top: b.length > 1 ? b[1] : 0,
      right: b.length > 2 ? b[2] : 0,
      bottom: b.length > 3 ? b[3] : 0,
      mask: j['mask'] is Map ? ObjectMask.fromJson(asMap(j['mask'])) : null,
    );
  }

  /// Box edges in 0..1 of the image width and height.
  final double left, top, right, bottom;
  final ObjectMask? mask;

  double get width => right - left;
  double get height => bottom - top;
}

/// A binary mask as run lengths over the row-major pixels, starting with a run of 0s.
/// Stored smaller than the image (same aspect ratio): scale it to draw.
class ObjectMask {
  const ObjectMask({required this.width, required this.height, required this.rle, this.score = 0});
  factory ObjectMask.fromJson(JsonMap j) => ObjectMask(
    width: asInt(j['width']),
    height: asInt(j['height']),
    rle: asList(j['rle']).map((v) => asInt(v)).toList(growable: false),
    score: asDouble(j['score']),
  );
  final int width;
  final int height;
  final List<int> rle;

  /// Predicted mask quality (0..1).
  final double score;

  /// One byte per pixel: 1 inside the object, 0 outside.
  Uint8List decode() {
    final out = Uint8List(width * height);
    var pos = 0;
    var on = false;
    for (final run in rle) {
      final end = (pos + run).clamp(0, out.length);
      if (on) out.fillRange(pos, end, 1);
      pos = end;
      on = !on;
    }
    return out;
  }

  /// Fraction of the pixels inside the object.
  double get coverage {
    var inside = 0;
    for (var i = 1; i < rle.length; i += 2) {
      inside += rle[i];
    }
    return width * height == 0 ? 0 : inside / (width * height);
  }
}

/// The result of [EmaiEngine.analyzeImage].
class ImageResult {
  const ImageResult({
    required this.image,
    required this.info,
    required this.analysis,
    required this.stages,
    required this.counts,
    required this.elapsedSec,
    this.fingerprint = '',
  });
  factory ImageResult.fromJson(JsonMap j) => ImageResult(
    image: asString(j['image']),
    fingerprint: asString(j['fingerprint']),
    info: VideoInfo.fromJson(asMap(j['info'])),
    analysis: VideoAnalysis.fromJson(asMap(j['analysis'])),
    stages: asStrings(j['stages']),
    counts: asMap(j['counts']).map((k, v) => MapEntry(k, asInt(v))),
    elapsedSec: asDouble(j['elapsed_sec']),
  );
  final String image;

  /// The image's cache key (see [EmaiEngine.mediaKey]).
  final String fingerprint;

  /// Upright size of the image.
  final VideoInfo info;
  final VideoAnalysis analysis;
  final List<String> stages;
  final Map<String, int> counts;
  final double elapsedSec;
}

class AnalyzeResult {
  const AnalyzeResult({
    required this.analysis,
    required this.stages,
    required this.counts,
    required this.elapsedSec,
    this.fingerprint = '',
  });
  factory AnalyzeResult.fromJson(JsonMap j) => AnalyzeResult(
    fingerprint: asString(j['fingerprint']),
    analysis: VideoAnalysis.fromJson(asMap(j['analysis'])),
    stages: asStrings(j['stages']),
    counts: asMap(j['counts']).map((k, v) => MapEntry(k, asInt(v))),
    elapsedSec: asDouble(j['elapsed_sec']),
  );
  final VideoAnalysis analysis;

  /// The video's cache key (see [EmaiEngine.mediaKey]).
  final String fingerprint;

  /// Stages that ran (a stage without a configured model is skipped with a warning).
  final List<String> stages;
  final Map<String, int> counts;
  final double elapsedSec;
}

class SearchMatch {
  const SearchMatch({
    required this.kind,
    required this.text,
    required this.start,
    required this.end,
    this.score = 0,
    this.annotation = '',
  });
  factory SearchMatch.fromJson(JsonMap j) => SearchMatch(
    kind: asString(j['kind']),
    text: asString(j['text']),
    annotation: asString(j['annotation']),
    start: asDouble(j['start']),
    end: asDouble(j['end']),
    score: asDouble(j['score']),
  );
  final String kind;
  final String text;
  final double start;
  final double end;
  final double score;

  /// The annotation that matched (an image object's id opens with that object selected).
  final String annotation;
}

/// A moment in a video (or an image) that matches a search.
class SearchHit {
  const SearchHit({
    required this.video,
    required this.start,
    required this.end,
    required this.score,
    this.key = '',
    this.title = '',
    this.sources = const [],
    this.matches = const [],
    this.isImage = false,
    this.lexical = 0,
    this.visual = 0,
  });

  factory SearchHit.fromJson(JsonMap j) => SearchHit(
    video: asString(j['video']),
    key: asString(j['key']),
    lexical: asDouble(j['lexical']),
    visual: asDouble(j['visual']),
    isImage: asString(j['media']) == 'image',
    start: asDouble(j['start']),
    end: asDouble(j['end']),
    score: asDouble(j['score']),
    title: asString(j['title']),
    sources: asStrings(j['sources']),
    matches: asList(j['matches']).map((m) => SearchMatch.fromJson(asMap(m))).toList(growable: false),
  );

  final String video;

  /// The engine's cache key of the file.
  final String key;

  /// The text and the visual evidence (0..1) behind [score].
  final double lexical;
  final double visual;

  /// The hit is a still image (start and end are 0).
  final bool isImage;
  final double start;
  final double end;
  final double score;
  final String title;

  /// Evidence kinds: `scene`, `speech`, `tag`, `safety`, `visual`.
  final List<String> sources;
  final List<SearchMatch> matches;
}

class SearchResult {
  const SearchResult({required this.query, required this.hits, this.videosSearched = 0, this.elapsedSec = 0});
  factory SearchResult.fromJson(JsonMap j) => SearchResult(
    query: asString(j['query']),
    hits: asList(j['hits']).map((h) => SearchHit.fromJson(asMap(h))).toList(growable: false),
    videosSearched: asInt(j['videos_searched']),
    elapsedSec: asDouble(j['elapsed_sec']),
  );
  final String query;
  final List<SearchHit> hits;
  final int videosSearched;
  final double elapsedSec;
}

class TrimResult {
  const TrimResult({required this.rssBefore, required this.rssAfter, this.released = const []});
  factory TrimResult.fromJson(JsonMap j) => TrimResult(
    rssBefore: asInt(j['rss_before']),
    rssAfter: asInt(j['rss_after']),
    released: asStrings(j['released']),
  );
  final int rssBefore;
  final int rssAfter;
  final List<String> released;
}

class LoadedModel {
  const LoadedModel({required this.role, required this.id, required this.bytes, required this.state, this.idleSec = 0});
  factory LoadedModel.fromJson(JsonMap j) => LoadedModel(
    role: asString(j['role']),
    id: asString(j['id']),
    bytes: asInt(j['bytes']),
    state: asString(j['state']),
    idleSec: asInt(j['idle_sec']),
  );
  final String role;
  final String id;
  final int bytes;

  /// `active` (a job is using it), `ready` (loaded, idle) or `light` (buffers released).
  final String state;
  final int idleSec;
}

class MemoryInfo {
  const MemoryInfo({
    required this.rssBytes,
    this.peakRssBytes = 0,
    this.physicalBytes = 0,
    this.gpuBytes = 0,
    this.budgetBytes,
    this.deviceBytes = 0,
    this.availableBytes,
    this.paused = false,
    this.models = const [],
  });
  factory MemoryInfo.fromJson(JsonMap j) => MemoryInfo(
    rssBytes: asInt(j['rss_bytes']),
    peakRssBytes: asInt(j['peak_rss_bytes']),
    gpuBytes: asInt(j['gpu_bytes']),
    physicalBytes: asInt(j['physical_bytes']),
    budgetBytes: j['budget_bytes'] is num ? asInt(j['budget_bytes']) : null,
    deviceBytes: asInt(j['device_bytes']),
    availableBytes: j['available_bytes'] is num ? asInt(j['available_bytes']) : null,
    paused: j['paused'] == true,
    models: asList(j['models']).map((m) => LoadedModel.fromJson(asMap(m))).toList(growable: false),
  );

  /// Resident memory of the whole process (engine and UI).
  final int rssBytes;

  /// Highest resident memory since the app started.
  final int peakRssBytes;

  /// Memory this process may use: the installed memory on desktops, the per-app
  /// limit on iOS (which depends on the device and the app's entitlements).
  final int physicalBytes;

  /// Installed memory of the device.
  final int deviceBytes;

  /// More memory the system allows right now (iOS); null where there is no per-app limit.
  final int? availableBytes;

  /// The engine is paused (see [EmaiEngine.setPaused]).
  final bool paused;

  /// Memory the GPU may use for models (0 without a GPU).
  final int gpuBytes;
  final int? budgetBytes;
  final List<LoadedModel> models;
}
