import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'assist.dart';
import 'config.dart';
import 'emai_bindings.g.dart';
import 'errors.dart';
import 'events.dart';
import 'json.dart';
import 'library_loader.dart';
import 'models.dart';

/// A running index, query, analyze, search, generate or transcribe job.
///
/// [events] delivers progress and partial results as they happen; [result]
/// completes with the final value, or with an [EmaiException] on error or
/// cancellation (code `cancelled`).
class EmaiJob<R> {
  EmaiJob._(this.id, this.events, this.result, this._cancel);

  final int id;
  final Stream<EngineEvent> events;
  final Future<R> result;
  final void Function() _cancel;

  /// Request cancellation; the job ends with a [CancelledEvent].
  void cancel() => _cancel();
}

enum _JobKind { indexVideo, query, analyze, search, image, generate, transcribe }

class LogRecord {
  const LogRecord(this.level, this.message);

  /// 0 debug, 1 info, 2 warn, 3 error.
  final int level;
  final String message;

  @override
  String toString() => '[${const ['debug', 'info', 'warn', 'error'][level.clamp(0, 3)]}] $message';
}

/// Handle to a native engine instance. Create one per app; it is thread-safe.
class EmaiEngine {
  EmaiEngine._(this._bindings, this._handle, this._libraryPath);

  final EmaiBindings _bindings;
  final Pointer<emai_engine> _handle;
  final String _libraryPath;
  bool _disposed = false;

  static (EmaiBindings, String)? _cached;
  static final List<EmaiEngine> _live = [];

  /// The first engine created in this process that is still alive: the app's engine, which
  /// features outside the analysis pipeline (the assistant) share instead of loading the
  /// same models into a second one. Null before one is created.
  static EmaiEngine? get primary => _live.firstOrNull;

  static (EmaiBindings, String) _load() {
    final cached = _cached;
    if (cached != null) return cached;
    final (lib, path) = EmaiLibrary.open();
    final bindings = EmaiBindings(lib);
    final abi = bindings.emai_abi_version();
    if (abi != EMAI_ABI_VERSION) throw StateError('Unsupported emai ABI version $abi (expected $EMAI_ABI_VERSION)');
    return _cached = (bindings, path);
  }

  /// Versions of the core and its runtimes (onnxruntime, llama.cpp, ...).
  static JsonMap versionInfo() {
    final (b, _) = _load();
    return asMap(jsonDecode(_take(b, b.emai_version_info())));
  }

  /// Creates an engine. Throws [EmaiException] for an invalid configuration.
  static EmaiEngine create(EngineConfig config) {
    final (b, path) = _load();
    return using((arena) {
      final err = arena<Pointer<Char>>();
      err.value = nullptr;
      final handle = b.emai_engine_create(_cstr(jsonEncode(config.toJson()), arena), err);
      if (handle == nullptr) {
        final envelope = err.value == nullptr ? <String, dynamic>{} : asMap(jsonDecode(_take(b, err.value)));
        throw EmaiException.fromJson(asMap(envelope['error']));
      }
      final engine = EmaiEngine._(b, handle, path);
      _live.add(engine);
      return engine;
    });
  }

  // ---- log forwarding ---------------------------------------------------------------------
  static NativeCallable<emai_log_callbackFunction>? _logCallable;
  static final StreamController<LogRecord> _logs = StreamController<LogRecord>.broadcast();

  /// Core log messages at or above [minLevel] (0 debug .. 3 error).
  static Stream<LogRecord> logs({int minLevel = 1}) {
    final (b, _) = _load();
    if (_logCallable == null) {
      _logCallable = NativeCallable<emai_log_callbackFunction>.listener((
        int level,
        Pointer<Char> msg,
        Pointer<Void> _,
      ) {
        _logs.add(LogRecord(level, _take(b, msg)));
      });
      b.emai_set_log_callback(_logCallable!.nativeFunction, minLevel, nullptr);
    }
    return _logs.stream;
  }

  // ---- synchronous calls (run on a helper isolate to keep the UI responsive) ---------------
  Future<JsonMap> _call(String function, String arg) {
    _checkAlive();
    final address = _handle.address;
    final libraryPath = _libraryPath;
    return Isolate.run(() {
      final b = EmaiBindings(DynamicLibrary.open(libraryPath));
      final handle = Pointer<emai_engine>.fromAddress(address);
      final text = using((arena) {
        final a = _cstr(arg, arena);
        return _take(b, switch (function) {
          'probe' => b.emai_probe_video(handle, a),
          'thumbnail' => b.emai_extract_thumbnail(handle, a),
          'validate' => b.emai_validate_model(handle, a),
          'reconfigure' => b.emai_engine_reconfigure(handle, a),
          'analysis' => b.emai_get_analysis(handle, a),
          'media_key' => b.emai_media_key(handle, a),
          'forget' => b.emai_forget(handle, a),
          'trim' => b.emai_engine_trim(handle, int.parse(arg)),
          'memory' => b.emai_memory_info(handle),
          'assist' => b.emai_assist_info(handle),
          _ => b.emai_list_backends(handle),
        });
      });
      return text;
    }).then(_unwrap);
  }

