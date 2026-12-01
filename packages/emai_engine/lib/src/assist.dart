import 'json.dart';

/// An earlier turn of a conversation passed to [GenerateRequest.history].
class ChatTurn {
  const ChatTurn.user(this.content) : role = 'user';
  const ChatTurn.assistant(this.content) : role = 'assistant';

  /// `user` or `assistant`.
  final String role;
  final String content;

  JsonMap toJson() => {'role': role, 'content': content};
}

/// A free-form request to the local language model (`emai_generate`): the configured
/// vision-language model (Qwen3.5, Qwen3-VL) unless [model] names another one.
class GenerateRequest {
  const GenerateRequest({
    required this.prompt,
    this.system,
    this.history = const [],
    this.image,
    this.json = false,
    this.schema,
    this.grammar,
    this.maxTokens,
    this.temperature,
    this.topP,
    this.topK,
    this.repeatPenalty,
    this.seed,
    this.think = false,
    this.model,
  });

  final String prompt;
  final String? system;
  final List<ChatTurn> history;

  /// Path of an image the model sees before the prompt.
  final String? image;

  /// The answer is a JSON object or array.
  final bool json;

  /// JSON Schema the answer follows (as the web's Prompt API `responseConstraint`).
  final JsonMap? schema;

  /// GBNF grammar the answer follows (overrides [json] and [schema]).
  final String? grammar;

  /// Defaults: 1024 tokens, temperature 0.7 (<= 0 is greedy), top-p 0.9, top-k 40, repeat penalty 1.05.
  final int? maxTokens;
  final double? temperature;
  final double? topP;
  final int? topK;
  final double? repeatPenalty;
  final int? seed;

  /// Let reasoning models think before answering (the reasoning is not streamed).
  final bool think;

  /// A model folder (or inline spec) to use instead of the configured verifier.
  final Object? model;

  JsonMap toJson() => {
    'prompt': prompt,
    'system': ?system,
    if (history.isNotEmpty) 'history': [for (final t in history) t.toJson()],
    'image': ?image,
    if (json) 'json': true,
    'schema': ?schema,
    'grammar': ?grammar,
    'max_tokens': ?maxTokens,
    'temperature': ?temperature,
    'top_p': ?topP,
    'top_k': ?topK,
    'repeat_penalty': ?repeatPenalty,
    'seed': ?seed,
    if (think) 'think': true,
    'model': ?model,
  };
}

class GenerateResult {
  const GenerateResult({
    required this.text,
    this.tokens = 0,
    this.promptTokens = 0,
    this.finish = 'stop',
    this.model = '',
  });

  factory GenerateResult.fromJson(JsonMap j) => GenerateResult(
    text: asString(j['text']),
    tokens: asInt(j['tokens']),
    promptTokens: asInt(j['prompt_tokens']),
    finish: asString(j['finish'], 'stop'),
    model: asString(j['model']),
  );

  /// The whole answer (the streamed pieces joined).
  final String text;
  final int tokens;
  final int promptTokens;

  /// `stop` (the model finished) or `length` (cut at the token limit).
  final String finish;
  final String model;
}

/// One recognised stretch of speech; times in seconds from the start of the audio.
class TranscriptSegment {
  const TranscriptSegment({required this.start, required this.end, required this.text});

  factory TranscriptSegment.fromJson(JsonMap j) =>
      TranscriptSegment(start: asDouble(j['start']), end: asDouble(j['end']), text: asString(j['text']));

  final double start;
  final double end;
  final String text;

  @override
  String toString() => '[${start.toStringAsFixed(2)}-${end.toStringAsFixed(2)}] $text';
}

class Transcript {
  const Transcript({required this.segments, this.language, this.durationSec = 0, this.model = ''});

  factory Transcript.fromJson(JsonMap j) => Transcript(
    segments: asList(j['segments']).map((s) => TranscriptSegment.fromJson(asMap(s))).toList(growable: false),
    language: j['language'] is String ? j['language'] as String : null,
    durationSec: asDouble(j['duration_sec']),
    model: asString(j['model']),
  );

  final List<TranscriptSegment> segments;

  /// ISO code of the speech (detected when the request said `auto`); null when unknown.
  final String? language;
  final double durationSec;
  final String model;

  String get text => segments.map((s) => s.text).join(' ');
}

/// What the assistant can use, from the engine configuration (nothing is loaded to find out).
class AssistInfo {
  const AssistInfo({this.generateModel, this.vision = false, this.transcribeModel});

  factory AssistInfo.fromJson(JsonMap j) {
    final g = j['generate'];
    final t = j['transcribe'];
    return AssistInfo(
      generateModel: g is Map ? asString(g['model']) : null,
      vision: g is Map && asBool(g['vision']),
      transcribeModel: t is Map ? asString(t['model']) : null,
    );
  }

  /// Id of the language model; null when none is configured.
  final String? generateModel;

  /// The language model also reads images.
  final bool vision;

  /// Id of the speech model; null when none is configured.
  final String? transcribeModel;

  bool get canGenerate => generateModel != null;
  bool get canTranscribe => transcribeModel != null;
}
