import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/json.dart';
import '../../domain/entities/app_settings.dart';

/// Bytes the app keeps on this device: AI models, thumbnails and analysis data (the
/// media itself stays where it is).
final storageUsageProvider = FutureProvider.autoDispose<int>((ref) {
  final root = ref.watch(appPathsProvider).root.path;
  return Isolate.run(() {
    var total = 0;
    try {
      for (final e in Directory(root).listSync(recursive: true, followLinks: false)) {
        if (e is File) total += e.lengthSync();
      }
    } on FileSystemException {
      // Partly unreadable: report what was counted.
    }
    return total;
  });
});

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.read(bootstrapProvider).settings;

  JsonMap get _defaults => ref.read(bootstrapProvider).pipelineDefaults;

  Future<void> update(AppSettings Function(AppSettings current) change) async {
    state = change(state);
    await ref.read(settingsRepositoryProvider).save(state);
  }

  /// Effective pipeline value (user override or default) at a dotted path.
  Object? pipelineValue(String path) => jsonPath(deepMerge(_defaults, state.pipeline), path);

  Future<void> setPipelineValue(String path, Object? value) =>
      update((s) => s.copyWith(pipeline: withJsonPath(s.pipeline, path, value)));

  /// Restore defaults but keep the selected models (and how they were chosen) and
  /// developer mode.
  Future<void> resetToDefaults() => update(
    (s) => AppSettings(
      activeModels: s.activeModels,
      manualModels: s.manualModels,
      autoInstalled: s.autoInstalled,
      developerMode: s.developerMode,
      libraryView: s.libraryView,
    ),
  );
}
