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
    this.defaultMode = SearchMode.fast,
    this.defaultDepth = AnalysisDepth.standard,
    this.speechLanguage = 'auto',
    this.keepModelsMinutes = 15,
    this.memoryLimitGb = 0,
    this.proxyPreview = true,
    this.cellularDownloads = false,
    this.exactResults = false,
    this.logLevel = 'info',
    this.developerMode = false,
    this.libraryView = LibraryView.all,
    this.cloudServer = defaultCloudServer,
    this.libraryLayout = FileLayout.large,
    this.cloudLayout = FileLayout.large,
    this.cloudUploadFolder = defaultUploadFolder,
    this.cloudUploadFolderId,
    this.cloudFolder = true,
    this.manualModels = false,
    this.autoInstalled = const [],
    this.recentSearches = const [],
    this.savedSearches = const [],
    this.localAi,
    this.localProcessing,
    this.pipeline = const {},
    this.extra = const {},
  });

  factory AppSettings.fromJson(JsonMap j) {
    final active = asJsonMap(j['active_models']);
    const known = {
      'theme', 'active_models', 'onnx_provider', 'threads', 'gpu_layers', 'auto_index', 'default_mode', //
      'log_level',
      'pipeline',
      'cellular_downloads',
      'auto_analyze', // retired: imports are always analysed (auto_index too)
      'default_depth',
      'speech_language',
      'keep_models_minutes',
      'proxy_preview',
      'memory_limit_gb',
      'exact_results',
      'developer_mode',
      'library_view',
      'cloud_server',
      'library_layout',
      'cloud_layout',
      'cloud_upload_folder',
      'cloud_upload_folder_id',
      'manual_models',
      'auto_installed',
      'local_ai', // retired: on-device work starts off for everyone (device_ai)
      'local_processing',
      'device_ai',
      'device_processing',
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
      defaultMode: SearchMode.values.asNameMap()[j['default_mode']] ?? SearchMode.fast,
      defaultDepth: AnalysisDepth.parse(j['default_depth'] as String?),
      speechLanguage: j['speech_language'] as String? ?? 'auto',
      keepModelsMinutes: asIntOr(j['keep_models_minutes'], 15),
      memoryLimitGb: asIntOr(j['memory_limit_gb'], 0),
      proxyPreview: asBoolOr(j['proxy_preview'], true),
      cellularDownloads: asBoolOr(j['cellular_downloads'], false),
      exactResults: asBoolOr(j['exact_results'], false),
      logLevel: j['log_level'] as String? ?? 'info',
      developerMode: asBoolOr(j['developer_mode'], false),
      libraryView: LibraryView.values.asNameMap()[j['library_view']] ?? LibraryView.all,
      cloudServer: _cloudServerOf(j['cloud_server']),
      libraryLayout: FileLayout.values.asNameMap()[j['library_layout']] ?? FileLayout.large,
      cloudLayout: FileLayout.values.asNameMap()[j['cloud_layout']] ?? FileLayout.large,
      cloudUploadFolder: asStringOrNull(j['cloud_upload_folder']) ?? defaultUploadFolder,
      cloudUploadFolderId: j['cloud_upload_folder_id'] is num ? (j['cloud_upload_folder_id'] as num).toInt() : null,
      cloudFolder: j['cloud_folder'] != false,
      manualModels: asBoolOr(j['manual_models'], false),
      recentSearches: [for (final q in j['recent_searches'] as List? ?? const []) ?asStringOrNull(q)],
      savedSearches: [for (final q in j['saved_searches'] as List? ?? const []) ?asStringOrNull(q)],
      autoInstalled: [
        for (final id in asJsonList(j['auto_installed']))
          if (id is String) id,
      ],
      localAi: j['device_ai'] is bool ? j['device_ai'] as bool : null,
      localProcessing: j['device_processing'] is bool ? j['device_processing'] as bool : null,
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
  final SearchMode defaultMode;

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

  /// Phones and tablets: model downloads may use mobile data (Wi-Fi only by default).
  final bool cellularDownloads;

  /// Turn off the near-lossless memory savers the engine uses on 8 GB machines,
  /// so results are bit-identical to the full-precision path.
  final bool exactResults;
  final String logLevel;

  /// Shows the technical parts: models, engine logs and advanced settings (turned on by
  /// searching the settings for "ems developer").
  final bool developerMode;

  /// The library as one grid of every file, or by the folders the files live in.
  final LibraryView libraryView;

  /// The Easy MAM Cloud server signed in to (its public address).
  final String cloudServer;

  /// How the library and the cloud show their files.
  final FileLayout libraryLayout;
  final FileLayout cloudLayout;

  /// The cloud folder uploads go to when none is chosen (watched folders get their own
  /// folder inside it). Its id once chosen from the server's folders; by name otherwise
  /// (made when missing).
  final String cloudUploadFolder;
  final int? cloudUploadFolderId;

  /// "Easy MAM Cloud" in Finder (Locations) and the Files app while signed in.
  final bool cloudFolder;

  static const defaultUploadFolder = 'Uploads from Easy MAM AI';

  /// Easy MAM Cloud's API.
  static const defaultCloudServer = 'https://mamapi.easymediasuitecloud.com';

  /// The test server used before the API had its address: kept settings move to the API.
  static const _retiredCloudServer = 'https://catherine-retail-happened-canberra.trycloudflare.com';

  static String _cloudServerOf(Object? stored) {
    final s = asStringOrNull(stored);
    return s == null || s.isEmpty || s == _retiredCloudServer ? defaultCloudServer : s;
  }

  /// Models were chosen by hand (developer mode): automatic setup leaves them alone.
  final bool manualModels;

  /// Models the automatic setup installed (it may remove them when no longer needed).
  final List<String> autoInstalled;

  /// The last searches (newest first), offered under the search field.
  final List<String> recentSearches;

  /// Searches the user saved.
  final List<String> savedSearches;

  /// On-device AI: models downloaded, videos indexed and described, searched here. Off
  /// unless turned on in Settings (null: never chosen).
  final bool? localAi;

  /// On-device processing: thumbnails and proxies made on this device.
  final bool? localProcessing;

  /// The app works fully in the cloud, as the web does, unless one is turned on.
  bool get localAiOn => localAi ?? false;
  bool get localProcessingOn => localProcessing ?? false;

  /// The library of files on this device is shown (with either local feature on).
  bool get localLibrary => localAiOn || localProcessingOn;

  /// Overrides merged over config/pipeline.defaults.json.
  final JsonMap pipeline;
  final JsonMap extra;

  AppSettings copyWith({
    ThemeMode? themeMode,
    Map<ModelRole, String>? activeModels,
    String? onnxProvider,
    int? threads,
    int? Function()? gpuLayers,
    SearchMode? defaultMode,
    AnalysisDepth? defaultDepth,
    String? speechLanguage,
    int? keepModelsMinutes,
    int? memoryLimitGb,
    bool? proxyPreview,
    bool? cellularDownloads,
    bool? exactResults,
    String? logLevel,
    bool? developerMode,
    LibraryView? libraryView,
    String? cloudServer,
    FileLayout? libraryLayout,
    FileLayout? cloudLayout,
    String? cloudUploadFolder,
    int? Function()? cloudUploadFolderId,
    bool? cloudFolder,
    bool? manualModels,
    List<String>? autoInstalled,
    List<String>? recentSearches,
    List<String>? savedSearches,
    bool? localAi,
    bool? localProcessing,
    JsonMap? pipeline,
    JsonMap? extra,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    activeModels: activeModels ?? this.activeModels,
    onnxProvider: onnxProvider ?? this.onnxProvider,
    threads: threads ?? this.threads,
    gpuLayers: gpuLayers != null ? gpuLayers() : this.gpuLayers,
    defaultMode: defaultMode ?? this.defaultMode,
    defaultDepth: defaultDepth ?? this.defaultDepth,
    speechLanguage: speechLanguage ?? this.speechLanguage,
    keepModelsMinutes: keepModelsMinutes ?? this.keepModelsMinutes,
    memoryLimitGb: memoryLimitGb ?? this.memoryLimitGb,
    proxyPreview: proxyPreview ?? this.proxyPreview,
    cellularDownloads: cellularDownloads ?? this.cellularDownloads,
    exactResults: exactResults ?? this.exactResults,
    logLevel: logLevel ?? this.logLevel,
    developerMode: developerMode ?? this.developerMode,
    libraryView: libraryView ?? this.libraryView,
    cloudServer: cloudServer ?? this.cloudServer,
    libraryLayout: libraryLayout ?? this.libraryLayout,
    cloudLayout: cloudLayout ?? this.cloudLayout,
    cloudUploadFolder: cloudUploadFolder ?? this.cloudUploadFolder,
    cloudUploadFolderId: cloudUploadFolderId != null ? cloudUploadFolderId() : this.cloudUploadFolderId,
    cloudFolder: cloudFolder ?? this.cloudFolder,
    manualModels: manualModels ?? this.manualModels,
    autoInstalled: autoInstalled ?? this.autoInstalled,
    recentSearches: recentSearches ?? this.recentSearches,
    savedSearches: savedSearches ?? this.savedSearches,
    localAi: localAi ?? this.localAi,
    localProcessing: localProcessing ?? this.localProcessing,
    pipeline: pipeline ?? this.pipeline,
    extra: extra ?? this.extra,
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
    'default_mode': defaultMode.name,
    'default_depth': defaultDepth.name,
    'speech_language': speechLanguage,
    'keep_models_minutes': keepModelsMinutes,
    'memory_limit_gb': memoryLimitGb,
    'proxy_preview': proxyPreview,
    'cellular_downloads': cellularDownloads,
    'exact_results': exactResults,
    'log_level': logLevel,
    'developer_mode': developerMode,
    'library_view': libraryView.name,
    'cloud_server': cloudServer,
    'library_layout': libraryLayout.name,
    'cloud_layout': cloudLayout.name,
    'cloud_upload_folder': cloudUploadFolder,
    'cloud_upload_folder_id': ?cloudUploadFolderId,
    'cloud_folder': cloudFolder,
    'manual_models': manualModels,
    'auto_installed': autoInstalled,
    if (recentSearches.isNotEmpty) 'recent_searches': recentSearches,
    if (savedSearches.isNotEmpty) 'saved_searches': savedSearches,
    'device_ai': ?localAi,
    'device_processing': ?localProcessing,
    'pipeline': pipeline,
  };
}

enum LibraryView { all, folders }

/// How a list of files is shown, as in the Files app: large icons (cards with their status),
/// small icons, or a list.
enum FileLayout { large, small, list, wall, filmstrip }
