// The web's lib/ai/hooks.ts as providers: whether on-device AI is on and each kind ready,
// the reader's language, a text's detected language and a translation.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../platform/local_ai.dart';
import '../../platform/local_ai_engine.dart';
import '../library/library_controller.dart';
import '../models/models_controller.dart';
import '../settings/settings_controller.dart';
import 'ai_run.dart';
import 'logic/text.dart';

/// On-device AI is on (Settings): the features still need the models on this device.
final aiEnabledProvider = Provider<bool>((ref) => ref.watch(settingsProvider.select((s) => s.localAiOn)));

/// The runner every AI feature uses (on [localAiProvider], in the reader's language).
final aiRunProvider = Provider<AiRun>(
  (ref) => AiRun(ref.watch(localAiProvider), target: () => ref.read(targetLanguageProvider)),
);

/// Availability of [AiKind] as the engine reports it, asked again when models are installed
/// or downloads start and end.
final _aiProbeProvider = FutureProvider.family<LocalAiAvailability, AiKind>((ref, kind) {
  ref.watch(modelsProvider.select((m) => '${m.installed.keys.join(',')}|${m.downloads.keys.join(',')}'));
  return probe(ref.watch(localAiProvider), kind);
});

/// Availability of [AiKind] here: `absent` when on-device AI is off, `checking` until known
/// (the web's `useAiStatus`).
final aiStatusProvider = Provider.family<AiStatus, AiKind>((ref, kind) {
  if (!ref.watch(aiEnabledProvider)) return AiStatus.absent;
  final probe = ref.watch(_aiProbeProvider(kind));
  return switch (probe.value) {
    final a? => aiStatusOf(a),
    null => probe.hasError ? AiStatus.unavailable : AiStatus.checking,
  };
});

/// Asks the engine again (after a model was installed from Settings).
void recheckAi(WidgetRef ref) {
  for (final kind in AiKind.values) {
    ref.invalidate(_aiProbeProvider(kind));
  }
}

/// True when the model can be used now, or once it is set up in Settings.
bool usable(AiStatus status) =>
    status == AiStatus.available || status == AiStatus.downloadable || status == AiStatus.downloading;

/// The web's `useAiUsable`.
final aiUsableProvider = Provider.family<bool, AiKind>((ref, kind) => usable(ref.watch(aiStatusProvider(kind))));

/// Already on this device (the web's `useAiReady`): for optional upgrades, which never start
/// a download.
final aiReadyProvider = Provider.family<bool, AiKind>(
  (ref, kind) => ref.watch(aiStatusProvider(kind)) == AiStatus.available,
);

// ---------------------------------------------------------------- The reader's language

/// Where the language choice is kept (the library's preferences; replaced in tests).
class AiPrefs {
  const AiPrefs({required this.read, required this.write});
  final Object? Function(String key) read;
  final void Function(String key, Object? value) write;
}

final aiPrefsProvider = Provider<AiPrefs>((ref) {
  final store = ref.read(libraryProvider).store;
  return AiPrefs(read: store.readPref, write: store.writePref);
});

/// The language chosen for translations and summaries ('' for the device's) and the last
/// four picks (the web's workspace `aiTargetLang` and `aiRecentLangs`).
class AiLanguageChoice {
  const AiLanguageChoice({this.chosen = '', this.recent = const []});
  final String chosen;
  final List<String> recent;

  /// The reader's language: chosen once, else the device's.
  String get target => baseLanguage(chosen).isNotEmpty ? baseLanguage(chosen) : browserLanguage();
}

final aiLanguageProvider = NotifierProvider<AiLanguage, AiLanguageChoice>(AiLanguage.new);

class AiLanguage extends Notifier<AiLanguageChoice> {
  static const key = 'ai.language';

  @override
  AiLanguageChoice build() {
    final raw = ref.read(aiPrefsProvider).read(key);
    if (raw is! Map) return const AiLanguageChoice();
    return AiLanguageChoice(
      chosen: raw['target'] is String ? raw['target'] as String : '',
      recent: [if (raw['recent'] is List) ...(raw['recent'] as List).whereType<String>()],
    );
  }

  /// Remembers [lang] as the reader's language (the device's own is kept as '').
  void set(String lang) {
    final code = baseLanguage(lang);
    state = AiLanguageChoice(
      chosen: code == browserLanguage() ? '' : code,
      recent: [code, ...state.recent.where((l) => l != code)].take(4).toList(),
    );
    ref.read(aiPrefsProvider).write(key, {'target': state.chosen, 'recent': state.recent});
  }
}

/// The reader's language for translations and summaries (base code).
final targetLanguageProvider = Provider<String>((ref) => ref.watch(aiLanguageProvider).target);

// ---------------------------------------------------------------- Detection and translation

/// The language of a text (the first 1 500 characters are the key), without setting anything
/// up: null while the detector is not ready, when unsure or when it failed.
final detectedLanguageProvider = FutureProvider.autoDispose.family<DetectedLanguage?, String>((ref, text) async {
  final sample = text.length > 1500 ? text.substring(0, 1500) : text;
  if (!ref.watch(aiReadyProvider(AiKind.detector)) || sample.trim().isEmpty) return null;
  try {
    return await ref.read(aiRunProvider).detectLanguage(sample);
  } on Object {
    return null;
  }
});

/// The language of [text] as [detectedLanguageProvider] knows it now: null while unknown or
/// unsure (pass the whole text; it is cut to the provider's key).
DetectedLanguage? watchDetectedLanguage(WidgetRef ref, String? text, {bool enabled = true}) {
  final t = text ?? '';
  if (!enabled || t.trim().isEmpty) return null;
  return ref.watch(detectedLanguageProvider(t.length > 1500 ? t.substring(0, 1500) : t)).value;
}

/// True when a text in [lang] should offer a translation for a reader of [target].
bool needsTranslation(String? lang, String target) => lang != null && lang.isNotEmpty && !sameLanguage(lang, target);

/// A translation (cached; errors are the provider's error).
final translatedProvider = FutureProvider.autoDispose.family<String, (String text, String from, String to)>((
  ref,
  args,
) {
  final abort = AiAbort();
  ref.onDispose(abort.abort);
  return ref.read(aiRunProvider).translate(args.$1, args.$2, args.$3, abort: abort);
});