  static JsonMap _unwrap(String text) {
    final envelope = asMap(jsonDecode(text));
    if (envelope['ok'] != true) throw EmaiException.fromJson(asMap(envelope['error']));
    return envelope;
  }

  Future<VideoInfo> probe(String videoPath) async =>
      VideoInfo.fromJson(asMap((await _call('probe', videoPath))['info']));

  /// Writes a JPEG poster frame to [output]. A negative [timeSec] picks 10% into the video.
  Future<ThumbnailResult> extractThumbnail(
    String videoPath,
    String output, {
    double timeSec = -1,
    int maxSide = 320,
  }) async => ThumbnailResult.fromJson(
    await _call(
      'thumbnail',
      jsonEncode({'video': videoPath, 'output': output, 'time_sec': timeSec, 'max_side': maxSide}),
    ),
  );

  Future<ModelValidationReport> validateModel(String modelDir) async =>
      ModelValidationReport.fromJson(asMap((await _call('validate', modelDir))['report']));

  Future<List<BackendInfo>> listBackends() async => asList(
    (await _call('backends', ''))['backends'],
  ).map((b) => BackendInfo.fromJson(asMap(b))).toList(growable: false);

  /// The stored analysis of a video, or null when it was never analyzed.
  Future<VideoAnalysis?> analysis(String videoPath, {String? key}) async {
    final a = (await _call('analysis', jsonEncode({'video': videoPath, 'key': ?key})))['analysis'];
    return a is Map ? VideoAnalysis.fromJson(asMap(a)) : null;
  }

  /// The cache key of a file (its content fingerprint). Requests that pass it as `key` do
  /// not read the file to identify it.
  Future<String> mediaKey(String path) async =>
      (await _call('media_key', jsonEncode({'video': path})))['key'] as String;

  /// Deletes everything cached for [key] (index, analysis, proxy); false when nothing was.
  Future<bool> forget(String key) async => (await _call('forget', jsonEncode({'key': key})))['removed'] == true;

  /// Give memory back now: 0 = free heap, 1 = also idle models' working buffers
  /// and caches, 2 = also unload idle models. Models in use are not touched.
  Future<TrimResult> trim([int level = 1]) async => TrimResult.fromJson(await _call('trim', '$level'));

  /// Resident memory, loaded models and their state (active / ready / light).
  Future<MemoryInfo> memoryInfo() async => MemoryInfo.fromJson(await _call('memory', ''));

  /// Pauses (or resumes) all work: running and queued jobs wait at their next safe point,
  /// between model runs, so no GPU work is in flight. Mobile apps pause when they leave
  /// the foreground. Jobs can still be cancelled while paused.
  void setPaused(bool paused) {
    _checkAlive();
    _bindings.emai_engine_set_paused(_handle, paused ? 1 : 0);
  }

  /// Which language and speech models the assistant can use (nothing is loaded to find out).
  Future<AssistInfo> assistInfo() async => AssistInfo.fromJson(await _call('assist', ''));

  /// Replace the configuration; running jobs keep their snapshot.
  Future<void> reconfigure(EngineConfig config) => _call('reconfigure', jsonEncode(config.toJson()));

  // ---- jobs -----------------------------------------------------------------------------------
  EmaiJob<IndexResult> index(IndexRequest request) =>
      _startJob(jsonEncode(request.toJson()), _JobKind.indexVideo, (j) => IndexResult.fromJson(j));

  EmaiJob<QueryResult> query(QueryRequest request) =>
      _startJob(jsonEncode(request.toJson()), _JobKind.query, (j) => QueryResult.fromJson(j));

  /// Extract the time-coded script of an indexed video; streams [AnnotationEvent]s.
  EmaiJob<AnalyzeResult> analyze(AnalyzeRequest request) =>
      _startJob(jsonEncode(request.toJson()), _JobKind.analyze, (j) => AnalyzeResult.fromJson(j));

  /// Search the whole library (descriptions, transcript, tags and visual matches).
  /// Tags, a full description, located objects and their masks for a still image.
  EmaiJob<ImageResult> analyzeImage(AnalyzeImageRequest request) =>
      _startJob(jsonEncode(request.toJson()), _JobKind.image, (j) => ImageResult.fromJson(j));

  EmaiJob<SearchResult> search(SearchRequest request) =>
      _startJob(jsonEncode(request.toJson()), _JobKind.search, (j) => SearchResult.fromJson(j));

  // ---- assistant ------------------------------------------------------------------------------
  /// Free-form generation with the local language model; streams [TextEvent]s. Fails with
  /// code `unsupported` when no language model is configured.
  EmaiJob<GenerateResult> generateJob(GenerateRequest request) =>
      _startJob(jsonEncode(request.toJson()), _JobKind.generate, (j) => GenerateResult.fromJson(j));

