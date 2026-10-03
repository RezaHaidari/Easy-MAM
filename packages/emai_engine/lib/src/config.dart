import 'json.dart';

/// How loaded models and caches use memory (see docs/configuration.md).
class MemoryOptions {
  const MemoryOptions({
    this.keepWarmSec = 900,
    this.contextIdleSec = 60,
    this.budgetMb = 0,
    this.indexCacheMb = 256,
    this.onnxCpuArena = false,
    this.exclusiveModels,
    this.nearLossless,
  });

  /// Unload a model after this long unused (0 = keep loaded).
  final int keepWarmSec;

  /// Release a model's working buffers (VLM context) after this long unused.
  final int contextIdleSec;

  /// Loaded-model budget: 0 = 60% of RAM, negative = unlimited.
  final int budgetMb;
  final int indexCacheMb;
  final bool onnxCpuArena;

  /// Unload idle models before loading another; null = automatic (on at 16 GB or less).
  final bool? exclusiveModels;

  /// Near-lossless savers (8-bit KV cache, fp16 text encoder, reusable prompt prefix);
  /// null = automatic (on at 8 GB or less), false = exact results.
  final bool? nearLossless;

  JsonMap toJson() => {
    'keep_warm_sec': keepWarmSec,
    'context_idle_sec': contextIdleSec,
    'budget_mb': budgetMb,
    'index_cache_mb': indexCacheMb,
    'onnx_cpu_arena': onnxCpuArena,
    'exclusive_models': ?exclusiveModels,
    'near_lossless': ?nearLossless,
  };
}

/// Hardware/runtime options shared by all backends.
class RuntimeOptions {
  const RuntimeOptions({
    this.onnxProviders = const ['auto'],
    this.onnxThreads = 0,
    this.llamaThreads = 0,
    this.llamaGpuLayers,
    this.memory = const MemoryOptions(),
  });

  /// ONNX Runtime execution providers in priority order: `auto`, `cpu`, `cuda`,
  /// `tensorrt`, `dml`, `coreml`, `openvino`, `qnn`, `xnnpack`, `webgpu`.
  final List<String> onnxProviders;
  final int onnxThreads;
  final int llamaThreads;

  /// Overrides the verifier model's `n_gpu_layers` (0 = CPU only, -1 = all).
  final int? llamaGpuLayers;
  final MemoryOptions memory;

  JsonMap toJson() => {
    'onnx_providers': onnxProviders,
    'onnx_threads': onnxThreads,
    'llama_threads': llamaThreads,
    if (llamaGpuLayers != null) 'llama_gpu_layers': llamaGpuLayers,
    'memory': memory.toJson(),
  };
}

/// Active model per role. Each value is a model folder path (containing
/// model.json) or an inline spec map such as `{'backend': 'histogram'}`.
class ModelSelection {
  const ModelSelection({this.frameEncoder, this.shotDetector, this.verifier, this.transcriber, this.segmenter});
  final Object? frameEncoder;
  final Object? shotDetector;

  /// Vision-language model: verifies search results and describes scenes.
  final Object? verifier;

  /// Speech-to-text model for the transcript.
  final Object? transcriber;

  /// Promptable segmentation (SAM 2) for object masks in images.
  final Object? segmenter;

  JsonMap toJson() => {
    'frame_encoder': frameEncoder,
    if (shotDetector != null) 'shot_detector': shotDetector,
    'verifier': verifier,
    'transcriber': transcriber,
    'segmenter': segmenter,
  };
}

/// Configuration passed to the native engine (see docs/configuration.md).
class EngineConfig {
  const EngineConfig({
    required this.cacheDir,
    this.resourcesDir,
    this.logLevel = 'info',
    this.runtime = const RuntimeOptions(),
    this.models = const ModelSelection(),
    this.pipeline = const {},
  });

  final String cacheDir;

  /// Folder with prompt files (config/ in the repository, bundled as app assets).
  final String? resourcesDir;
  final String logLevel;
  final RuntimeOptions runtime;
  final ModelSelection models;

  /// Pipeline parameters (same schema as config/pipeline.defaults.json).
  final JsonMap pipeline;

  JsonMap toJson() => {
    'cache_dir': cacheDir,
    if (resourcesDir != null) 'resources_dir': resourcesDir,
    'log_level': logLevel,
    'runtime': runtime.toJson(),
    'models': models.toJson(),
    'pipeline': pipeline,
  };
}

class IndexRequest {
  const IndexRequest({
    required this.video,
    this.key,
    this.force = false,
    this.rebuildProxy = false,
    this.pipeline = const {},
  });
  final String video;

  /// The media's cache key ([EmaiEngine.mediaKey]) when known: the file is then not read
  /// to identify it. Media without a file of its own (a Photos asset) can use any stable key.
  final String? key;
  final bool force;

