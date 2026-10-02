import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:path/path.dart' as p;

import '../../domain/entities/activity.dart';
import '../../domain/services/activity_recorder.dart';
import '../../domain/services/analysis_engine.dart';

/// Settings in effect for a process (see ActivityController.contextFor).
typedef ActivityContext = Map<String, String> Function(
  ActivityKind kind, {
  AnalysisDepth? depth,
  String? language,
  bool? verify,
});

/// Wraps an [AnalysisEngine] and records every job (steps, log lines,
/// warnings, outcome) for the Activity page. Events and results pass through unchanged.
class RecordingAnalysisEngine implements AnalysisEngine {
  RecordingAnalysisEngine(this._inner, {required this._recorder, required this._context, this.subjectOf});

  final AnalysisEngine _inner;
  final ActivityRecorder _recorder;
  final ActivityContext _context;

  /// The library item a file stands for (name, path), when it is a temporary copy (a
  /// Photos item written out, a converted photo): processes are recorded under the item.
  final (String, String)? Function(String path)? subjectOf;

  String _name(String path) => subjectOf?.call(path)?.$1 ?? p.basename(path);
  String _path(String path) => subjectOf?.call(path)?.$2 ?? path;

  /// First step of every job: it waits for its lane and loads models before reporting progress.
  static const startingStage = 'starting';

  @override
  bool get isAvailable => _inner.isAvailable;
  @override
  String? get unavailableReason => _inner.unavailableReason;
  @override
  bool get requiresFrameEncoder => _inner.requiresFrameEncoder;
  @override
  Stream<LogRecord> get logs => _inner.logs;

  @override
  Future<void> configure(EngineConfig config) => _inner.configure(config);
  @override
  Future<VideoInfo> probe(String videoPath) => _inner.probe(videoPath);
  @override
  Future<ThumbnailResult> extractPoster(String videoPath, String outputPath) =>
      _inner.extractPoster(videoPath, outputPath);
  @override
  Future<VideoAnalysis?> analysis(String videoPath, {String? key}) => _inner.analysis(videoPath, key: key);
  @override
  Future<String> mediaKey(String path) => _inner.mediaKey(path);
  @override
  Future<bool> forget(String key) => _inner.forget(key);
  @override
  Future<List<String>> proxyEncoders() => _inner.proxyEncoders();
  @override
  Future<TrimResult> trim([int level = 1]) => _inner.trim(level);
  @override
  Future<MemoryInfo> memoryInfo() => _inner.memoryInfo();

  @override
  void setPaused(bool paused) => _inner.setPaused(paused);
  @override
  Map<String, Object?> versionInfo() => _inner.versionInfo();
  @override
  Future<void> dispose() => _inner.dispose();

  AnalysisJob<R> _record<R>(
    AnalysisJob<R> Function() start,
    ActivityTracker tracker,
    String Function(R result) summarize,
  ) {
    tracker.progress(startingStage, 0);
    try {
      return _RecordedJob(start(), tracker, summarize);
    } catch (e) {
      tracker.fail(e is EmaiException ? e.code : 'internal', e is EmaiException ? e.message : '$e');
      rethrow;
    }
  }

  @override
  AnalysisJob<IndexResult> index(IndexRequest request) => _record(
    () => _inner.index(request),
    _recorder.start(
      ActivityKind.indexing,
      _name(request.video),
      subjectPath: _path(request.video),
      context: {
        ..._context(ActivityKind.indexing),
        if (request.force) 'Re-index': 'yes',
        if (request.rebuildProxy) 'Rebuild proxy': 'yes',
      },
    ),
    (r) => [
      '${r.frames} frames',
      '${r.shots} shots',
      if (r.cached) 'loaded from cache',
      if (r.proxyStatus == 'built') 'proxy created',
      if (r.decodedFromProxy) 'decoded from proxy',
      _seconds(r.elapsedSec),
    ].join(' · '),
  );

  @override
  AnalysisJob<QueryResult> query(QueryRequest request) => _record(
    () => _inner.query(request),
    _recorder.start(
      ActivityKind.query,
      '"${request.query}" in ${_name(request.video)}',
      subjectPath: _path(request.video),
      context: _context(ActivityKind.query, verify: request.verify),
    ),
    (r) => [
      '${r.segments.length} moments',
      if (r.verified) '${r.verifiedCount} verified, ${r.rejectedCount} rejected',
      _seconds(r.elapsedSec),
    ].join(' · '),
  );

