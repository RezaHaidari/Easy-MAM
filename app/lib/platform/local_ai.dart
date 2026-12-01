// On-device AI for the assistant features (Find/Work replies, translation, summaries, the
// "about this clip" text and tag suggestions): the app's counterpart of the web's Chrome
// built-in AI (lib/ai/api.ts, lib/ai/run.ts). The web asks Gemini Nano and the Web Speech
// API; the app asks its own engine (Qwen3.5 / Qwen3-VL and Whisper, see local_ai_engine.dart).

import 'dart:async';
import 'dart:typed_data';

import 'package:emai_engine/emai_engine.dart' show Transcript;

export 'package:emai_engine/emai_engine.dart' show Transcript, TranscriptSegment;

/// As the web's `Availability`: whether a capability can be used now.
enum LocalAiAvailability {
  /// Not on this device (no engine, or the platform has no local models).
  unavailable,

  /// A model can be installed (Settings → Models).
  downloadable,

  /// Its model is being downloaded.
  downloading,

  /// Ready.
  available,
}

/// What can be asked. Prompt, summarize and translate use the language model; transcribe the
/// speech model.
enum LocalAiCapability { prompt, summarize, translate, transcribe }

/// As the web's `SummaryType`.
enum SummaryType {
  tldr('tldr'),
  keyPoints('key-points'),
  teaser('teaser'),
  headline('headline');

  const SummaryType(this.id);
  final String id;
}

enum SummaryLength { short, medium, long }

/// As the web's `PromptMessage` (earlier turns of a conversation).
class PromptMessage {
  const PromptMessage.user(this.content) : role = 'user';
  const PromptMessage.assistant(this.content) : role = 'assistant';

  final String role;
  final String content;
}

class DetectedLanguage {
  const DetectedLanguage(this.language, this.confidence);

  /// Base ISO 639-1 code ("tr", not "tr-TR").
  final String language;
  final double confidence;

  @override
  String toString() => '$language (${confidence.toStringAsFixed(2)})';
}

/// A request that could not be served: the capability is not [LocalAiAvailability.available],
/// the model failed, or it was cancelled (`code` is then `cancelled`).
class LocalAiException implements Exception {
  const LocalAiException(this.code, this.message, {this.availability});

  final String code;
  final String message;

  /// Set when the capability is not available.
  final LocalAiAvailability? availability;

  bool get cancelled => code == 'cancelled';

  @override
  String toString() => 'LocalAiException($code): $message';
}

/// The on-device models. Every call may throw [LocalAiException]; `abort` (like the web's
/// AbortSignal) stops a request when it completes, failing it with code `cancelled`.
abstract interface class LocalAi {
  Future<LocalAiAvailability> availability(LocalAiCapability capability);

  /// The answer to [input], streamed as it is written (each event is the next piece).
  /// Cancelling the subscription stops the model. [schema] constrains the answer to JSON (the
  /// web's `responseConstraint`); [imagePath] shows the model a picture first.
  Stream<String> prompt(
    String input, {
    String? system,
    List<PromptMessage> history,
    Map<String, Object?>? schema,
    String? imagePath,
    double? temperature,
    int? maxTokens,
  });

  /// A summary of [text] (the web's Summarizer): [context] says what the text is, and
  /// [outputLanguage] (base code) the language to write in (default: the text's own).
  /// [onPartial] receives the whole summary so far while it is written.
  Future<String> summarize(
    String text, {
    SummaryType type,
    SummaryLength length,
    String? context,
    String? outputLanguage,
    void Function(String text)? onPartial,
    Future<void>? abort,
  });

  /// [text] in language [to] ([from] is its language). Long text goes in parts.
  Future<String> translate(String text, {required String from, required String to, Future<void>? abort});

  /// The language of [text], or null when unsure (too short, or not recognised).
  Future<DetectedLanguage?> detectLanguage(String text, {Future<void>? abort});

  /// Speech in [pcm] (16 kHz mono samples in -1..1). [language]: base code or `auto`.
  Future<Transcript> transcribe(Float32List pcm, {String language, Future<void>? abort});

  /// The speech in an audio or video file.
  Future<Transcript> transcribeFile(String path, {String language, Future<void>? abort});
}

/// Used where there are no local models (Android, no native engine): every capability
/// reports [state] and every request fails with it.
class UnavailableLocalAi implements LocalAi {
  const UnavailableLocalAi([this.reason = 'On-device AI is not available here', this.state = LocalAiAvailability.unavailable]);

  final String reason;
  final LocalAiAvailability state;

  LocalAiException get _error => LocalAiException(
    state == LocalAiAvailability.unavailable ? 'unavailable' : 'not_installed',
    reason,
    availability: state,
  );

  @override
  Future<LocalAiAvailability> availability(LocalAiCapability capability) async => state;

  @override
  Stream<String> prompt(
    String input, {
    String? system,
    List<PromptMessage> history = const [],
    Map<String, Object?>? schema,
    String? imagePath,
    double? temperature,
    int? maxTokens,
  }) => Stream.error(_error);

  @override
  Future<String> summarize(
    String text, {
    SummaryType type = SummaryType.tldr,
    SummaryLength length = SummaryLength.medium,
    String? context,
    String? outputLanguage,
    void Function(String text)? onPartial,
    Future<void>? abort,
  }) => Future.error(_error);

