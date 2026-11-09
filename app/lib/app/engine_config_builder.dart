import 'package:emai_engine/emai_engine.dart';

import '../core/app_paths.dart';
import '../core/json.dart';
import '../domain/entities/app_settings.dart';
import '../domain/entities/model_descriptor.dart';

/// Translates user settings + installed models into the native engine's config.
class EngineConfigBuilder {
  const EngineConfigBuilder({
    required this.paths,
    required this.pipelineDefaults,
    required this.catalog,
    required this.installed,
    this.memoryLimitBytes,
  });

  final AppPaths paths;

  /// Memory the system lets the app use (phones and tablets); null on desktops.
  final int? memoryLimitBytes;
  final JsonMap pipelineDefaults;
  final List<ModelDescriptor> catalog;
  final Map<String, String> installed;

  /// The model id used for [role]: the user's choice if it is usable, otherwise
  /// the recommended (then any) installed model; built-ins always count as installed.
  String? activeModel(AppSettings settings, ModelRole role) {
    bool usable(String id) => installed.containsKey(id) || catalog.any((m) => m.id == id && m.isBuiltin);
    final chosen = settings.activeModels[role];
    if (chosen != null && usable(chosen)) return chosen;
    // Installed models that fit the device, the recommended one first.
    final recommended = recommendedModelId(catalog, role, memoryLimitBytes);
    int rank(ModelDescriptor m) => (m.id == recommended ? 2 : 0) + (m.fits(memoryLimitBytes) ? 1 : 0);
    final candidates = catalog.where((m) => m.role == role && usable(m.id)).toList()..sort((a, b) => rank(b) - rank(a));
    return candidates.firstOrNull?.id;
  }

  Object? _modelRef(AppSettings settings, ModelRole role) {
    final id = activeModel(settings, role);
    if (id == null) return null;
    final dir = installed[id];
    if (dir != null) return dir;
    final builtin = catalog.firstWhere((m) => m.id == id);
    return {'id': builtin.id, 'backend': builtin.backend, 'role': role.id, 'params': builtin.spec['params'] ?? {}};
  }

  EngineConfig build(AppSettings settings) {
    final provider = settings.onnxProvider;
    return EngineConfig(
      cacheDir: paths.cacheDir.path,
      resourcesDir: paths.resourcesDir.path,
      logLevel: settings.logLevel,
      runtime: RuntimeOptions(
        onnxProviders: provider == 'auto' ? const ['auto'] : [provider, 'cpu'],
        onnxThreads: settings.threads,
        llamaThreads: settings.threads,
        llamaGpuLayers: settings.gpuLayers,
        memory: MemoryOptions(
          keepWarmSec: settings.keepModelsMinutes * 60,
          budgetMb: settings.memoryLimitGb * 1024,
          // null lets the engine decide by installed memory
          nearLossless: settings.exactResults ? false : null,
        ),
      ),
      models: ModelSelection(
        frameEncoder: _modelRef(settings, ModelRole.frameEncoder),
        shotDetector: _modelRef(settings, ModelRole.shotDetector),
        verifier: _modelRef(settings, ModelRole.verifier),
        transcriber: _modelRef(settings, ModelRole.transcriber),
        segmenter: _modelRef(settings, ModelRole.segmenter),
      ),
      // No proxies without on-device processing (they are made while indexing).
      pipeline: settings.localProcessingOn
          ? deepMerge(pipelineDefaults, settings.pipeline)
          : withJsonPath(deepMerge(pipelineDefaults, settings.pipeline), 'indexing.proxy.enabled', false),
    );
  }
}