  @override
  AnalysisJob<AnalyzeResult> analyze(AnalyzeRequest request) => _record(
    () => _inner.analyze(request),
    _recorder.start(
      ActivityKind.analyze,
      _name(request.video),
      subjectPath: _path(request.video),
      context: _context(ActivityKind.analyze, depth: request.depth, language: request.language ?? 'auto'),
    ),
    (r) {
      final counts = [for (final MapEntry(:key, :value) in r.counts.entries) '$value $key'];
      return [if (counts.isEmpty) 'nothing found' else ...counts, _seconds(r.elapsedSec)].join(' · ');
    },
  );

  @override
  AnalysisJob<ImageResult> analyzeImage(AnalyzeImageRequest request) => _record(
    () => _inner.analyzeImage(request),
    _recorder.start(
      ActivityKind.image,
      _name(request.image),
      subjectPath: _path(request.image),
      context: _context(ActivityKind.image, depth: request.depth),
    ),
    (r) {
      final objects = r.analysis.annotations.where((a) => a.kind == 'object').toList();
      final masked = objects.where((a) => a.region?.mask != null).length;
      return [
        '${r.info.width}×${r.info.height}',
        if (objects.isNotEmpty) '${objects.length} objects${masked > 0 ? ', $masked masks' : ''}',
        _seconds(r.elapsedSec),
      ].join(' · ');
    },
  );

  @override
  AnalysisJob<SearchResult> search(SearchRequest request) => _record(
    () => _inner.search(request),
    _recorder.start(ActivityKind.search, '"${request.query}"', context: _context(ActivityKind.search)),
    (r) => '${r.hits.length} results in ${r.videosSearched} videos · ${_seconds(r.elapsedSec)}',
  );

  @override
  Future<ModelValidationReport> validateModel(String modelDir) async {
    final tracker = _recorder.start(
      ActivityKind.validate,
      p.basename(modelDir),
      subjectPath: modelDir,
      context: _context(ActivityKind.validate),
    )..progress('validating', 0);
    try {
      final report = await _inner.validateModel(modelDir);
      for (final c in report.checks) {
        tracker.log(c.ok ? LogLevel.info : LogLevel.error, '${c.ok ? 'Passed' : 'Failed'}: ${c.name} — ${c.detail}');
      }
      final failed = report.checks.where((c) => !c.ok).length;
      if (report.ok) {
        tracker.succeed(summary: 'All ${report.checks.length} checks passed');
      } else {
        tracker.fail('validation', '$failed of ${report.checks.length} checks failed');
      }
      return report;
    } catch (e) {
      tracker.fail(e is EmaiException ? e.code : 'internal', e is EmaiException ? e.message : '$e');
      rethrow;
    }
  }

  static String _seconds(double s) => s < 60 ? '${s.toStringAsFixed(1)} s' : '${(s / 60).toStringAsFixed(1)} min';
}

class _RecordedJob<R> implements AnalysisJob<R> {
  _RecordedJob(this._inner, ActivityTracker tracker, String Function(R) summarize) {
    final out = StreamController<EngineEvent>();
    events = out.stream;
    // Streams deliver one event per microtask, so the result can settle before the last
    // events are seen: the record is closed only once the event stream has ended.
    final drained = Completer<void>();
    _inner.events.listen(
      (event) {
        _track(tracker, event);
        out.add(event);
      },
      onError: out.addError,
      onDone: () {
        drained.complete();
        unawaited(out.close());
      },
    );
    Future<void> afterEvents() => drained.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    _inner.result
        .then(
          (value) async {
            await afterEvents();
            tracker.succeed(summary: summarize(value));
          },
          onError: (Object e) async {
            await afterEvents();
            switch (e) {
              case EmaiException(isCancelled: true):
                tracker.cancelled();
              case EmaiException(:final code, :final message):
                tracker.fail(code, message);
              default:
                tracker.fail('internal', '$e');
            }
          },
        )
        .ignore();
  }

  final AnalysisJob<R> _inner;

  @override
  late final Stream<EngineEvent> events;

  @override
  Future<R> get result => _inner.result;

  @override
  void cancel() => _inner.cancel();

  static void _track(ActivityTracker t, EngineEvent event) {
    switch (event) {
      case ProgressEvent(:final stage, :final fraction, :final done, :final total, :final frames):
        final detail = done != null && total != null
            ? '$done / $total'
            : frames != null
            ? '$frames frames'
            : null;
        t.progress(stage, fraction, detail: detail);
      case LogEvent(:final level, :final message):
        t.log(LogLevel.of(level), message);
      case WarningEvent(:final message):
        t.warning(message);
      case SegmentsEvent(:final segments):
        t.log(LogLevel.info, '${segments.length} candidate moments found');
      case ErrorEvent(:final code, :final message):
        t.fail(code, message);
      case CancelledEvent():
        t.cancelled();
      default:
        break;
    }
  }
}
