import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/json.dart';
import '../../domain/entities/app_settings.dart';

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

  /// Restore defaults but keep the selected models.
  Future<void> resetToDefaults() => update((s) => AppSettings(activeModels: s.activeModels));
}