  @override
  Future<String> translate(String text, {required String from, required String to, Future<void>? abort}) =>
      Future.error(_error);

  @override
  Future<DetectedLanguage?> detectLanguage(String text, {Future<void>? abort}) => Future.error(_error);

  @override
  Future<Transcript> transcribe(Float32List pcm, {String language = 'auto', Future<void>? abort}) =>
      Future.error(_error);

  @override
  Future<Transcript> transcribeFile(String path, {String language = 'auto', Future<void>? abort}) =>
      Future.error(_error);
}

// ---------------------------------------------------------------- prompts and text helpers

/// The instructions given to the language model, ported from the web (lib/ai/run.ts and
/// lib/ai/clip.ts; Chrome's Summarizer lengths). Pure, so they are tested without a model.
abstract final class LocalAiPrompts {
  /// Languages offered in the pickers (the web's COMMON_LANGUAGES), by English name.
  static const languageNames = {
    'en': 'English',
    'tr': 'Turkish',
    'ar': 'Arabic',
    'de': 'German',
    'fr': 'French',
    'es': 'Spanish',
    'it': 'Italian',
    'pt': 'Portuguese',
    'nl': 'Dutch',
    'ru': 'Russian',
    'uk': 'Ukrainian',
    'pl': 'Polish',
    'fa': 'Persian',
    'hi': 'Hindi',
    'zh': 'Chinese',
    'ja': 'Japanese',
    'ko': 'Korean',
  };

  /// Base language of a BCP 47 tag ("tr-TR" → "tr").
  static String baseLanguage(String? tag) => (tag ?? '').toLowerCase().split(RegExp('[-_]')).first;

  static bool sameLanguage(String? a, String? b) =>
      a != null && b != null && a.isNotEmpty && b.isNotEmpty && baseLanguage(a) == baseLanguage(b);

  static String languageName(String code) => languageNames[baseLanguage(code)] ?? code.toUpperCase();

  /// The length rules of Chrome's Summarizer for each type.
  static String summaryShape(SummaryType type, SummaryLength length) {
    final i = length.index;
    return switch (type) {
      SummaryType.tldr =>
        'Write a short, to-the-point summary (TL;DR) of ${const ['one sentence', 'three sentences', 'five sentences'][i]}.',
      SummaryType.keyPoints =>
        'List the ${const ['3', '5', '7'][i]} most important points as a Markdown bullet list, one "- " line each.',
      SummaryType.teaser =>
        'Write an intriguing teaser of ${const ['one sentence', 'three sentences', 'five sentences'][i]} that makes the reader want to know more, without giving everything away.',
      SummaryType.headline =>
        'Write one headline of at most ${const ['12', '17', '22'][i]} words that states the main point. No quotes, no ending period.',
    };
  }

  static String summarizeSystem({
    required SummaryType type,
    required SummaryLength length,
    String? context,
    String? outputLanguage,
  }) => [
    'You summarize text for a media archive. Use only what the text says; never invent names, numbers or events.',
    summaryShape(type, length),
    if (context != null && context.trim().isNotEmpty) 'About the text: ${context.trim()}',
    outputLanguage != null
        ? 'Write in ${languageName(outputLanguage)}.'
        : 'Write in the same language as the text.',
    'Reply with the summary only.',
  ].join('\n');

  static String translateSystem(String from, String to) => [
    'You translate text from ${languageName(from)} to ${languageName(to)}.',
    'Keep names, numbers, quoted phrases and line breaks as they are. Do not explain or add anything.',
    'Reply with the ${languageName(to)} translation only.',
  ].join('\n');

  static const detectSystem =
      "Identify the language the user's text is written in. Reply with its ISO 639-1 code, "
      'for example "en", "tr" or "fa".';

  static const detectSchema = {
    'type': 'object',
    'properties': {
      'language': {'type': 'string', 'minLength': 2, 'maxLength': 3},
    },
  };

  /// Groups parts (sentences, paragraphs) into chunks of at most [max] characters, in order
  /// (the web's chunkParts).
  static List<String> chunkParts(Iterable<String> parts, int max, {String joiner = '\n'}) {
    final chunks = <String>[];
    var current = '';
    for (final raw in parts) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      if (part.length > max) {
        if (current.isNotEmpty) chunks.add(current);
        current = '';
        for (var i = 0; i < part.length; i += max) {
          chunks.add(part.substring(i, i + max > part.length ? part.length : i + max));
        }
        continue;
      }
      if (current.isNotEmpty && current.length + joiner.length + part.length > max) {
        chunks.add(current);
        current = part;
      } else {
        current = current.isEmpty ? part : '$current$joiner$part';
      }
    }
    if (current.isNotEmpty) chunks.add(current);
    return chunks;
  }

  /// Splits text after sentence ends and at line breaks.
  static List<String> sentences(String text) => text.split(RegExp(r'(?<=[.!?。！？])\s+|\n+'));

  /// Letters in [text] (the web skips detection below 12).
  static int letterCount(String text) => RegExp(r'\p{L}', unicode: true).allMatches(text).length;
}
