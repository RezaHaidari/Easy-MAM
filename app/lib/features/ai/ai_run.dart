// What the app asks of the on-device models: detect, translate, summarize, and short
// structured answers to a prompt; and what they are asked about one clip (a description,
// title ideas, tags). The web's lib/ai/sessions.ts, run.ts and clip.ts on [LocalAi].

import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import '../../platform/local_ai.dart';
import 'logic/cache.dart';
import 'logic/text.dart';

// ---------------------------------------------------------------- Kinds and errors

/// The web's `AiKind`: what a feature needs. The app's engine answers all of them with its
/// language model; the kinds stay apart so the features read as on the web.
enum AiKind {
  translator(LocalAiCapability.translate),
  detector(LocalAiCapability.prompt),
  summarizer(LocalAiCapability.summarize),
  model(LocalAiCapability.prompt);

  const AiKind(this.capability);
  final LocalAiCapability capability;
}

/// The web's `AiStatus`: a [LocalAiAvailability], or `absent` (on-device AI is off) or
/// `checking` (not known yet).
enum AiStatus { unavailable, downloadable, downloading, available, absent, checking }

AiStatus aiStatusOf(LocalAiAvailability a) => switch (a) {
  LocalAiAvailability.unavailable => AiStatus.unavailable,
  LocalAiAvailability.downloadable => AiStatus.downloadable,
  LocalAiAvailability.downloading => AiStatus.downloading,
  LocalAiAvailability.available => AiStatus.available,
};

/// The model is not on this device yet (or on-device AI is off): it is set up in Settings,
/// never from a feature.
class NotDownloaded implements Exception {
  const NotDownloaded();
  @override
  String toString() => 'NotDownloaded';
}

/// This device cannot run [kind].
class AiUnavailable implements Exception {
  const AiUnavailable(this.kind);
  final AiKind kind;
  @override
  String toString() => 'AiUnavailable(${kind.name})';
}

/// A request that was cancelled (the web's AbortError): never reported.
bool aiCancelled(Object e) => e is LocalAiException && e.cancelled;

/// The web's AbortController: [abort] stops the requests given [future].
class AiAbort {
  final _done = Completer<void>();
  bool get aborted => _done.isCompleted;
  Future<void> get future => _done.future;
  void abort() {
    if (!aborted) _done.complete();
  }
}

/// Some engines never answer an availability check: after this the model counts as
/// unavailable instead of "checking" forever.
const probeTimeout = Duration(seconds: 6);

Future<LocalAiAvailability> probe(LocalAi ai, AiKind kind) => ai
    .availability(kind.capability)
    .timeout(probeTimeout, onTimeout: () => LocalAiAvailability.unavailable)
    .catchError((Object _) => LocalAiAvailability.unavailable);

// ---------------------------------------------------------------- Languages

/// The device's language (base code).
String browserLanguage() {
  final locales = PlatformDispatcher.instance.locales;
  final code = baseLanguage(locales.isEmpty ? 'en' : locales.first.languageCode);
  return code.isEmpty ? 'en' : code;
}

/// Languages offered in the pickers.
const commonLanguages = [
  'en', 'tr', 'ar', 'de', 'fr', 'es', 'it', 'pt', 'nl', 'ru', 'uk', 'pl', 'fa', 'hi', 'zh', 'ja', 'ko', //
];

/// A language's English name ("de" → "German"); the code in capitals when unknown.
String languageName(String code) => LocalAiPrompts.languageNames[baseLanguage(code)] ?? code.toUpperCase();

/// Summary types as the web names them.
SummaryLength _length(String? l) => switch (l) {
  'short' => SummaryLength.short,
  'long' => SummaryLength.long,
  _ => SummaryLength.medium,
};

// ---------------------------------------------------------------- Requests

/// The web's `SummaryRequest`.
class SummaryRequest {
  const SummaryRequest({
    required this.text,
    required this.type,
    this.length = 'medium',
    this.from,
    this.to,
    this.context,
    this.abort,
    this.onPartial,
  });

  final String text;
  final SummaryType type;

  /// short | medium | long.
  final String length;

  /// Language of the text (detected when missing).
  final String? from;

  /// Language of the summary (the reader's language by default).
  final String? to;

  /// What the text is ("A news clip's transcript"), to steer the summary.
  final String? context;
  final AiAbort? abort;

  /// The summary so far while it is written (only when no translation is needed afterwards).
  final void Function(String text)? onPartial;

  SummaryRequest copyWith({AiAbort? abort, void Function(String text)? onPartial}) => SummaryRequest(
    text: text,
    type: type,
    length: length,
    from: from,
    to: to,
    context: context,
    abort: abort ?? this.abort,
    onPartial: onPartial ?? this.onPartial,
  );
}

