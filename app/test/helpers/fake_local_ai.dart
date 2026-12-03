import 'dart:async';
import 'dart:typed_data';

import 'package:easy_mam/platform/local_ai.dart';

/// One call to [FakeLocalAi.prompt].
class PromptCall {
  const PromptCall(this.input, this.system, this.schema);
  final String input;
  final String? system;
  final Map<String, Object?>? schema;
}

/// One call to [FakeLocalAi.summarize].
class SummarizeCall {
  const SummarizeCall(this.text, this.type, this.length, this.context, this.outputLanguage);
  final String text;
  final SummaryType type;
  final SummaryLength length;
  final String? context;
  final String? outputLanguage;
}

/// On-device AI for tests: scripted answers, every call recorded.
class FakeLocalAi implements LocalAi {
  FakeLocalAi({this.state = LocalAiAvailability.available});

  /// What every capability reports.
  LocalAiAvailability state;

  /// The language [detectLanguage] finds (null: unsure).
  String? Function(String text) detect = (_) => 'en';
  double confidence = 0.95;

  /// The translation of a text.
  String Function(String text, String from, String to) translator = (text, from, to) => '[$to] $text';

  /// The summary of a text (streamed to onPartial in two halves).
  String Function(String text) summary = (_) => 'A short summary.';

  /// The reply to a prompt (pieces are streamed).
  String Function(String input) reply = (_) => '{}';

  final prompts = <PromptCall>[];
  final summaries = <SummarizeCall>[];
  final translations = <(String, String, String)>[];
  final detections = <String>[];
  int availabilityCalls = 0;

  /// Holds summarize until completed (null: answers at once).
  Completer<void>? summaryGate;

  LocalAiException get _error => LocalAiException(
    state == LocalAiAvailability.unavailable ? 'unavailable' : 'not_installed',
    'not here',
    availability: state,
  );

  @override
  Future<LocalAiAvailability> availability(LocalAiCapability capability) async {
    availabilityCalls++;
    return state;
  }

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
    if (state != LocalAiAvailability.available) throw _error;
    prompts.add(PromptCall(input, system, schema));
    final text = reply(input);
    final half = text.length ~/ 2;
    yield text.substring(0, half);
    yield text.substring(half);
  }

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
    if (state != LocalAiAvailability.available) throw _error;
    summaries.add(SummarizeCall(text, type, length, context, outputLanguage));
    final out = summary(text);
    onPartial?.call(out.substring(0, out.length ~/ 2));
    if (summaryGate case final gate?) {
      await Future.any([gate.future, ?abort]);
      if (!gate.isCompleted) throw const LocalAiException('cancelled', 'cancelled');
    }
    onPartial?.call(out);
    return out;
  }

  @override
  Future<String> translate(String text, {required String from, required String to, Future<void>? abort}) async {
    if (state != LocalAiAvailability.available) throw _error;
    translations.add((text, from, to));
    return translator(text, from, to);
  }

  @override
  Future<DetectedLanguage?> detectLanguage(String text, {Future<void>? abort}) async {
    if (state != LocalAiAvailability.available) throw _error;
    detections.add(text);
    final lang = detect(text);
    return lang == null ? null : DetectedLanguage(lang, confidence);
  }

  @override
  Future<Transcript> transcribe(Float32List pcm, {String language = 'auto', Future<void>? abort}) =>
      Future.error(_error);

  @override
  Future<Transcript> transcribeFile(String path, {String language = 'auto', Future<void>? abort}) =>
      Future.error(_error);
}
