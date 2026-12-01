// LocalAi on the app's own engine (package:emai_engine): the configured vision-language model
// (Qwen3.5, Qwen3-VL) answers prompts, summarizes and translates; Whisper transcribes.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../domain/entities/model_descriptor.dart';
import '../features/models/models_controller.dart';
import '../features/settings/settings_controller.dart';
import 'local_ai.dart';

/// The app's on-device AI: [UnavailableLocalAi] on Android and when the native engine could
/// not be loaded (`unavailable`) or On-device AI is off in Settings (`downloadable`), otherwise
/// [EngineLocalAi] on the app's engine (models it has not got report `downloadable`, or
/// `downloading` while one is being fetched).
final localAiProvider = Provider<LocalAi>((ref) {
  if (Platform.isAndroid) return const UnavailableLocalAi('On-device AI is not available on Android yet');
  final backend = ref.watch(engineBackendProvider);
  if (!backend.isAvailable) {
    return UnavailableLocalAi(backend.unavailableReason ?? 'The on-device AI engine could not be loaded');
  }
  if (!ref.watch(settingsProvider.select((s) => s.localAiOn))) {
    return const UnavailableLocalAi('Turn on On-device AI in Settings', LocalAiAvailability.downloadable);
  }
  return EngineLocalAi(
    () => switch (EmaiEngine.primary) {
      final engine? => EmaiLocalModels(engine),
      null => null,
    },
    downloading: (role) {
      final models = ref.read(modelsProvider);
      return models.downloads.keys.any((id) => models.catalog.any((m) => m.id == id && m.role == role));
    },
  );
});

/// What [EngineLocalAi] needs from the engine (a fake in tests).
abstract interface class LocalModels {
  Future<AssistInfo> assistInfo();

  /// The answer, piece by piece; cancelling the subscription stops the model.
  Stream<String> generate(GenerateRequest request);

  Future<Transcript> transcribe({Float32List? pcm, String? audioPath, String language, Future<void>? abort});
}

/// [LocalModels] on a native engine.
class EmaiLocalModels implements LocalModels {
  EmaiLocalModels(this.engine);
  final EmaiEngine engine;

  @override
  Future<AssistInfo> assistInfo() => engine.assistInfo();

  @override
  Stream<String> generate(GenerateRequest request) => engine.generate(request);

  @override
  Future<Transcript> transcribe({
    Float32List? pcm,
    String? audioPath,
    String language = 'auto',
    Future<void>? abort,
  }) {
    final job = engine.transcribeJob(pcm: pcm, audioPath: audioPath, language: language);
    job.events.listen(null);
    abort?.then((_) => job.cancel());
    return job.result;
  }
}

class EngineLocalAi implements LocalAi {
  EngineLocalAi(this._models, {this.downloading});

  final LocalModels? Function() _models;

  /// Whether a model for the role is being downloaded (reported as `downloading`).
  final bool Function(ModelRole role)? downloading;

  /// Answers by request, oldest first (a map literal keeps insertion order).
  final _cache = <String, String>{};

  /// Input read at once; longer text is summarized in parts, then the parts' summaries.
  static const summaryChunk = 12000;
  static const maxSummaryInput = 60000;
  static const translateChunk = 1200;

  // ---- availability --------------------------------------------------------------------------
  @override
  Future<LocalAiAvailability> availability(LocalAiCapability capability) async {
    final models = _models();
    if (models == null) return LocalAiAvailability.unavailable;
    final AssistInfo info;
    try {
      info = await models.assistInfo();
    } on EmaiException {
      return LocalAiAvailability.unavailable;
    }
    final speech = capability == LocalAiCapability.transcribe;
    if (speech ? info.canTranscribe : info.canGenerate) return LocalAiAvailability.available;
    final fetching = downloading?.call(speech ? ModelRole.transcriber : ModelRole.verifier) ?? false;
    return fetching ? LocalAiAvailability.downloading : LocalAiAvailability.downloadable;
  }

  Future<LocalModels> _ready(LocalAiCapability capability) async {
    final state = await availability(capability);
    final models = _models();
    if (state == LocalAiAvailability.available && models != null) return models;
    final what = capability == LocalAiCapability.transcribe ? 'speech model' : 'language model';
    throw LocalAiException(
      state == LocalAiAvailability.unavailable ? 'unavailable' : 'not_installed',
      switch (state) {
        LocalAiAvailability.downloading => 'The $what is still downloading',
        LocalAiAvailability.downloadable => 'Install a $what in Settings → Models',
        _ => 'On-device AI is not available',
      },
      availability: state,
    );
  }