/// The web's `PromptRequest`.
class PromptRequest {
  const PromptRequest({
    required this.system,
    required this.input,
    required this.schema,
    this.from,
    this.abort,
    this.cache,
    this.timeout,
  });

  /// The instructions (English).
  final String system;

  /// The user's message.
  final String input;

  /// JSON Schema the answer must follow.
  final Map<String, Object?> schema;

  /// Language of the input.
  final String? from;
  final AiAbort? abort;

  /// Cache the answer under this name (null for one-off answers).
  final String? cache;
  final Duration? timeout;
}

const _maxInput = 60000;

// ---------------------------------------------------------------- Runner

/// The web's run.ts and clip.ts on [ai]. Results are cached (logic/cache.dart). [target] is
/// the reader's language (see `targetLanguageProvider`).
class AiRun {
  AiRun(this.ai, {String Function()? target}) : _target = target ?? browserLanguage;

  final LocalAi ai;
  final String Function() _target;

  /// The language the user reads translations and summaries in.
  String targetLanguage() => _target();

  final _speaks = <String, Future<bool>>{};

  /// Checks [kind] before a request, as the web's sessions do: unavailable here, or not set
  /// up (never downloaded from a feature).
  Future<void> _ensure(AiKind kind) async {
    final status = await probe(ai, kind);
    if (status == LocalAiAvailability.unavailable) throw AiUnavailable(kind);
    if (status != LocalAiAvailability.available) throw const NotDownloaded();
  }

  /// [LocalAi]'s errors as the web's.
  static Object _map(Object e, AiKind kind) => switch (e) {
    LocalAiException(cancelled: true) => e,
    LocalAiException(availability: LocalAiAvailability.unavailable) => AiUnavailable(kind),
    LocalAiException(availability: LocalAiAvailability.downloadable || LocalAiAvailability.downloading) =>
      const NotDownloaded(),
    _ => e,
  };

  Future<T> _guard<T>(AiKind kind, Future<T> Function() run) async {
    try {
      return await run();
    } on LocalAiException catch (e, s) {
      Error.throwWithStackTrace(_map(e, kind), s);
    }
  }

  /// True when [kind] exists and can take [lang] (cached). The app's models read and write
  /// every language they are offered, so this only says whether the model is here.
  Future<bool> modelSpeaks(AiKind kind, String lang) {
    final key = '${kind.name}:${baseLanguage(lang)}';
    return _speaks[key] ??= probe(ai, kind).then((s) => s != LocalAiAvailability.unavailable);
  }

  // ---- Detection -------------------------------------------------------------------------

