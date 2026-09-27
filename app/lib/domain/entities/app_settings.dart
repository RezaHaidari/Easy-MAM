import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:flutter/material.dart' show ThemeMode;

import '../../core/json.dart';
import 'model_descriptor.dart';
import 'search_label.dart';

/// User preferences, persisted as a human-editable settings.json.
/// Unknown keys are preserved so hand edits and newer versions survive a save.
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.activeModels = const {},
    this.onnxProvider = 'auto',
    this.threads = 0,
    this.gpuLayers,
    this.autoIndex = true,
    this.defaultMode = SearchMode.fast,
    this.autoAnalyze = true,
    this.defaultDepth = AnalysisDepth.standard,
    this.speechLanguage = 'auto',
    this.keepModelsMinutes = 15,
    this.memoryLimitGb = 0,
    this.proxyPreview = true,
    this.exactResults = false,
    this.logLevel = 'info',
    this.pipeline = const {},
    this.extra = const {},
  });

  factory AppSettings.fromJson(JsonMap j) {
    final active = asJsonMap(j['active_models']);
    const known = {
      'theme', 'active_models', 'onnx_provider', 'threads', 'gpu_layers', 'auto_index', 'default_mode', //
      'log_level',
      'pipeline',
      'auto_analyze',
      'default_depth',
      'speech_language',
      'keep_models_minutes',
      'proxy_preview',
      'memory_limit_gb',
      'exact_results',
    };
    return AppSettings(
      themeMode: ThemeMode.values.asNameMap()[j['theme']] ?? ThemeMode.system,
      activeModels: {
        for (final role in ModelRole.values)
          if (active[role.id] is String) role: active[role.id] as String,
      },
      onnxProvider: j['onnx_provider'] as String? ?? 'auto',
      threads: asIntOr(j['threads'], 0),
      gpuLayers: j['gpu_layers'] is num ? (j['gpu_layers'] as num).toInt() : null,
      autoIndex: asBoolOr(j['auto_index'], true),
      defaultMode: SearchMode.values.asNameMap()[j['default_mode']] ?? SearchMode.fast,
      autoAnalyze: asBoolOr(j['auto_analyze'], true),
      defaultDepth: AnalysisDepth.parse(j['default_depth'] as String?),
      speechLanguage: j['speech_language'] as String? ?? 'auto',
      keepModelsMinutes: asIntOr(j['keep_models_minutes'], 15),
      memoryLimitGb: asIntOr(j['memory_limit_gb'], 0),
      proxyPreview: asBoolOr(j['proxy_preview'], true),
      exactResults: asBoolOr(j['exact_results'], false),
      logLevel: j['log_level'] as String? ?? 'info',
      pipeline: asJsonMap(j['pipeline']),
      extra: Map.fromEntries(j.entries.where((e) => !known.contains(e.key))),
    );
  }

  final ThemeMode themeMode;

  /// Active model id per role (absent = none selected).
  final Map<ModelRole, String> activeModels;

  /// ONNX Runtime provider: auto | cpu | cuda | dml | coreml | openvino.
  final String onnxProvider;
  final int threads;

  /// Verifier GPU layers: null = model default, 0 = CPU only.
  final int? gpuLayers;
  final bool autoIndex;
  final SearchMode defaultMode;

  /// Extract the video script (scenes, speech, tags) right after indexing.
  final bool autoAnalyze;

  /// Analysis depth for newly added videos (each video can override it).
  final AnalysisDepth defaultDepth;

  /// Spoken language (ISO 639-1) or `auto`.
  final String speechLanguage;

  /// Keep idle models loaded (ready to start instantly) this long; 0 = until the app closes.
  final int keepModelsMinutes;

  /// Memory models may use together before idle ones are unloaded; 0 = automatic.
  final int memoryLimitGb;

  /// Play the proxy (instead of the original) in the workspace.
  final bool proxyPreview;

  /// Turn off the near-lossless memory savers the engine uses on 8 GB machines,
  /// so results are bit-identical to the full-precision path.
  final bool exactResults;
  final String logLevel;

  /// Overrides merged over config/pipeline.defaults.json.
  final JsonMap pipeline;
  final JsonMap extra;

  AppSettings copyWith({
    ThemeMode? themeMode,
    Map<ModelRole, String>? activeModels,
    String? onnxProvider,
    int? threads,
    int? Function()? gpuLayers,
    bool? autoIndex,
    SearchMode? defaultMode,
    bool? autoAnalyze,
    AnalysisDepth? defaultDepth,
    String? speechLanguage,
    int? keepModelsMinutes,
    int? memoryLimitGb,
    bool? proxyPreview,
    bool? exactResults,
    String? logLevel,
    JsonMap? pipeline,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    activeModels: activeModels ?? this.activeModels,
    onnxProvider: onnxProvider ?? this.onnxProvider,
    threads: threads ?? this.threads,
    gpuLayers: gpuLayers != null ? gpuLayers() : this.gpuLayers,
    autoIndex: autoIndex ?? this.autoIndex,
    defaultMode: defaultMode ?? this.defaultMode,
    autoAnalyze: autoAnalyze ?? this.autoAnalyze,
    defaultDepth: defaultDepth ?? this.defaultDepth,
    speechLanguage: speechLanguage ?? this.speechLanguage,
    keepModelsMinutes: keepModelsMinutes ?? this.keepModelsMinutes,
    memoryLimitGb: memoryLimitGb ?? this.memoryLimitGb,
    proxyPreview: proxyPreview ?? this.proxyPreview,
    exactResults: exactResults ?? this.exactResults,
    logLevel: logLevel ?? this.logLevel,
    pipeline: pipeline ?? this.pipeline,
    extra: extra,
  );

  AppSettings withActiveModel(ModelRole role, String? id) {
    final next = {...activeModels};
    if (id == null) {
      next.remove(role);
    } else {
      next[role] = id;
    }
    return copyWith(activeModels: next);
  }

  JsonMap toJson() => {
    ...extra,
    'theme': themeMode.name,
    'active_models': {for (final e in activeModels.entries) e.key.id: e.value},
    'onnx_provider': onnxProvider,
    'threads': threads,
    if (gpuLayers != null) 'gpu_layers': gpuLayers,
    'auto_index': autoIndex,
    'default_mode': defaultMode.name,
    'auto_analyze': autoAnalyze,
    'default_depth': defaultDepth.name,
    'speech_language': speechLanguage,
    'keep_models_minutes': keepModelsMinutes,
    'memory_limit_gb': memoryLimitGb,
    'proxy_preview': proxyPreview,
    'exact_results': exactResults,
    'log_level': logLevel,
    'pipeline': pipeline,
  };
}
