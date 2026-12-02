// Find answers in the language it was asked in (the web's lib/ask/reply.ts). The answer to a
// Turkish request (what was understood, what was done, the action card) is in Turkish whatever the
// app's language, from the phrasebook in reply_tr.dart. Keys are the English sentences with
// i18next-style `{{var}}` placeholders, as the web keeps them in code.

import 'reply_tr.dart';

export 'reply_tr.dart' show replyTr;

/// A sentence in the answer's language: the English [key], its `{{var}}` placeholders filled.
typedef Say = String Function(String key, [Map<String, Object?> vars]);

final _placeholder = RegExp(r'\{\{(\w+)\}\}');

/// `{{name}}` → `vars["name"]` (missing ones empty).
String fill(String text, [Map<String, Object?> vars = const {}]) =>
    text.replaceAllMapped(_placeholder, (m) => '${vars[m[1]] ?? ''}');

bool _other(String? lang) => lang != null && lang.isNotEmpty && lang != 'en' && lang != 'tr';

/// The answer's [Say] for [lang]: "tr" from the phrasebook, English as it is, any other language
/// through [translated] (the web's on-device `cachedTranslation`; it returns null until a
/// translation is ready, and the English sentence shows meanwhile).
Say sayIn(String? lang, {String? Function(String english, String lang)? translated}) =>
    (key, [vars = const {}]) {
      if (lang == 'tr') return fill(replyTr[key] ?? key, vars);
      final english = fill(key, vars);
      if (_other(lang) && translated != null) return translated(english, lang!) ?? english;
      return english;
    };

/// "3 videos", "1 photo", "5 items" (Turkish nouns do not change after a number). [types] are the
/// server's asset types ("Video", "Image", "Audio" …).
String countOf(Say say, int n, List<String> types) {
  bool all(String t) => types.isNotEmpty && types.every((x) => x == t);
  final kind = all('Video') ? 'video' : (all('Image') ? 'photo' : (all('Audio') ? 'audio' : 'item'));
  const nouns = {
    'video': ['{{n}} video', '{{n}} videos'],
    'photo': ['{{n}} photo', '{{n}} photos'],
    'audio': ['{{n}} audio file', '{{n}} audio files'],
    'item': ['{{n}} item', '{{n}} items'],
  };
  return say(nouns[kind]![n == 1 ? 0 : 1], {'n': n});
}

/// "a, b and c" / "a, b ve c".
String listOf(Say say, List<String> items) {
  if (items.length < 2) return items.isEmpty ? '' : items.first;
  return '${items.sublist(0, items.length - 1).join(', ')} ${say('and')} ${items.last}';
}