  /// The language of a text, or null when unsure (short text, low confidence). Only the
  /// first 1 500 characters are read.
  Future<DetectedLanguage?> detectLanguage(String text, {AiAbort? abort}) async {
    var sample = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (sample.length > 1500) sample = sample.substring(0, 1500);
    if (sample.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '').length < 12) return null;
    final key = cacheKey('detect', sample);
    final result = await memo(key, () async {
      await _ensure(AiKind.detector);
      final top = await _guard(AiKind.detector, () => ai.detectLanguage(sample, abort: abort?.future));
      final sure = top != null && top.language != 'und' && top.confidence >= (sample.length < 60 ? 0.75 : 0.55);
      return sure ? jsonEncode({'lang': baseLanguage(top.language), 'confidence': top.confidence}) : '';
    });
    if (result.isEmpty) return null;
    final j = jsonDecode(result) as Map<String, Object?>;
    return DetectedLanguage(j['lang']! as String, (j['confidence']! as num).toDouble());
  }

  // ---- Translation -----------------------------------------------------------------------

  /// Translates one text (cached). Long text is translated in parts, sentence by sentence.
  Future<String> translate(String text, String from, String to, {AiAbort? abort}) async {
    final source = text.trim();
    if (source.isEmpty || sameLanguage(from, to)) return text;
    return memo(cacheKey('tr', source, [baseLanguage(from), baseLanguage(to)]), () async {
      await _ensure(AiKind.translator);
      Future<String> one(String part) =>
          _guard(AiKind.translator, () => ai.translate(part, from: from, to: to, abort: abort?.future));
      if (source.length <= 1200) return one(source);
      final parts = chunkParts(source.split(RegExp(r'(?<=[.!?。！？])\s+|\n+')), 1200, ' ');
      final out = <String>[];
      for (final part in parts) {
        out.add(await one(part));
      }
      return out.join(source.contains('\n') ? '\n' : ' ');
    });
  }

  /// The cached translation, if there is one (no model call).
  String? cachedTranslation(String text, String from, String to) =>
      sameLanguage(from, to) ? text : cached(cacheKey('tr', text.trim(), [baseLanguage(from), baseLanguage(to)]));

  /// Translates a list in order (one request at a time, so the visible rows finish first),
  /// calling [onEach] as each one is ready. Stops when [abort] fires.
  Future<void> translateMany<K>(
    List<(K, String)> texts,
    String from,
    String to, {
    AiAbort? abort,
    void Function(K id, String text)? onEach,
  }) async {
    for (final (id, text) in texts) {
      if (abort?.aborted ?? false) return;
      final out = await translate(text, from, to, abort: abort);
      onEach?.call(id, out);
    }
  }

  // ---- Summaries -------------------------------------------------------------------------

  String _summaryKey(SummaryRequest req) => cacheKey('sum', _clip(req.text).trim(), [
    req.type.id,
    req.length,
    req.from ?? 'auto',
    req.to ?? targetLanguage(),
    req.context,
  ]);

  static String _clip(String text) => text.length > _maxInput ? text.substring(0, _maxInput) : text;

  /// A summary made earlier for the same request, if any (no model call).
  String? cachedSummary(SummaryRequest req) => cached(_summaryKey(req));

  /// A summary in the reader's language (cached). Long text is summarized in parts by the
  /// engine, then the parts' summaries.
  Future<String> summarize(SummaryRequest req) async {
    final text = _clip(req.text).trim();
    final to = req.to ?? targetLanguage();
    final key = _summaryKey(req);
    final hit = cached(key);
    if (hit != null) {
      req.onPartial?.call(hit);
      return hit;
    }
    return memo(key, () async {
      final from = req.from ?? (await detectLanguage(text, abort: req.abort))?.language ?? 'en';
      // Through English for a language the summarizer cannot read or write.
      final readsFrom = await modelSpeaks(AiKind.summarizer, from);
      final writesTo = await modelSpeaks(AiKind.summarizer, to);
      final input = readsFrom ? text : await translate(text, from, 'en', abort: req.abort);
      final outLang = writesTo ? baseLanguage(to) : 'en';
      await _ensure(AiKind.summarizer);
      var out = await _guard(
        AiKind.summarizer,
        () => ai.summarize(
          input,
          type: req.type,
          length: _length(req.length),
          context: req.context,
          outputLanguage: outLang,
          onPartial: writesTo ? req.onPartial : null,
          abort: req.abort?.future,
        ),
      );
      if (!writesTo) out = await translate(out, 'en', to, abort: req.abort);
      req.onPartial?.call(out);
      return out.trim();
    });
  }

  // ---- Prompt ----------------------------------------------------------------------------

  /// A structured answer from the language model, parsed (null when it did not follow the
  /// schema).
  Future<Object?> promptJson(PromptRequest req) async {
    final from = req.from;
    final inLang = from != null && await modelSpeaks(AiKind.model, from) ? baseLanguage(from) : 'en';
    final input = inLang == baseLanguage(from ?? 'en')
        ? req.input
        : await translate(req.input, from!, 'en', abort: req.abort);
    Future<String> run() async {
      await _ensure(AiKind.model);
      return _guard(AiKind.model, () => _prompt(input, req));
    }

    final reply = req.cache != null
        ? await memo(cacheKey('prompt', '${req.system}\n$input', [req.cache]), run)
        : await run();
    return parseJson(reply);
  }

  /// The whole answer to [input]; cancelled by the request's abort or its timeout.
  Future<String> _prompt(String input, PromptRequest req) {
    final done = Completer<String>();
    final text = StringBuffer();
    Timer? timer;
    late final StreamSubscription<String> sub;
    void stop() {
      if (done.isCompleted) return;
      timer?.cancel();
      unawaited(sub.cancel());
      done.completeError(const LocalAiException('cancelled', 'cancelled'));
    }

    sub = ai
        .prompt(input, system: req.system, schema: req.schema)
        .listen(
          text.write,
          onError: (Object e, StackTrace s) {
            timer?.cancel();
            if (!done.isCompleted) done.completeError(e, s);
          },
          onDone: () {
            timer?.cancel();
            if (!done.isCompleted) done.complete(text.toString());
          },
          cancelOnError: true,
        );
    if (req.timeout case final t?) timer = Timer(t, stop);
    unawaited(req.abort?.future.then((_) => stop()));
    return done.future;
  }
}

// ---------------------------------------------------------------- One clip