  static LocalAiException _wrap(Object e) => switch (e) {
    LocalAiException() => e,
    EmaiException(:final code, :final message) => LocalAiException(
      code,
      message,
      availability: code == 'unsupported' ? LocalAiAvailability.downloadable : null,
    ),
    _ => LocalAiException('internal', e.toString()),
  };

  // ---- prompt --------------------------------------------------------------------------------
  @override
  Stream<String> prompt(
    String input, {
    String? system,
    List<PromptMessage> history = const [],
    Map<String, Object?>? schema,
    String? imagePath,
    double? temperature,
    int? maxTokens,
  }) async* {
    final models = await _ready(LocalAiCapability.prompt);
    yield* models
        .generate(
          GenerateRequest(
            prompt: input,
            system: system,
            history: [
              for (final m in history) m.role == 'assistant' ? ChatTurn.assistant(m.content) : ChatTurn.user(m.content),
            ],
            schema: schema,
            image: imagePath,
            temperature: temperature,
            maxTokens: maxTokens,
          ),
        )
        .transform(StreamTransformer.fromHandlers(handleError: (e, s, sink) => sink.addError(_wrap(e), s)));
  }

  /// The whole answer to [request] (trimmed). [onPartial] gets the answer so far.
  Future<String> _complete(
    LocalModels models,
    GenerateRequest request, {
    Future<void>? abort,
    void Function(String text)? onPartial,
  }) {
    final done = Completer<String>();
    final text = StringBuffer();
    final sub = models
        .generate(request)
        .listen(
          (piece) {
            text.write(piece);
            onPartial?.call(text.toString().trim());
          },
          onError: (Object e, StackTrace s) {
            if (!done.isCompleted) done.completeError(_wrap(e), s);
          },
          onDone: () {
            if (!done.isCompleted) done.complete(text.toString().trim());
          },
          cancelOnError: true,
        );
    abort?.then((_) {
      if (done.isCompleted) return;
      sub.cancel();
      done.completeError(const LocalAiException('cancelled', 'cancelled'));
    });
    return done.future;
  }

  Future<String> _cached(String key, Future<String> Function() make) async {
    final hit = _cache.remove(key);
    if (hit != null) return _cache[key] = hit; // most recent last
    final value = await make();
    _cache[key] = value;
    while (_cache.length > 256) {
      _cache.remove(_cache.keys.first);
    }
    return value;
  }

  // ---- summarize -----------------------------------------------------------------------------
  @override
  Future<String> summarize(
    String text, {
    SummaryType type = SummaryType.tldr,
    SummaryLength length = SummaryLength.medium,
    String? context,
    String? outputLanguage,
    void Function(String text)? onPartial,
    Future<void>? abort,
  }) async {
    var input = text.trim();
    if (input.length > maxSummaryInput) input = input.substring(0, maxSummaryInput);
    if (input.isEmpty) return '';
    final to = outputLanguage == null ? null : LocalAiPrompts.baseLanguage(outputLanguage);
    final key = jsonEncode(['sum', input, type.id, length.name, context, to]);
    final hit = _cache[key];
    if (hit != null) {
      onPartial?.call(hit);
      return hit;
    }
    final models = await _ready(LocalAiCapability.summarize);
    return _cached(key, () async {
      GenerateRequest ask(String body, SummaryType t, SummaryLength l, String? lang) => GenerateRequest(
        system: LocalAiPrompts.summarizeSystem(type: t, length: l, context: context, outputLanguage: lang),
        prompt: body,
        temperature: 0.3,
        maxTokens: t == SummaryType.headline ? 48 : const [120, 260, 420][l.index],
      );
      var body = input;
      if (input.length > summaryChunk) {
        // Too long for one pass: summarize the parts, then summarize those summaries.
        final parts = LocalAiPrompts.chunkParts(LocalAiPrompts.sentences(input), summaryChunk, joiner: ' ');
        final notes = <String>[];
        for (final part in parts.take(12)) {
          notes.add(await _complete(models, ask(part, SummaryType.tldr, SummaryLength.medium, null), abort: abort));
        }
        body = notes.join('\n');
        if (body.length > summaryChunk) body = body.substring(0, summaryChunk);
      }
      final out = await _complete(models, ask(body, type, length, to), abort: abort, onPartial: onPartial);
      onPartial?.call(out);
      return out;
    });
  }

