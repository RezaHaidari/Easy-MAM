import 'dart:async';
import 'dart:math';

import 'package:emai_engine/emai_engine.dart';

import '../../domain/services/analysis_engine.dart';

class _FakeJob<R> implements AnalysisJob<R> {
  _FakeJob(this.events, this.result, this._cancel);
  @override
  final Stream<EngineEvent> events;
  @override
  final Future<R> result;
  final void Function() _cancel;
  @override
  void cancel() => _cancel();
}

/// Deterministic stand-in for the native engine. Used by widget tests and by
/// `flutter run --dart-define=EMAI_FAKE_ENGINE=true` to work on the UI without
/// models. Results are derived from a hash of the query, so they are stable.
class FakeAnalysisEngine implements AnalysisEngine {
  FakeAnalysisEngine({this.step = const Duration(milliseconds: 60), this.durationSec = 300});

  /// Delay between simulated progress events.
  final Duration step;
  final double durationSec;

  @override
  bool get isAvailable => true;
  @override
  String? get unavailableReason => null;
  @override
  bool get requiresFrameEncoder => false;

  final _logs = StreamController<LogRecord>.broadcast();
  @override
  Stream<LogRecord> get logs => _logs.stream;

  /// Logs like the core does: globally, and to the running job.
  void _log(void Function(EngineEvent) emit, int level, String message) {
    _logs.add(LogRecord(level, message));
    emit(LogEvent(level, message));
  }

  @override
  Future<void> configure(EngineConfig config) async {}

  @override
  Future<VideoInfo> probe(String videoPath) async =>
      VideoInfo(path: videoPath, durationSec: durationSec, fps: 25, width: 1920, height: 1080, videoCodec: 'h264');

  /// The videos posters were asked for.
  final posterRequests = <String>[];

  @override
  Future<ThumbnailResult> extractPoster(String videoPath, String outputPath) async {
    posterRequests.add(videoPath);
    // No image is written: the UI shows its placeholder poster.
    return ThumbnailResult('', 0, 0, 0, await probe(videoPath));
  }

  _FakeJob<R> _run<R>(Future<R> Function(void Function(EngineEvent) emit, bool Function() cancelled) body) {
    final controller = StreamController<EngineEvent>();
    var cancelled = false;
    final result = body(controller.add, () => cancelled)
        .then(
          (value) {
            controller.add(const DoneEvent({}));
            return value;
          },
          onError: (Object e) {
            controller.add(e is EmaiException && e.isCancelled ? const CancelledEvent() : ErrorEvent('internal', '$e'));
            throw e;
          },
        )
        // close() only completes once the stream is drained; callers may never listen to events.
        .whenComplete(() => unawaited(controller.close()));
    result.ignore();
    return _FakeJob(controller.stream, result, () => cancelled = true);
  }

  Future<void> _tick(bool Function() cancelled) async {
    await Future<void>.delayed(step);
    if (cancelled()) throw const EmaiException('cancelled', 'cancelled');
  }

  /// Index requests received (tests check proxy rebuilds).
  final indexRequests = <IndexRequest>[];

  @override
  Future<List<String>> proxyEncoders() async => const ['libx264', 'h264_videotoolbox', 'mpeg4'];

  @override
  AnalysisJob<IndexResult> index(IndexRequest request) => _run((emit, cancelled) async {
    _log(emit, 1, 'loaded image_encoder.onnx with ONNX Runtime provider \'cpu\'');
    indexRequests.add(request);
    for (var i = 0; i <= 4; i++) {
      await _tick(cancelled);
      emit(ProgressEvent(stage: 'proxy', fraction: i / 4));
    }
    for (var i = 0; i <= 10; i++) {
      await _tick(cancelled);
      emit(ProgressEvent(stage: 'indexing', fraction: i / 10, frames: (durationSec * i / 10).round()));
    }
    return IndexResult(
      proxy: ProxyFile(path: '${request.video}.proxy.mp4', width: 854, height: 480, fps: 30, bytes: 12000000),
      proxyStatus: request.rebuildProxy ? 'built' : 'cached',
      decodedFromProxy: true,
      fingerprint: 'fake',
      cacheDir: '',
      info: await probe(request.video),
      encoder: 'fake',
      frames: durationSec.round(),
      shots: 12,
      thumbnails: const [],
      cached: false,
      elapsedSec: 0.5,
    );
  });

