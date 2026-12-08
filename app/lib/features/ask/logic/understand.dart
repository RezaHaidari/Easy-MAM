// Find in any language, and a second reading when the rules find nothing (the web's
// lib/ask/understand.ts), with the on-device AI given as an [AskAi].
//
//  - The request's language is detected. English and Turkish are read by the rules as before; any
//    other language is translated to English first, keeping names and quoted words exactly as
//    typed (what is said or written is searched in its own language).
//  - When the rules understand nothing, the model rewrites the request in the plain phrases the
//    rules know ("Read as: …"). The rewrite is used only when it reads to something and every
//    name, quote and description in it comes from the request itself.

import 'dart:async';

import '../../ai/logic/text.dart';
import 'language.dart';
import 'query.dart';

/// The on-device AI Ask uses (the app implements it on top of `LocalAi`). Nothing here downloads:
/// a capability that is not ready simply answers no.
abstract class AskAi {
  /// AI is on and language detection and translation are ready on this device.
  Future<bool> available();

  /// The language model is ready on this device (prompts).
  Future<bool> modelReady();

  /// The language of [text] (a BCP 47 tag) and how sure; null when it cannot tell.
  Future<({String lang, double confidence})?> detectLanguage(String text);

  Future<String> translate(String text, String from, String to);

  /// The model's answer to [prompt] under [system], as JSON following [schema]; null when it gave
  /// none.
  Future<Map<String, Object?>?> promptJson(String system, String prompt, Map<String, Object?> schema);
}

/// How long a reading waits for the model.
const askModelTimeout = Duration(seconds: 6);

/// The language of a request, and its English translation when the rules cannot read it as typed.
class Understood {
  const Understood(this.lang, [this.english]);

  /// Base language code ("de"), when known.
  final String lang;

  /// The request in English, when it was translated.
  final String? english;

  @override
  bool operator ==(Object other) => other is Understood && other.lang == lang && other.english == english;

  @override
  int get hashCode => Object.hash(lang, english);

  @override
  String toString() => 'Understood($lang, $english)';
}

final _turkishOnly = RegExp('[ğışİĞŞ]', unicode: true);
final _ws = RegExp(r'\s+');

/// The language of a request, and its English translation when the rules cannot read it as typed.
Future<Understood> understandRequest(String text, {required AskAi ai, List<AskPerson> people = const []}) async {
  // Letters only Turkish has settle it; ü, ö and ç are German, French … too, so those need the detector.
  final rules = Understood(looksTurkish(text) ? 'tr' : 'en');
  if (_turkishOnly.hasMatch(text)) return const Understood('tr');
  try {
    // Starting the on-device models can stall even once they report ready: a search never
    // waits on them longer than this.
    return await _readOnDevice(text, ai, people, rules).timeout(askModelTimeout, onTimeout: () => rules);
  } catch (_) {
    // Not ready: read the request as typed.
    return rules;
  }
}

Future<Understood> _readOnDevice(String text, AskAi ai, List<AskPerson> people, Understood rules) async {
  if (!await ai.available()) return rules;
  // Two words at least: a single word or a name says too little about a language.
  if (text.trim().split(_ws).length < 2) return rules;
  final names = [
    for (final p in people)
      if (p.name?.isNotEmpty ?? false) p.name!,
  ];
  // Names say nothing about the language of the sentence around them.
  final plain = [
    for (final p in splitProtected(text, names))
      if (!p.keep) p.text,
  ].join(' ');
  final found = await ai.detectLanguage(plain);
  if (found == null) return rules;
  final lang = baseLanguage(found.lang);
  // English or Turkish: the rules' own reading stands (they know Turkish phrasing well).
  if (lang == 'en' || lang == 'tr') return rules.lang == 'tr' ? rules : Understood(lang);
  final english = await translateProtected(splitProtected(text, names), (part) => ai.translate(part, lang, 'en'));
  return english.isNotEmpty && english.toLowerCase() != text.toLowerCase() ? Understood(lang, english) : Understood(lang);
}