  // ---- translate -----------------------------------------------------------------------------
  @override
  Future<String> translate(String text, {required String from, required String to, Future<void>? abort}) async {
    final source = text.trim();
    if (source.isEmpty || LocalAiPrompts.sameLanguage(from, to)) return text;
    final f = LocalAiPrompts.baseLanguage(from);
    final t = LocalAiPrompts.baseLanguage(to);
    final key = jsonEncode(['tr', source, f, t]);
    if (_cache[key] case final hit?) return hit;
    final models = await _ready(LocalAiCapability.translate);
    return _cached(key, () async {
      Future<String> one(String part) => _complete(
        models,
        GenerateRequest(
          system: LocalAiPrompts.translateSystem(f, t),
          prompt: part,
          temperature: 0,
          repeatPenalty: 1,
          maxTokens: (part.length * 2).clamp(64, 4096),
        ),
        abort: abort,
      );
      if (source.length <= translateChunk) return one(source);
      final parts = LocalAiPrompts.chunkParts(LocalAiPrompts.sentences(source), translateChunk, joiner: ' ');
      final out = <String>[];
      for (final part in parts) {
        out.add(await one(part));
      }
      return out.join(source.contains('\n') ? '\n' : ' ');
    });
  }

  // ---- detect --------------------------------------------------------------------------------
  /// Scripts used by one language only: no model needed.
  static final _scripts = <String, RegExp>{
    'ja': RegExp(r'[\p{Script=Hiragana}\p{Script=Katakana}]', unicode: true),
    'ko': RegExp(r'\p{Script=Hangul}', unicode: true),
    'el': RegExp(r'\p{Script=Greek}', unicode: true),
    'he': RegExp(r'\p{Script=Hebrew}', unicode: true),
    'th': RegExp(r'\p{Script=Thai}', unicode: true),
    'hy': RegExp(r'\p{Script=Armenian}', unicode: true),
    'ka': RegExp(r'\p{Script=Georgian}', unicode: true),
  };

  /// The language of [text] when its script alone says it (most letters in one such script).
  static DetectedLanguage? languageByScript(String text) {
    final letters = LocalAiPrompts.letterCount(text);
    if (letters == 0) return null;
    for (final MapEntry(:key, :value) in _scripts.entries) {
      if (value.allMatches(text).length / letters > 0.5) return DetectedLanguage(key, 0.95);
    }
    return null;
  }

  /// The language model gives no probability: its answer counts as 0.8 for text of 60 letters
  /// or more, 0.6 below (the web discards detections under 0.75 for short text).
  @override
  Future<DetectedLanguage?> detectLanguage(String text, {Future<void>? abort}) async {
    var sample = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (sample.length > 1500) sample = sample.substring(0, 1500);
    final letters = LocalAiPrompts.letterCount(sample);
    if (letters < 12) return null;
    if (languageByScript(sample) case final byScript?) return byScript;
    final key = jsonEncode(['detect', sample]);
    final cached = _cache[key];
    final String code;
    if (cached != null) {
      code = cached;
    } else {
      final models = await _ready(LocalAiCapability.prompt);
      code = await _cached(key, () async {
        final reply = await _complete(
          models,
          GenerateRequest(
            system: LocalAiPrompts.detectSystem,
            prompt: sample,
            schema: LocalAiPrompts.detectSchema,
            temperature: 0,
            maxTokens: 24,
          ),
          abort: abort,
        );
        try {
          final value = (jsonDecode(reply) as Map)['language'];
          return value is String ? LocalAiPrompts.baseLanguage(value) : '';
        } on FormatException {
          return '';
        }
      });
    }
    if (!RegExp(r'^[a-z]{2,3}$').hasMatch(code)) return null;
    return DetectedLanguage(code, letters >= 60 ? 0.8 : 0.6);
  }

  // ---- transcribe ----------------------------------------------------------------------------
  @override
  Future<Transcript> transcribe(Float32List pcm, {String language = 'auto', Future<void>? abort}) async {
    final models = await _ready(LocalAiCapability.transcribe);
    try {
      return await models.transcribe(pcm: pcm, language: _speechLanguage(language), abort: abort);
    } catch (e) {
      throw _wrap(e);
    }
  }

  @override
  Future<Transcript> transcribeFile(String path, {String language = 'auto', Future<void>? abort}) async {
    final models = await _ready(LocalAiCapability.transcribe);
    try {
      return await models.transcribe(audioPath: path, language: _speechLanguage(language), abort: abort);
    } catch (e) {
      throw _wrap(e);
    }
  }

  static String _speechLanguage(String tag) => tag.isEmpty || tag == 'auto' ? 'auto' : LocalAiPrompts.baseLanguage(tag);
}