  @override
  AnalysisJob<QueryResult> query(QueryRequest request) => _run((emit, cancelled) async {
    emit(const ProgressEvent(stage: 'scoring', fraction: 0));
    await _tick(cancelled);
    final rnd = Random(request.query.toLowerCase().hashCode);
    final times = [for (var t = 0.0; t < durationSec; t += 1) t];
    final segments = <SegmentResult>[];
    final count = 1 + rnd.nextInt(4);
    for (var i = 0; i < count; i++) {
      final start = (rnd.nextDouble() * (durationSec - 30)).roundToDouble();
      final len = 4 + rnd.nextInt(25).toDouble();
      segments.add(
        SegmentResult(id: 'seg-${i + 1}', start: start, end: start + len, confidence: 0.55 + rnd.nextDouble() * 0.4),
      );
    }
    segments.sort((a, b) => a.start.compareTo(b.start));
    final probs = [
      for (final t in times)
        segments.any((s) => t >= s.start && t < s.end) ? 0.7 + rnd.nextDouble() * 0.3 : rnd.nextDouble() * 0.3,
    ];
    emit(ScoresEvent(times, probs, probs));
    emit(SegmentsEvent('candidates', segments));
    final verify = request.verify ?? false;
    final out = [...segments];
    if (verify) {
      for (var i = 0; i < out.length; i++) {
        emit(ProgressEvent(stage: 'verifying', fraction: i / out.length, done: i, total: out.length));
        await _tick(cancelled);
        await _tick(cancelled);
        final s = out[i];
        final ok = rnd.nextDouble() > 0.25;
        out[i] = SegmentResult(
          id: s.id,
          start: s.start,
          end: s.end,
          confidence: s.confidence,
          status: ok ? SegmentStatus.verified : SegmentStatus.rejected,
          caption: ok ? 'Someone is ${request.query.toLowerCase()} in this shot.' : 'No ${request.query} visible.',
          verifierConfidence: 0.6 + rnd.nextDouble() * 0.4,
        );
        emit(SegmentUpdatedEvent(out[i]));
      }
    }
    return QueryResult(
      query: request.query,
      prompts: [request.query],
      durationSec: durationSec,
      fps: 1,
      encoder: 'fake',
      verified: verify,
      segments: out,
      candidates: out.length,
      verifiedCount: out.where((s) => s.status == SegmentStatus.verified).length,
      rejectedCount: out.where((s) => s.status == SegmentStatus.rejected).length,
      elapsedSec: 0.2,
    );
  });

  // ---- "describe everything" ---------------------------------------------------------------
  final _analyses = <String, VideoAnalysis>{};

  static const _scenes = <SceneDetails>[
    SceneDetails(
      summary: 'A brown horse gallops across an open field at sunset.',
      setting: 'field',
      actions: ['horse running'],
      animals: ['brown horse'],
      tags: ['horse', 'sunset', 'nature'],
    ),
    SceneDetails(
      summary: 'Manchester United and Liverpool players compete for the ball; the scoreboard shows 2-1.',
      setting: 'stadium',
      actions: ['players running', 'kicking a ball'],
      people: ['players in red jerseys', 'referee in black'],
      objects: ['soccer ball', 'scoreboard'],
      text: ['MUN 2-1 LIV'],
      sport: 'soccer',
      teams: ['Manchester United', 'Liverpool'],
      score: '2-1',
      tags: ['football', 'match'],
    ),
    SceneDetails(
      summary: 'A woman in a blue jacket speaks to the camera in a newsroom.',
      setting: 'newsroom',
      actions: ['woman talking'],
      people: ['woman in a blue jacket, about 30, brown hair'],
      objects: ['microphone', 'desk'],
      tags: ['interview', 'news'],
    ),
    SceneDetails(
      summary: 'A teenager rides a skateboard down a concrete ramp.',
      setting: 'skate park',
      actions: ['skateboarding', 'jumping'],
      people: ['teenager in a grey hoodie'],
      objects: ['skateboard', 'ramp'],
      tags: ['skateboarding', 'sport'],
    ),
    SceneDetails(
      summary: 'Two men drink beer at a crowded bar.',
      setting: 'bar',
      actions: ['drinking beer', 'laughing'],
      people: ['two men in their forties'],
      objects: ['beer glasses', 'bottles'],
      safety: ['alcohol'],
      tags: ['bar', 'nightlife'],
    ),
    SceneDetails(
      summary: 'Two tennis players rally on a clay court.',
      setting: 'tennis court',
      actions: ['playing tennis', 'serving'],
      people: ['player in white', 'player in yellow'],
      objects: ['tennis racket', 'net'],
      sport: 'tennis',
      tags: ['tennis', 'match'],
    ),
    SceneDetails(
      summary: 'Two wrestlers grapple on a mat in a gym.',
      setting: 'gym',
      actions: ['wrestling'],
      people: ['two wrestlers in singlets'],
      sport: 'wrestling',
      safety: ['revealing_clothing'],
      tags: ['wrestling', 'combat sport'],
    ),
  ];