/// The system prompt of the second reading (as the web's).
const readAsSystem =
    'You rewrite a search request for a video and photo archive into the short phrases its search understands. Answer in English.\n'
    'Phrases it understands (combine them):\n'
    "- a person's name: Elif Yılmaz\n"
    '- what is said: says "welcome back"; interviews about climate\n'
    '- text on screen: text "BREAKING NEWS"\n'
    '- what it shows: drone shots at sunset; a crowd in a stadium\n'
    '- media type: videos, photos, audio\n'
    '- quality and shape: 4K, HD, vertical, 50 fps\n'
    '- length: under 30 seconds, longer than 5 minutes\n'
    '- dates: last week, last 30 days, in March 2024, uploaded yesterday\n'
    '- tag: tagged archive\n'
    'Rules: keep names, quoted words and places exactly as written. Never add anything the request does not ask for. If it cannot be searched, answer an empty rewrite.\n'
    'Examples:\n'
    'Request: I need the bit where the minister talks about taxes, recent stuff only → rewrite: says "taxes" last 30 days\n'
    'Request: any nice aerial footage of the coast? ideally portrait for socials → rewrite: drone shots of the coast vertical\n'
    'Request: pics of Elif from the summer festival → rewrite: photos Elif summer festival';

const readAsSchema = <String, Object?>{
  'type': 'object',
  'properties': {
    'rewrite': {'type': 'string', 'maxLength': 160},
  },
  'required': ['rewrite'],
};

/// What a query asks for in words (not people: a first name is enough for them), to check against the request.
List<String> _claims(AskQuery q) => [
  for (final x in [q.said, q.onScreen, q.tag])
    if (x != null && x.trim().isNotEmpty) x,
];

/// A person is grounded when any part of their name is in the request.
bool _namedIn(String name, String source) => name.split(_ws).any((part) => part.length >= 3 && grounded(part, source));

/// Words of someone talking rather than listing what to find ("I need the bit where …", "any …?").
final _conversational = RegExp(
  r"\b(i|i'm|im|me|my|we|our|need|want|wanna|please|looking|can you|could you|any|anything|something|stuff|bit|part|ideally|maybe|hmm|nice)\b|\?",
  caseSensitive: false,
);

/// A second reading is worth a model call when the rules found nothing, or only a description in a
/// request that reads like talk (a plain description such as "drone shots at sunset" is searched
/// as it is, without the wait).
bool wantsSecondReading(AskQuery query, String reading) {
  if (isEmptyAsk(query)) return true;
  final chips = askChips(query);
  return chips.isNotEmpty &&
      chips.every((c) => c.key == AskChipKey.scene || c.key == AskChipKey.type) &&
      query.scene.split(_ws).length >= 3 &&
      _conversational.hasMatch(reading);
}

class ReadAs {
  const ReadAs({required this.rewrite, required this.query});

  final String rewrite;
  final AskQuery query;
}

/// The model's reading of a request the rules found nothing in, or null (no model, nothing
/// searchable, or a rewrite that adds words the request does not have).
Future<ReadAs?> readAs(
  String prompt, {
  required AskAi ai,
  String? english,
  String? lang,
  List<AskPerson> people = const [],
  DateTime? now,
}) async {
  try {
    if (!await ai.modelReady()) return null; // Never downloads behind a search.
  } catch (_) {
    return null;
  }
  final input = english ?? prompt;
  Map<String, Object?>? reply;
  try {
    reply = await ai.promptJson(readAsSystem, 'Request: $input', readAsSchema).timeout(askModelTimeout);
  } catch (_) {
    reply = null;
  }
  final raw = reply?['rewrite'];
  final rewrite = raw is String ? raw.replaceAll(_ws, ' ').trim() : '';
  if (rewrite.isEmpty || rewrite.toLowerCase() == input.toLowerCase()) return null;
  final read = interpret(normalizeRequest(rewrite, people: people).text, null, AskContext(people: people, now: now));
  var query = read.query;
  if (isEmptyAsk(query)) return null;
  // Only what the request itself says: drop a description it does not contain, refuse other inventions.
  final source = '$prompt ${english ?? ''}';
  if (query.scene.isNotEmpty && !grounded(query.scene, source)) query = query.copyWith(scene: '');
  if (_claims(query).any((c) => !grounded(c, source))) return null;
  if ([query.person, ...?query.others].any((p) => p != null && !_namedIn(p.name, source))) return null;
  if (isEmptyAsk(query) || askChips(query).isEmpty) return null;
  // Worth showing only when it reads more than a description.
  if (askChips(query).every((c) => c.key == AskChipKey.scene)) return null;
  return ReadAs(rewrite: rewrite, query: query);
}