/// Everything the clip says and shows, as one text for the models (most telling parts
/// first).
String clipSource({
  String? title,
  String? description,
  List<String> transcript = const [],
  List<String> onScreen = const [],
  List<String> markers = const [],
  List<String> metadata = const [],
  int max = 24000,
}) {
  final lines = [
    if (title != null && title.isNotEmpty) 'Title: $title',
    if (description != null && description.isNotEmpty) 'Description: $description',
    if (markers.isNotEmpty) 'Markers: ${markers.join('; ')}',
    if (onScreen.isNotEmpty) 'Text on screen: ${onScreen.toSet().join('; ')}',
    if (metadata.isNotEmpty) 'Details: ${metadata.join('; ')}',
    if (transcript.isNotEmpty) 'What is said: ${transcript.map((s) => s.trim()).join(' ')}',
  ];
  final text = lines.join('\n');
  return text.length > max ? text.substring(0, max) : text;
}

const tagsSchema = <String, Object?>{
  'type': 'object',
  'properties': {
    'tags': {
      'type': 'array',
      'maxItems': 12,
      'items': {'type': 'string', 'maxLength': 40},
    },
  },
  'required': ['tags'],
};

const tagsSystem =
    'You suggest search tags for a media asset in a broadcast archive.\n'
    'Use only people, places, organisations, events and topics that the text names. Never invent.\n'
    'Each tag is 1 to 3 words, as written in the text. Prefer the given existing tags when they fit. Return up to 8.';

const titlesSchema = <String, Object?>{
  'type': 'object',
  'properties': {
    'titles': {
      'type': 'array',
      'maxItems': 3,
      'items': {'type': 'string', 'maxLength': 90},
    },
  },
  'required': ['titles'],
};

const titlesSystem =
    'You write titles for clips in a broadcast archive: factual, specific, 4 to 10 words, no quotes, no clickbait. '
    'Return 3 different titles in English.';

/// What the models are asked about one clip. Answers about the clip itself (saved on the
/// asset) are written in the clip's own language.
extension AiClip on AiRun {
  /// Tags for a clip, grounded in its text, in the clip's language.
  Future<List<String>> suggestTags(
    String source, {
    required String from,
    required List<String> existing,
    List<String> vocabulary = const [],
    AiAbort? abort,
  }) async {
    final vocab = vocabulary.take(80).toList();
    final input = '${vocab.isNotEmpty ? 'Existing tags in the archive: ${vocab.join(', ')}\n\n' : ''}$source';
    final raw = await promptJson(
      PromptRequest(system: tagsSystem, input: input, schema: tagsSchema, from: from, abort: abort, cache: 'tags'),
    );
    var tags = cleanTags(raw, source: source, existing: existing, vocabulary: vocabulary, max: 12);
    // The model answers in English when it cannot write the clip's language: bring tags back.
    if (tags.length < 2 && !await modelSpeaks(AiKind.model, from)) {
      final list = raw is Map && raw['tags'] is List ? (raw['tags'] as List).whereType<String>().toList() : <String>[];
      final back = <String>[];
      for (final tag in list.take(12)) {
        back.add(await translate(tag, 'en', from, abort: abort));
      }
      tags = cleanTags(back, source: source, existing: existing, vocabulary: vocabulary, max: 12);
    }
    return tags.take(8).toList();
  }

  /// Three title ideas (language model), or the summarizer's one headline; in the clip's
  /// language.
  Future<List<String>> suggestTitles(
    String source, {
    required String from,
    required bool useModel,
    AiAbort? abort,
  }) async {
    final lang = baseLanguage(from).isEmpty ? 'en' : baseLanguage(from);
    if (useModel) {
      final raw = await promptJson(
        PromptRequest(
          system: titlesSystem,
          input: source,
          schema: titlesSchema,
          from: lang,
          abort: abort,
          cache: 'titles',
        ),
      );
      final titles = cleanTitles(raw is Map ? raw['titles'] ?? const [] : const []);
      if (sameLanguage(lang, 'en')) return titles;
      final out = <String>[];
      for (final title in titles) {
        out.add(await translate(title, 'en', lang, abort: abort));
      }
      return out;
    }
    final headline = await summarize(
      SummaryRequest(
        text: source,
        type: SummaryType.headline,
        length: 'short',
        from: lang,
        to: lang,
        context: 'A clip in a broadcast archive.',
        abort: abort,
      ),
    );
    return cleanTitles([headline]);
  }

  /// A description to save on the asset, in the clip's language.
  Future<String> suggestDescription(
    String source, {
    required String from,
    AiAbort? abort,
    void Function(String text)? onPartial,
  }) => summarize(
    SummaryRequest(
      text: source,
      type: SummaryType.teaser,
      length: 'medium',
      from: from,
      to: from,
      context: 'Write the description of this clip for a broadcast archive catalogue.',
      abort: abort,
      onPartial: onPartial,
    ),
  );
}