  static const _lines = [
    'Welcome back to the program.',
    'What a goal! That puts them ahead two to one.',
    'We will be right back after the break.',
    'He lands the trick on his first try.',
  ];

  static List<String> _keywords(SceneDetails d) => {
    for (final s in [...d.actions, ...d.people, ...d.animals, ...d.objects, ...d.teams, ...d.tags, ...d.text])
      s.toLowerCase(),
    if (d.sport.isNotEmpty) d.sport,
    if (d.setting.isNotEmpty) d.setting,
    if (d.score.isNotEmpty) d.score,
    for (final s in d.safety) s.replaceAll('_', ' '),
  }.toList();

  @override
  AnalysisJob<AnalyzeResult> analyze(AnalyzeRequest request) => _run((emit, cancelled) async {
    final window = switch (request.depth) {
      AnalysisDepth.quick => 30.0,
      AnalysisDepth.standard => 15.0,
      AnalysisDepth.deep => 6.0,
    };
    final rnd = Random(request.video.hashCode);
    emit(const ProgressEvent(stage: 'tags', fraction: 0));
    _log(emit, 1, 'analysis stage tags: 7 annotations');
    emit(const ProgressEvent(stage: 'loading_transcriber', fraction: 0));
    _log(emit, 2, 'analysis: speech transcript skipped: no transcriber model is configured');
    emit(const WarningEvent('speech transcript skipped: no transcriber model is configured'));
    emit(const ProgressEvent(stage: 'loading_describer', fraction: 0));
    final annotations = <Annotation>[];
    void add(Annotation a) {
      annotations.add(a);
      emit(AnnotationEvent(a));
    }

    var n = 0;
    for (var t = 0.0; t < durationSec; t += window, n++) {
      await _tick(cancelled);
      emit(ProgressEvent(stage: 'scenes', fraction: t / durationSec));
      final end = min(durationSec, t + window);
      final d = _scenes[(n ~/ max(1, (20 / window).round())) % _scenes.length];
      add(
        Annotation(
          id: 'scenes-$n',
          kind: 'scene',
          source: 'scenes',
          start: t,
          end: end,
          text: d.summary,
          category: d.sport,
          keywords: _keywords(d),
          scene: d,
        ),
      );
      for (final flag in d.safety) {
        add(
          Annotation(
            id: 'safety-$n-$flag',
            kind: 'safety',
            source: 'scenes',
            start: t,
            end: end,
            text: flag.replaceAll('_', ' '),
            label: flag,
            category: 'safety',
            keywords: [flag.replaceAll('_', ' ')],
          ),
        );
      }
      if (rnd.nextDouble() < 0.5) {
        add(
          Annotation(
            id: 'speech-$n',
            kind: 'speech',
            source: 'speech',
            start: t + 1,
            end: min(end, t + 5),
            text: _lines[n % _lines.length],
          ),
        );
      }
      for (final tag in d.tags.take(1)) {
        add(
          Annotation(
            id: 'tags-$n',
            kind: 'tag',
            source: 'tags',
            start: t,
            end: end,
            confidence: 0.7 + rnd.nextDouble() * 0.3,
            text: tag,
            label: tag,
            category: 'activity',
            keywords: [tag],
          ),
        );
      }
    }
    final counts = <String, int>{};
    final keywords = <String, KeywordCount>{};
    for (final a in annotations) {
      counts[a.kind] = (counts[a.kind] ?? 0) + 1;
      for (final k in a.keywords) {
        final c = keywords[k];
        keywords[k] = KeywordCount(k, (c?.count ?? 0) + 1, c?.first ?? a.start);
      }
    }
    final analysis = VideoAnalysis(
      depth: request.depth.name,
      stages: const ['tags', 'speech', 'scenes'],
      annotations: annotations..sort((a, b) => a.start.compareTo(b.start)),
      keywords: keywords.values.toList()..sort((a, b) => b.count.compareTo(a.count)),
    );
    _analyses[request.key ?? await mediaKey(request.video)] = analysis;
    return AnalyzeResult(
      analysis: analysis,
      stages: analysis.stages,
      counts: counts,
      elapsedSec: 0.3,
      fingerprint: request.key ?? await mediaKey(request.video),
    );
  });