  /// Build the proxy again even if one with the current settings exists.
  final bool rebuildProxy;
  final JsonMap pipeline;
  JsonMap toJson() => {
    'video': video,
    if (key != null) 'key': key,
    'force': force,
    if (rebuildProxy) 'rebuild_proxy': true,
    if (pipeline.isNotEmpty) 'pipeline': pipeline,
  };
}

class QueryRequest {
  const QueryRequest({required this.video, required this.query, this.key, this.verify, this.pipeline = const {}});
  final String video;

  /// The media's cache key ([EmaiEngine.mediaKey]) when known: the file is then not read
  /// to identify it. Media without a file of its own (a Photos asset) can use any stable key.
  final String? key;

  /// Free text; alternative phrasings can be separated with `|`.
  final String query;

  /// Run VLM verification ("Accurate" mode). Null uses the pipeline default.
  final bool? verify;
  final JsonMap pipeline;
  JsonMap toJson() => {
    'video': video,
    if (key != null) 'key': key,
    'query': query,
    if (verify != null) 'verify': verify,
    if (pipeline.isNotEmpty) 'pipeline': pipeline,
  };
}

/// How finely a video is described: `quick` (few long windows, one frame),
/// `standard` (per shot) or `deep` (short windows, more frames).
enum AnalysisDepth {
  quick,
  standard,
  deep;

  static AnalysisDepth parse(String? name) =>
      AnalysisDepth.values.firstWhere((d) => d.name == name, orElse: () => AnalysisDepth.standard);
}

/// Stages of the "describe everything" analysis.
enum AnalysisStage { tags, speech, scenes }

/// Analysis of a still image (see `emai_analyze_image`).
class AnalyzeImageRequest {
  const AnalyzeImageRequest({required this.image, this.key, this.depth = AnalysisDepth.standard, this.force = false});
  final String image;

  /// The media's cache key ([EmaiEngine.mediaKey]) when known: the file is then not read
  /// to identify it. Media without a file of its own (a Photos asset) can use any stable key.
  final String? key;
  final AnalysisDepth depth;

  /// Recompute the embedding even when it is cached.
  final bool force;

  JsonMap toJson() => {'image': image, if (key != null) 'key': key, 'depth': depth.name, if (force) 'force': true};
}

class AnalyzeRequest {
  const AnalyzeRequest({
    required this.video,
    this.key,
    this.depth = AnalysisDepth.standard,
    this.stages,
    this.language,
    this.pipeline = const {},
  });
  final String video;

  /// The media's cache key ([EmaiEngine.mediaKey]) when known: the file is then not read
  /// to identify it. Media without a file of its own (a Photos asset) can use any stable key.
  final String? key;
  final AnalysisDepth depth;

  /// Null runs every stage.
  final List<AnalysisStage>? stages;

  /// Speech language (ISO code) or `auto`; null uses the pipeline default.
  final String? language;
  final JsonMap pipeline;

  JsonMap toJson() => {
    'video': video,
    if (key != null) 'key': key,
    'depth': depth.name,
    if (stages != null) 'stages': [for (final s in stages!) s.name],
    if (language != null) 'language': language,
    if (pipeline.isNotEmpty) 'pipeline': pipeline,
  };
}

class SearchRequest {
  const SearchRequest({
    required this.query,
    this.videos,
    this.keys = const {},
    this.kinds,
    this.visual = true,
    this.lexical = true,
    this.all = false,
    this.limit = 100,
    this.minScore = 0.05,
  });

  /// Free text; alternatives can be separated with `|`.
  final String query;

  /// Videos to search; null searches every video in the engine cache that still exists.
  final List<String>? videos;

  /// Every analysed or indexed file in the engine cache, without checking the files (hits
  /// carry their [SearchHit.key]; their paths are the ones recorded). Overrides [videos].
  final bool all;

  /// Cache keys of [videos] by path, where known: those files are not read at all.
  final Map<String, String> keys;

  /// Restrict to annotation kinds (`scene`, `speech`, `tag`, `safety`, `visual`).
  final List<String>? kinds;

  /// Also match the frame embeddings (finds moments nobody described).
  final bool visual;

  /// Match the analyses' text (off when the caller searches the text itself).
  final bool lexical;
  final int limit;
  final double minScore;

  JsonMap toJson() => {
    'query': query,
    if (all) 'all': true,
    if (videos != null && !all)
      'videos': [
        for (final v in videos!)
          if (keys[v] case final k?) {'path': v, 'key': k} else v,
      ],
    if (kinds != null) 'kinds': kinds,
    'visual': visual,
    if (!lexical) 'lexical': false,
    'limit': limit,
    'min_score': minScore,
  };
}
