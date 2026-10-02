import 'package:emai_engine/emai_engine.dart';

/// A running engine job (indexing, search or analysis).
abstract interface class AnalysisJob<R> {
  Stream<EngineEvent> get events;
  Future<R> get result;
  void cancel();
}

/// The app's view of the AI engine. The native implementation wraps the C++
/// core (package:emai_engine); a fake implementation drives tests and demos.
///
/// Value types (VideoInfo, SegmentResult, events ...) come from
/// package:emai_engine, which is plain Dart and acts as the shared kernel.
abstract interface class AnalysisEngine {
  /// False when the native library could not be loaded; see [unavailableReason].
  bool get isAvailable;
  String? get unavailableReason;

  /// Whether indexing needs an installed frame encoder (the fake engine does not).
  bool get requiresFrameEncoder;

  /// Every line the engine logs (jobs also receive their own lines as [LogEvent]s).
  Stream<LogRecord> get logs;

  Future<void> configure(EngineConfig config);
  Future<VideoInfo> probe(String videoPath);
  Future<ThumbnailResult> extractPoster(String videoPath, String outputPath);
  AnalysisJob<IndexResult> index(IndexRequest request);
  AnalysisJob<QueryResult> query(QueryRequest request);

  /// Extract the time-coded script of an indexed video (streams [AnnotationEvent]s).
  AnalysisJob<AnalyzeResult> analyze(AnalyzeRequest request);

  /// Tags, a full description, located objects and their masks for a still image.
  AnalysisJob<ImageResult> analyzeImage(AnalyzeImageRequest request);

  /// Search the whole library: descriptions, transcript, tags and visual matches.
  AnalysisJob<SearchResult> search(SearchRequest request);

  /// The stored script of a video, or null when it was never analyzed. With its [key]
  /// (see [mediaKey]) the file is not read.
  Future<VideoAnalysis?> analysis(String videoPath, {String? key});

  /// A file's cache key (content fingerprint). Requests that carry it as `key` do not
  /// read the file to find its results.
  Future<String> mediaKey(String path);

  /// Deletes everything cached for [key] (its file is gone); false when nothing was.
  Future<bool> forget(String key);
  Future<ModelValidationReport> validateModel(String modelDir);

  /// Give memory back now (0 = heap, 1 = idle models' buffers and caches,
  /// 2 = unload idle models). Running jobs are not affected.
  Future<TrimResult> trim([int level = 1]);

  /// Process memory and the state of loaded models.
  Future<MemoryInfo> memoryInfo();

  /// Pauses (or resumes) all jobs at their next safe point: mobile apps pause when they
  /// leave the foreground, where the GPU may not be used. Cancelling still works.
  void setPaused(bool paused);
  Map<String, Object?> versionInfo();

  /// H.264 encoders available for proxies (for the encoder setting).
  Future<List<String>> proxyEncoders();
  Future<void> dispose();
}