  @override
  Future<VideoAnalysis?> analysis(String videoPath, {String? key}) async => _analyses[key ?? await mediaKey(videoPath)];

  @override
  Future<String> mediaKey(String path) async => _keyOf(path);

  static String _keyOf(String path) => 'fk-${path.hashCode.toUnsigned(32).toRadixString(16)}';

  /// Keys passed to [forget].
  final forgotten = <String>[];

  @override
  Future<bool> forget(String key) async {
    forgotten.add(key);
    return _analyses.remove(key) != null;
  }

  /// Image analysis requests received (tests check the queue wiring).
  final imageRequests = <AnalyzeImageRequest>[];

  /// A mask covering [left, top, right, bottom] (0..1) of a width x height grid, as run lengths.
  static ObjectMask boxMask(int width, int height, double left, double top, double right, double bottom) {
    final bits = List<int>.filled(width * height, 0);
    for (var y = (top * height).floor(); y < (bottom * height).ceil() && y < height; y++) {
      for (var x = (left * width).floor(); x < (right * width).ceil() && x < width; x++) {
        bits[y * width + x] = 1;
      }
    }
    final rle = <int>[];
    var current = 0, run = 0;
    for (final b in bits) {
      if (b != current) {
        rle.add(run);
        run = 0;
        current = b;
      }
      run++;
    }
    rle.add(run);
    return ObjectMask(width: width, height: height, rle: rle, score: 0.95);
  }

  @override
  AnalysisJob<ImageResult> analyzeImage(AnalyzeImageRequest request) => _run((emit, cancelled) async {
    imageRequests.add(request);
    for (final stage in ['decoding', 'embedding', 'describing', 'masking']) {
      emit(ProgressEvent(stage: stage, fraction: 0));
      await _tick(cancelled);
    }
    _log(emit, 1, 'describe image: 718 prompt tokens (0 reused, 1 frames) in 2.6 s; 103 tokens in 4.9 s');
    const scene = SceneDetails(
      summary: 'A man in a beige jacket holds a bag of chips in a sunlit living room.',
      setting: 'living room',
      actions: ['man holding a chip bag'],
      people: ['man in a beige jacket'],
      objects: ["Lay's chip bag", 'orange armchair'],
      text: ["Lay's"],
      tags: ['snack', 'living room', 'advertisement'],
    );
    final objects = request.depth == AnalysisDepth.quick
        ? const <(String, List<String>, double, double, double, double)>[]
        : const [
            ('man in beige jacket', ['man', 'person'], 0.55, 0.0, 1.0, 1.0),
            ("Lay's chip bag", ['chips', 'snack', "lay's"], 0.17, 0.06, 0.49, 0.68),
            ('orange armchair', ['armchair', 'furniture'], 0.0, 0.11, 0.41, 0.94),
          ];
    final annotations = <Annotation>[
      Annotation(
        id: 'describe-1',
        kind: 'scene',
        source: 'describe',
        start: 0,
        end: 0,
        text: scene.summary,
        keywords: ['man', 'chip bag', 'living room', 'snack'],
        scene: scene,
      ),
      for (final (i, o) in objects.indexed)
        Annotation(
          id: 'objects-${i + 2}',
          kind: 'object',
          source: 'objects',
          start: 0,
          end: 0,
          confidence: 0.95,
          text: o.$1,
          label: o.$1,
          category: 'object',
          keywords: [o.$1.toLowerCase(), ...o.$2],
          region: ObjectRegion(
            left: o.$3,
            top: o.$4,
            right: o.$5,
            bottom: o.$6,
            mask: boxMask(64, 36, o.$3, o.$4, o.$5, o.$6),
          ),
        ),
    ];
    for (final a in annotations) {
      emit(AnnotationEvent(a));
    }
    final analysis = VideoAnalysis(
      depth: request.depth.name,
      stages: const ['embed', 'describe', 'masks'],
      annotations: annotations,
    );
    _analyses[request.key ?? await mediaKey(request.image)] = analysis;
    final info = await probe(request.image);
    return ImageResult(
      fingerprint: request.key ?? await mediaKey(request.image),
      image: request.image,
      info: VideoInfo(
        path: request.image,
        durationSec: 0,
        fps: 0,
        width: info.width,
        height: info.height,
        isImage: true,
      ),
      analysis: analysis,
      stages: analysis.stages,
      counts: {'scene': 1, 'object': objects.length},
      elapsedSec: 0.3,
    );
  });

