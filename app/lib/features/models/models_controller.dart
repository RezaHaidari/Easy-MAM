import 'package:emai_engine/emai_engine.dart' show EngineConfig, ModelValidationReport;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/engine_config_builder.dart';
import '../../app/providers.dart';
import '../../core/formatters.dart';
import '../../domain/entities/activity.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../domain/repositories/model_repository.dart';
import '../activity/activity_controller.dart';
import '../settings/settings_controller.dart';

class ModelsState {
  const ModelsState({
    required this.catalog,
    required this.installed,
    this.downloads = const {},
    this.errors = const {},
    this.validations = const {},
  });

  final List<ModelDescriptor> catalog;

  /// Installed model folders by id.
  final Map<String, String> installed;
  final Map<String, DownloadProgress> downloads;
  final Map<String, String> errors;
  final Map<String, ModelValidationReport> validations;

  bool isInstalled(ModelDescriptor m) => m.isBuiltin || installed.containsKey(m.id);
  List<ModelDescriptor> forRole(ModelRole role) => catalog.where((m) => m.role == role).toList();

  ModelsState copyWith({
    List<ModelDescriptor>? catalog,
    Map<String, String>? installed,
    Map<String, DownloadProgress>? downloads,
    Map<String, String>? errors,
    Map<String, ModelValidationReport>? validations,
  }) => ModelsState(
    catalog: catalog ?? this.catalog,
    installed: installed ?? this.installed,
    downloads: downloads ?? this.downloads,
    errors: errors ?? this.errors,
    validations: validations ?? this.validations,
  );
}

final modelsProvider = NotifierProvider<ModelsController, ModelsState>(ModelsController.new);

class ModelsController extends Notifier<ModelsState> {
  final _cancels = <String, CancelSignal>{};

  @override
  ModelsState build() {
    final boot = ref.read(bootstrapProvider);
    return ModelsState(catalog: boot.catalog, installed: boot.installedModels);
  }

  ModelRepository get _repo => ref.read(modelRepositoryProvider);

  Future<void> refresh() async {
    final catalog = await _repo.catalog();
    final installed = await _repo.installed();
    state = state.copyWith(catalog: catalog, installed: installed);
  }

  /// [activate]: the first model of its role becomes active (automatic setup activates
  /// its own choices).
  Future<void> download(ModelDescriptor model, {bool activate = true}) async {
    if (state.downloads.containsKey(model.id)) return;
    // Phones and tablets: check the room first (models are large and storage is tight).
    final free = await ref.read(platformServicesProvider).freeDiskSpace();
    if (!ref.mounted) return;
    final needed = (model.sizeBytes * 1.1).round(); // staging and headroom
    if (free != null && model.sizeBytes > 0 && free < needed) {
      state = state.copyWith(
        errors: {...state.errors, model.id: 'not_enough_space:${formatBytes(needed)}:${formatBytes(free)}'},
      );
      return;
    }
    final cancel = CancelSignal();
    _cancels[model.id] = cancel;
    state = state.copyWith(
      downloads: {...state.downloads, model.id: const DownloadProgress(0, 0)},
      errors: {...state.errors}..remove(model.id),
    );
    final activity =
        ref
            .read(activityProvider.notifier)
            .start(
              ActivityKind.download,
              model.name,
              context: {'Model': model.id, 'Files': '${model.files.length}', 'Size': formatBytes(model.sizeBytes)},
            )
          ..progress('downloading', 0);
    for (final f in model.files) {
      activity.log(LogLevel.info, '${f.path} ← ${f.url}');
    }
    try {
      await _repo.install(
        model,
        cancel: cancel,
        onProgress: (p) {
          if (!ref.mounted) return;
          state = state.copyWith(downloads: {...state.downloads, model.id: p});
          final total = p.totalBytes > 0 ? ' / ${formatBytes(p.totalBytes)}' : '';
          activity.progress(
            'downloading',
            p.fraction ?? 0,
            detail: '${formatBytes(p.receivedBytes)}$total${p.file.isEmpty ? '' : ' · ${p.file}'}',
          );
        },
      );
      await refresh();
      activity.succeed(summary: 'Installed ${model.name}');
      // First model of its role becomes active automatically.
      final settings = ref.read(settingsProvider);
      if (activate && settings.activeModels[model.role] == null) {
        await ref.read(settingsProvider.notifier).update((s) => s.withActiveModel(model.role, model.id));
      }
    } catch (e) {
      if (cancel.isCancelled) {
        activity.cancelled();
      } else {
        activity.fail('download', e.toString());
        state = state.copyWith(errors: {...state.errors, model.id: e.toString()});
      }
    } finally {
      _cancels.remove(model.id);
      if (ref.mounted) state = state.copyWith(downloads: {...state.downloads}..remove(model.id));
    }
  }

  void cancelDownload(String id) => _cancels[id]?.cancel();

  /// Chosen by hand (developer mode): automatic setup no longer changes the models.
  Future<void> activate(ModelDescriptor model) => ref
      .read(settingsProvider.notifier)
      .update((s) => s.withActiveModel(model.role, model.id).copyWith(manualModels: true));

  Future<void> deactivate(ModelRole role) =>
      ref.read(settingsProvider.notifier).update((s) => s.withActiveModel(role, null).copyWith(manualModels: true));

  Future<void> remove(ModelDescriptor model) async {
    await _repo.remove(model.id);
    final settings = ref.read(settingsProvider);
    if (settings.activeModels[model.role] == model.id) {
      await ref.read(settingsProvider.notifier).update((s) => s.withActiveModel(model.role, null));
    }
    await refresh();
  }

  Future<ModelDescriptor> addFolder(String dir) async {
    final model = await _repo.addFolder(dir);
    await refresh();
    return model;
  }

  Future<void> validate(ModelDescriptor model) async {
    final dir = state.installed[model.id];
    if (dir == null) return;
    final report = await ref.read(analysisEngineProvider).validateModel(dir);
    state = state.copyWith(validations: {...state.validations, model.id: report});
  }
}

final engineConfigBuilderProvider = Provider<EngineConfigBuilder>((ref) {
  final boot = ref.watch(bootstrapProvider);
  final models = ref.watch(modelsProvider);
  return EngineConfigBuilder(
    paths: boot.paths,
    pipelineDefaults: boot.pipelineDefaults,
    catalog: models.catalog,
    installed: models.installed,
    memoryLimitBytes: ref.watch(deviceMemoryLimitProvider),
  );
});

/// The model actually in use for a role (null if none is installed).
final activeModelProvider = Provider.family<ModelDescriptor?, ModelRole>((ref, role) {
  final id = ref.watch(engineConfigBuilderProvider).activeModel(ref.watch(settingsProvider), role);
  if (id == null) return null;
  return ref.watch(modelsProvider).catalog.where((m) => m.id == id).firstOrNull;
});

final engineConfigProvider = Provider<EngineConfig>(
  (ref) => ref.watch(engineConfigBuilderProvider).build(ref.watch(settingsProvider)),
);

/// Keeps the native engine's configuration in sync with settings and models.
final engineSyncProvider = Provider<void>((ref) {
  ref.listen<EngineConfig>(engineConfigProvider, (previous, next) {
    ref.read(analysisEngineProvider).configure(next).ignore();
  }, fireImmediately: true);
});
