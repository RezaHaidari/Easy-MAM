import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/ai_hooks.dart';
import '../ai/ai_run.dart';
import 'logic/understand.dart';

/// Find and Work's reading of requests on the on-device AI (where the web uses Chrome's
/// LanguageDetector, Translator and LanguageModel): only what is already on this device is
/// used, so a reading never waits for a download.
class LocalAskAi implements AskAi {
  LocalAskAi(this._ref);

  final Ref _ref;

  AiRun get _run => _ref.read(aiRunProvider);

  bool _ready(AiKind kind) => _ref.read(aiReadyProvider(kind));

  @override
  Future<bool> available() async => _ready(AiKind.detector) && _ready(AiKind.translator);

  @override
  Future<bool> modelReady() async => _ready(AiKind.model);

  @override
  Future<({String lang, double confidence})?> detectLanguage(String text) async {
    final found = await _run.detectLanguage(text);
    return found == null ? null : (lang: found.language, confidence: found.confidence);
  }

  @override
  Future<String> translate(String text, String from, String to) => _run.translate(text, from, to);

  @override
  Future<Map<String, Object?>?> promptJson(String system, String prompt, Map<String, Object?> schema) async {
    final raw = await _run.promptJson(
      PromptRequest(system: system, input: prompt, schema: schema, timeout: askModelTimeout),
    );
    return raw is Map ? raw.cast<String, Object?>() : null;
  }
}

/// The AI the page reads requests with.
final askAiProvider = Provider<AskAi>(LocalAskAi.new);