  @override
  AnalysisJob<SearchResult> search(SearchRequest request) => _run((emit, cancelled) async {
    await _tick(cancelled);
    final words = request.query.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.length > 1).toList();
    final hits = <SearchHit>[];
    // (No frame embeddings here: only the text is matched.)
    final entries = !request.lexical
        ? const <(String, String, VideoAnalysis)>[]
        : request.videos == null || request.all
        ? [for (final e in _analyses.entries) (e.key, e.key, e.value)]
        : [
            for (final v in request.videos!)
              if (request.keys[v] ?? _keyOf(v) case final k when _analyses.containsKey(k)) (v, k, _analyses[k]!),
          ];
    for (final (video, key, analysis) in entries) {
      for (final a in analysis.annotations) {
        if (request.kinds != null && !request.kinds!.contains(a.kind)) continue;
        final text = '${a.text} ${a.keywords.join(' ')}'.toLowerCase();
        final matched = words.where(text.contains).length;
        if (words.isEmpty || matched == 0) continue;
        final score = matched / words.length * (0.6 + 0.4 * a.confidence);
        hits.add(
          SearchHit(
            video: video,
            key: key,
            lexical: score,
            start: a.start,
            end: a.end,
            score: score,
            title: a.text,
            sources: [a.kind],
            matches: [SearchMatch(kind: a.kind, text: a.text, start: a.start, end: a.end, score: score)],
          ),
        );
      }
    }
    hits.sort((a, b) => b.score.compareTo(a.score));
    return SearchResult(
      query: request.query,
      hits: hits.take(request.limit).toList(),
      videosSearched: _analyses.length,
    );
  });

  /// Trim calls received (tests check the lifecycle wiring).
  /// Pause states requested, in order.
  final pauses = <bool>[];

  @override
  void setPaused(bool paused) => pauses.add(paused);

  final trims = <int>[];

  @override
  Future<TrimResult> trim([int level = 1]) async {
    trims.add(level);
    return const TrimResult(rssBefore: 300000000, rssAfter: 200000000);
  }

  @override
  Future<MemoryInfo> memoryInfo() async => const MemoryInfo(
    rssBytes: 200000000,
    physicalBytes: 16000000000,
    budgetBytes: 9600000000,
    models: [LoadedModel(role: 'frame_encoder', id: 'fake', bytes: 400000000, state: 'ready', idleSec: 12)],
  );

  @override
  Future<ModelValidationReport> validateModel(String modelDir) async =>
      const ModelValidationReport(true, [ValidationCheck('manifest', true, 'fake engine')]);

  @override
  Map<String, Object?> versionInfo() => const {'emai': 'fake', 'onnxruntime': '-', 'llama_cpp': '-'};

  @override
  Future<void> dispose() async => _logs.close();
}
