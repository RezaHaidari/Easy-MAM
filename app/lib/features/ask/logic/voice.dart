// Voice search (the web's lib/ask/voice.ts, pure parts): the languages offered, which one "Auto"
// listens in, and the words heard so far as one line. Listening itself is the app's.

/// Languages offered for voice ("" = Auto).
const voiceLanguages = <({String code, String label, String short})>[
  (code: '', label: 'Auto', short: 'Auto'),
  (code: 'en-US', label: 'English', short: 'EN'),
  (code: 'tr-TR', label: 'Türkçe', short: 'TR'),
  (code: 'fa-IR', label: 'فارسی', short: 'FA'),
  (code: 'ar-SA', label: 'العربية', short: 'AR'),
  (code: 'de-DE', label: 'Deutsch', short: 'DE'),
  (code: 'fr-FR', label: 'Français', short: 'FR'),
  (code: 'es-ES', label: 'Español', short: 'ES'),
];

/// Where the web keeps the language that last worked (localStorage).
const voiceLearnedKey = 'mam.voice.lang';

/// The voice search shortcut (⌘⇧Space on a Mac). It starts listening, and searches when pressed again.
const voiceShortcut = 'Ctrl+Shift+Space';

/// After the last words, this much quiet searches.
const voicePause = Duration(milliseconds: 1400);

/// Full tag for a short one ("fa" → "fa-IR"), using [voiceLanguages] when it can.
String fullTag(String tag) {
  if (tag.contains('-')) return tag;
  return voiceLanguages.where((l) => l.code.startsWith('$tag-')).firstOrNull?.code ?? tag;
}

/// The language "Auto" listens in: the one that last worked ([learned]), else the system's first
/// ([preferred], a locale tag; "_" is read as "-").
String autoLanguage({String? learned, String? preferred}) {
  if (learned != null && learned.isNotEmpty) return learned;
  final tag = (preferred ?? '').replaceAll('_', '-');
  return fullTag(tag.isNotEmpty ? tag : 'en-US');
}

/// Languages to offer while listening: the current one, the system's ([preferred]), then the list.
List<String> languageChoices(String current, {List<String> preferred = const []}) => {
  current,
  for (final p in preferred) fullTag(p.replaceAll('_', '-')),
  for (final l in voiceLanguages)
    if (l.code.isNotEmpty) l.code,
}.toList();

String languageShort(String code) =>
    voiceLanguages.where((l) => l.code == code).firstOrNull?.short ?? code.split('-').first.toUpperCase();

String languageName(String code) => voiceLanguages.where((l) => l.code == code).firstOrNull?.label ?? code;

enum VoiceState { idle, starting, listening }

/// What went wrong, by the recogniser's error code (English, as the web).
const voiceMessages = {
  'not-allowed': "Microphone access is blocked. Allow it in the browser's address bar, then try again.",
  'service-not-allowed':
      'This browser does not allow voice input here. Allow the microphone for this site, or use Chrome or Edge.',
  'audio-capture': 'No microphone was found, or another app is using it. Check it, then try again.',
  'network': "Voice search could not reach the browser's speech service. Check the connection and try again.",
  'no-speech': 'Nothing was heard. Check the microphone, then try again.',
  'language-not-supported': 'The browser does not support this voice language. Choose another one.',
};

final _ws = RegExp(r'\s+');

/// The words heard so far (each result's best guess) as one line.
String joinHeard(List<String> results) => results.join().replaceAll(_ws, ' ').trim();
