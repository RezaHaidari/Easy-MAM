import 'package:easy_mam/features/ask/logic/understand.dart';

/// Stand-in for the on-device AI: German is detected by its words, translation is a table, and
/// the model answers [reply].
class FakeAi implements AskAi {
  FakeAi({this.detector = true, this.reply = const {}});

  bool detector;
  Map<String, Object?> reply;

  static final _german = RegExp(r'\b(zeig|mir|über|die|der|und|rede|videos?)\b', caseSensitive: false, unicode: true);
  static const _table = {
    'Rede über': 'speech about',
    'in Berlin': 'in Berlin',
    'zeig mir Drohnenaufnahmen vom Strand': 'show me drone shots of the beach',
  };

  @override
  Future<bool> available() async => detector;

  @override
  Future<bool> modelReady() async => true;

  @override
  Future<({String lang, double confidence})?> detectLanguage(String text) async =>
      detector ? (lang: _german.hasMatch(text) ? 'de' : 'en', confidence: 0.95) : null;

  @override
  Future<String> translate(String text, String from, String to) async => _table[text] ?? text;

  @override
  Future<Map<String, Object?>?> promptJson(String system, String prompt, Map<String, Object?> schema) async => reply;
}