  /// The answer to [request] as it is written, piece by piece. Cancelling the subscription
  /// stops the generation; errors arrive as [EmaiException]s.
  Stream<String> generate(GenerateRequest request) {
    EmaiJob<GenerateResult>? job;
    late final StreamController<String> controller;
    controller = StreamController<String>(
      onListen: () {
        final j = job = generateJob(request);
        j.events.listen((e) {
          if (e is TextEvent) controller.add(e.text);
        });
        j.result.then(
          (_) => controller.close(),
          onError: (Object e, StackTrace s) {
            controller.addError(e, s);
            controller.close();
          },
        );
      },
      onCancel: () => job?.cancel(),
    );
    return controller.stream;
  }

  /// Speech to text with the local speech model, from [pcm] (16 kHz mono samples in -1..1) or
  /// the audio track of the file at [audioPath]. [language] is an ISO code or `auto`.
  EmaiJob<Transcript> transcribeJob({Float32List? pcm, String? audioPath, String language = 'auto'}) {
    if (pcm == null && audioPath == null) throw ArgumentError('pass pcm or audioPath');
    return _startJob(
      jsonEncode({'language': language, 'audio': ?audioPath}),
      _JobKind.transcribe,
      (j) => Transcript.fromJson(j),
      pcm: pcm,
    );
  }

  /// The segments of [transcribeJob].
  Future<List<TranscriptSegment>> transcribe({Float32List? pcm, String? audioPath, String language = 'auto'}) async =>
      (await transcribeJob(pcm: pcm, audioPath: audioPath, language: language).result).segments;

  EmaiJob<R> _startJob<R>(String requestJson, _JobKind kind, R Function(JsonMap) parse, {Float32List? pcm}) {
    _checkAlive();
    final controller = StreamController<EngineEvent>();
    final completer = Completer<R>();
    completer.future.ignore(); // errors still reach whoever awaits `result`
    late final NativeCallable<emai_event_callbackFunction> callable;
    callable = NativeCallable<emai_event_callbackFunction>.listener((int job, Pointer<Char> json, Pointer<Void> _) {
      final EngineEvent event;
      try {
        event = EngineEvent.parse(_take(_bindings, json));
      } catch (e) {
        controller.addError(e);
        return;
      }
      controller.add(event);
      if (event is TerminalEvent) {
        callable.close();
        unawaited(controller.close());
        switch (event) {
          case DoneEvent(:final result):
            completer.complete(parse(result));
          case ErrorEvent(:final code, :final message):
            completer.completeError(EmaiException(code, message));
          case CancelledEvent():
            completer.completeError(const EmaiException('cancelled', 'cancelled'));
        }
      }
    });
    final id = using((arena) {
      final req = _cstr(requestJson, arena);
      final cb = callable.nativeFunction;
      return switch (kind) {
        _JobKind.indexVideo => _bindings.emai_index_video(_handle, req, cb, nullptr),
        _JobKind.query => _bindings.emai_query(_handle, req, cb, nullptr),
        _JobKind.analyze => _bindings.emai_analyze_video(_handle, req, cb, nullptr),
        _JobKind.search => _bindings.emai_search(_handle, req, cb, nullptr),
        _JobKind.image => _bindings.emai_analyze_image(_handle, req, cb, nullptr),
        _JobKind.generate => _bindings.emai_generate(_handle, req, cb, nullptr),
        _JobKind.transcribe => _bindings.emai_transcribe(_handle, req, _samples(pcm, arena), pcm?.length ?? 0, cb, nullptr),
      };
    });
    return EmaiJob._(id, controller.stream, completer.future, () {
      if (!_disposed) _bindings.emai_job_cancel(_handle, id);
    });
  }

  /// Cancels running jobs and frees the engine.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _live.remove(this);
    final address = _handle.address;
    final libraryPath = _libraryPath;
    await Isolate.run(() {
      EmaiBindings(DynamicLibrary.open(libraryPath)).emai_engine_destroy(Pointer<emai_engine>.fromAddress(address));
    });
  }

  void _checkAlive() {
    if (_disposed) throw StateError('EmaiEngine has been disposed');
  }

  static Pointer<Char> _cstr(String s, Arena arena) => s.toNativeUtf8(allocator: arena).cast<Char>();

  // Native copy of the samples; the core copies them again before the call returns.
  static Pointer<Float> _samples(Float32List? pcm, Arena arena) {
    if (pcm == null || pcm.isEmpty) return nullptr;
    final p = arena<Float>(pcm.length);
    p.asTypedList(pcm.length).setAll(0, pcm);
    return p;
  }

  static String _take(EmaiBindings b, Pointer<Char> p) {
    if (p == nullptr) return '';
    try {
      return p.cast<Utf8>().toDartString();
    } finally {
      b.emai_string_free(p);
    }
  }
}
