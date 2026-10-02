import 'package:emai_engine/emai_engine.dart';

import '../../domain/services/analysis_engine.dart';

class _NativeJob<R> implements AnalysisJob<R> {
  _NativeJob(this._job);
  final EmaiJob<R> _job;
  @override
  Stream<EngineEvent> get events => _job.events;
  @override
  Future<R> get result => _job.result;
  @override
  void cancel() => _job.cancel();
}

/// [AnalysisEngine] backed by the C++ core through package:emai_engine.
class NativeAnalysisEngine implements AnalysisEngine {
  NativeAnalysisEngine._(this._engine, this.unavailableReason, this.logs);

  /// Never throws: if the native library is missing, the engine reports itself
  /// unavailable and the UI explains why.
  factory NativeAnalysisEngine.create(EngineConfig config) {
    try {
      final engine = EmaiEngine.create(config);
      // Installing the log callback also sets the core's level, so pass the configured one.
      final logs = EmaiEngine.logs(minLevel: _levels[config.logLevel] ?? 1);
      return NativeAnalysisEngine._(engine, null, logs);
    } catch (e) {
      return NativeAnalysisEngine._(null, e.toString(), const Stream.empty());
    }
  }

  static const _levels = {'debug': 0, 'info': 1, 'warn': 2, 'warning': 2, 'error': 3, 'off': 4};

  final EmaiEngine? _engine;
  @override
  final String? unavailableReason;
  @override
  final Stream<LogRecord> logs;

  EmaiEngine get _e {
    final e = _engine;
    if (e == null) throw EmaiException('unavailable', unavailableReason ?? 'engine unavailable');
    return e;
  }

  @override
  bool get isAvailable => _engine != null;

  @override
  bool get requiresFrameEncoder => true;

  @override
  Future<void> configure(EngineConfig config) async {
    if (_engine != null) await _engine.reconfigure(config);
  }

  @override
  Future<VideoInfo> probe(String videoPath) => _e.probe(videoPath);

  @override
  Future<ThumbnailResult> extractPoster(String videoPath, String outputPath) =>
      _e.extractThumbnail(videoPath, outputPath, maxSide: 480);

  @override
  AnalysisJob<IndexResult> index(IndexRequest request) => _NativeJob(_e.index(request));

  @override
  AnalysisJob<QueryResult> query(QueryRequest request) => _NativeJob(_e.query(request));

  @override
  AnalysisJob<AnalyzeResult> analyze(AnalyzeRequest request) => _NativeJob(_e.analyze(request));
  @override
  AnalysisJob<ImageResult> analyzeImage(AnalyzeImageRequest request) => _NativeJob(_e.analyzeImage(request));

  @override
  AnalysisJob<SearchResult> search(SearchRequest request) => _NativeJob(_e.search(request));

  @override
  Future<VideoAnalysis?> analysis(String videoPath, {String? key}) => _e.analysis(videoPath, key: key);

  @override
  Future<String> mediaKey(String path) => _e.mediaKey(path);

  @override
  Future<bool> forget(String key) async => _engine != null && await _engine.forget(key);

  @override
  Future<List<String>> proxyEncoders() async {
    if (_engine == null) return const [];
    return [
      for (final b in await _engine.listBackends())
        if (b.kind == 'proxy_encoder') b.id,
    ];
  }

  @override
  Future<TrimResult> trim([int level = 1]) async =>
      _engine == null ? const TrimResult(rssBefore: 0, rssAfter: 0) : _engine.trim(level);

  @override
  Future<MemoryInfo> memoryInfo() async => _engine == null ? const MemoryInfo(rssBytes: 0) : _engine.memoryInfo();

  @override
  void setPaused(bool paused) => _engine?.setPaused(paused);

  @override
  Future<ModelValidationReport> validateModel(String modelDir) => _e.validateModel(modelDir);

  @override
  Map<String, Object?> versionInfo() {
    if (_engine == null) return const {};
    try {
      return EmaiEngine.versionInfo();
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> dispose() async => _engine?.dispose();
}
