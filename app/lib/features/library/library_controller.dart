import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../core/json.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../domain/entities/video_item.dart';
import '../../domain/services/analysis_engine.dart';
import '../../platform/background_work.dart';
import '../../platform/platform_services.dart';
import '../models/models_controller.dart';
import 'media_files.dart';
import 'sources_controller.dart';
import '../setup/setup_controller.dart';
import '../script/script_controller.dart';
import '../settings/settings_controller.dart';

const videoExtensions = {
  'mp4', 'mov', 'mkv', 'avi', 'webm', 'm4v', 'mpg', 'mpeg', 'wmv', 'flv', 'ts', 'mts', 'm2ts', '3gp', 'ogv', //
};

/// Images the engine reads, and photo formats converted for it (HEIC, RAW …).
const imageExtensions = {'jpg', 'jpeg', 'png', 'webp', 'tif', 'tiff', 'bmp', 'gif', ...convertedImageExtensions};

String _extension(String path) => p.extension(path).replaceFirst('.', '').toLowerCase();

bool isVideoPath(String path) => videoExtensions.contains(_extension(path));
bool isImagePath(String path) => imageExtensions.contains(_extension(path));
bool isMediaPath(String path) => isVideoPath(path) || isImagePath(path);

/// What an import found and added.
class ImportOutcome {
  const ImportOutcome({required this.found, required this.candidates, required this.added, required this.folders});

  /// Videos and images among the chosen files and inside the folders.
  final int found;

  /// Files considered (media or not).
  final int candidates;

  /// New items (already imported ones are skipped).
  final int added;

  /// Folders searched.
  final int folders;
}

/// Live progress of an indexing job.
class IndexProgress {
  const IndexProgress({required this.stage, required this.fraction});
  final String stage;
  final double fraction;
}

class LibraryState {
  const LibraryState({
    required this.videos,
    this.progress = const {},
    this.failed = const {},
    this.analysis = const {},
    this.analysisFailed = const {},
  });
  final List<VideoItem> videos;

  /// Running or queued indexing jobs by video id.
  final Map<String, IndexProgress> progress;

  /// Videos whose last indexing attempt failed (message).
  final Map<String, String> failed;

  /// Running or queued analysis jobs by video id.
  final Map<String, IndexProgress> analysis;

  /// Videos whose last analysis failed (message).
  final Map<String, String> analysisFailed;

  VideoItem? byId(String id) => videos.where((v) => v.id == id).firstOrNull;

  LibraryState copyWith({
    List<VideoItem>? videos,
    Map<String, IndexProgress>? progress,
    Map<String, String>? failed,
    Map<String, IndexProgress>? analysis,
    Map<String, String>? analysisFailed,
  }) => LibraryState(
    videos: videos ?? this.videos,
    progress: progress ?? this.progress,
    failed: failed ?? this.failed,
    analysis: analysis ?? this.analysis,
    analysisFailed: analysisFailed ?? this.analysisFailed,
  );
}

final libraryProvider = NotifierProvider<LibraryController, LibraryState>(LibraryController.new);

/// Analyses the system stopped this many times are not resumed automatically.
const maxUnfinishedAttempts = 2;

/// [LibraryState.analysisFailed] value for an analysis the system kept stopping.
const stoppedBySystem = 'stopped_by_system';

class LibraryController extends Notifier<LibraryState> {
  final _jobs = <String, AnalysisJob<IndexResult>>{};
  final _completers = <String, Completer<bool>>{};
  final _analysisJobs = <String, AnalysisJob<AnalyzeResult>>{};
  final _analyzing = <String>{}; // queued or running (includes waiting for the index)
  final _lastProgress = <String, (String, double, int)>{}; // key -> stage, fraction, ms
  final _pendingAnnotations = <String, List<Annotation>>{};
  Timer? _annotationFlush;

  /// Progress events can arrive hundreds of times per second; each accepted one
  /// rebuilds the library, so only visible changes (1%, stage, 250 ms) pass.
  bool _progressChanged(String key, String stage, double fraction) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _lastProgress[key];
    if (last != null && last.$1 == stage && (fraction - last.$2).abs() < 0.01 && now - last.$3 < 250 && fraction < 1) {
      return false;
    }
    _lastProgress[key] = (stage, fraction, now);
    return true;
  }

  /// Live annotations are delivered to the script in batches (every 200 ms).
  void _queueAnnotation(String id, Annotation a) {
    (_pendingAnnotations[id] ??= []).add(a);
    _annotationFlush ??= Timer(const Duration(milliseconds: 200), _flushAnnotations);
  }

  void _flushAnnotations() {
    _annotationFlush = null;
    if (!ref.mounted) return;
    final pending = Map.of(_pendingAnnotations);
    _pendingAnnotations.clear();
    for (final MapEntry(key: id, value: batch) in pending.entries) {
      final live = videoAnalysisProvider(id);
      if (ref.exists(live)) ref.read(live.notifier).addAll(batch);
    }
  }

  @override
  LibraryState build() {
    ref.onDispose(() {
      _annotationFlush?.cancel();
      for (final job in [..._jobs.values, ..._analysisJobs.values, ..._imageJobs.values]) {
        job.cancel();
      }
    });
    // Videos indexed before proxies existed (or while they were off) get one now.
    Future.microtask(() {
      if (!ref.mounted) return;
      unawaited(ensurePosters());
      unawaited(ensureProxies());
      resumePending();
    });
    return LibraryState(videos: ref.read(bootstrapProvider).videos);
  }

  bool get proxiesEnabled =>
      asBoolOr(ref.read(settingsProvider.notifier).pipelineValue('indexing.proxy.enabled'), true);

  /// Build proxies for indexed videos that have not been checked with proxies on.
  Future<void> ensureProxies() async {
    if (!proxiesEnabled || _activeEncoderId == null) return;
    for (final v in state.videos) {
      if (!ref.mounted) return;
      final unchecked = v.proxyStatus == null || v.proxyStatus == 'disabled';
      if (!v.isImage && v.indexedWith != null && unchecked && fileExists(v)) await index(v.id, analyzeAfter: false);
    }
  }

  /// Re-check every indexed video after the proxy settings changed; proxies whose
  /// settings are unchanged are kept (the engine compares them), others are rebuilt.
  Future<void> applyProxySettings() async {
    for (final v in [...state.videos]) {
      if (!ref.mounted) return;
      if (!v.isImage && v.indexedWith != null && fileExists(v)) await index(v.id, analyzeAfter: false);
    }
  }

  /// Build a video's proxy again from scratch.
  Future<bool> rebuildProxy(String id) => index(id, rebuildProxy: true, analyzeAfter: false);

  /// Delete a proxy file; processing and preview fall back to the original.
  Future<void> deleteProxy(String id) async {
    final v = state.byId(id);
    if (v == null || !v.hasProxy) return;
    await _deleteProxyFiles(v.proxyPath!);
    _replace(v.copyWith(proxyPath: () => null, proxyBytes: 0, proxyHeight: 0, proxyStatus: () => 'deleted'));
    await _save();
  }

  Future<void> deleteAllProxies() async {
    for (final v in [...state.videos]) {
      if (v.hasProxy) await deleteProxy(v.id);
    }
  }

  int get proxyBytes => state.videos.fold(0, (sum, v) => sum + (v.hasProxy ? v.proxyBytes : 0));

  static Future<void> _deleteProxyFiles(String path) async {
    for (final f in [File(path), File(p.join(p.dirname(path), 'proxy.json'))]) {
      try {
        if (await f.exists()) await f.delete();
      } on FileSystemException {
        // already gone or locked by the player: nothing to do
      }
    }
  }

  AnalysisEngine get _engine => ref.read(analysisEngineProvider);

  MediaFiles get _media => ref.read(mediaFilesProvider);

  /// Records the engine's cache key of [id] once known.
  void _rememberKey(String id, String key) {
    final v = state.byId(id);
    if (v != null && key.isNotEmpty && v.contentKey != key) _replace(v.copyWith(contentKey: key));
  }

  /// New files wait to be analysed while the app is still downloading its models, and
  /// during a background task (the system woke the app; analysis needs it open).
  bool get _waitingForSetup => ref.read(setupProvider).active || ref.read(backgroundTaskProvider) != null;

  String? get _activeEncoderId =>
      _engine.requiresFrameEncoder ? ref.read(activeModelProvider(ModelRole.frameEncoder))?.id : 'fake';

  IndexState indexStateOf(VideoItem v) {
    if (state.progress[v.id] case final p?) return p.stage == 'queued' ? IndexState.queued : IndexState.indexing;
    if (state.failed.containsKey(v.id)) return IndexState.failed;
    final encoder = _activeEncoderId;
    if (encoder == null) return IndexState.waitingForModel;
    if (v.indexedWith == null) return IndexState.notIndexed;
    if (_engine.requiresFrameEncoder && v.indexedWith != encoder) return IndexState.outdated;
    return IndexState.ready;
  }

  AnalysisState analysisStateOf(VideoItem v) {
    if (state.analysis[v.id] case final p?) return p.stage == 'queued' ? AnalysisState.queued : AnalysisState.analyzing;
    if (state.analysisFailed.containsKey(v.id)) return AnalysisState.failed;
    return v.analyzedDepth == null ? AnalysisState.notAnalyzed : AnalysisState.analyzed;
  }

  /// The depth this video is analyzed with.
  AnalysisDepth depthOf(VideoItem v) => v.depth ?? ref.read(settingsProvider).defaultDepth;

  Future<void> _save() => ref.read(libraryRepositoryProvider).saveVideos(state.videos);

  void _replace(VideoItem item) {
    state = state.copyWith(videos: [for (final v in state.videos) v.id == item.id ? item : v]);
  }

  /// Add video and image files; unsupported and duplicate paths are skipped. Returns the number added.
  /// [depth] sets how finely the new items are described (default: settings).
  /// [onProgress] reports (done, total) while posters are made (large imports).
  /// [sourceId]: they belong to a watched source.
  Future<int> addFiles(
    Iterable<String> paths, {
    AnalysisDepth? depth,
    void Function(int, int)? onProgress,
    String? sourceId,
  }) async {
    final existing = state.videos.map((v) => v.path).toSet();
    final fresh = paths.where(isMediaPath).where((path) => !existing.contains(path)).toSet().toList();
    if (fresh.isEmpty) return 0;
    final now = DateTime.now();
    final items = [
      for (final (i, path) in fresh.indexed)
        VideoItem(
          id: _newId(path, now, i),
          path: path,
          name: p.basename(path),
          addedAt: now,
          kind: isImagePath(path) ? MediaKind.image : MediaKind.video,
          depth: depth,
          pendingAnalysis: true,
          sourceId: sourceId,
          size: _sizeOf(path),
          modified: _modifiedOf(path),
        ),
    ];
    return _addItems(items, onProgress: onProgress);
  }

  static String _newId(String path, DateTime now, int i) =>
      sha1.convert('$path|${now.microsecondsSinceEpoch}|$i'.codeUnits).toString().substring(0, 12);

  static int _sizeOf(String path) {
    try {
      return File(path).lengthSync();
    } on FileSystemException {
      return 0;
    }
  }

  static DateTime? _modifiedOf(String path) {
    try {
      return File(path).lastModifiedSync();
    } on FileSystemException {
      return null;
    }
  }

  /// Items of the Photos library (they stay there); already added ones are skipped.
  Future<int> addAssets(Iterable<PhotoAsset> assets, {String? sourceId, AnalysisDepth? depth}) {
    final existing = state.videos.map((v) => v.path).toSet();
    final now = DateTime.now();
    final items = [
      for (final (i, a) in assets.indexed)
        if (!existing.contains('${VideoItem.photosScheme}${a.id}'))
          VideoItem(
            id: _newId(a.id, now, i),
            path: '${VideoItem.photosScheme}${a.id}',
            name: a.name ?? (a.isVideo ? 'Video' : 'Photo'),
            addedAt: now,
            kind: a.isVideo ? MediaKind.video : MediaKind.image,
            depth: depth,
            pendingAnalysis: true,
            sourceId: sourceId,
            contentKey: photoKey(a.id),
            width: a.width,
            height: a.height,
            durationSec: a.durationSec,
            modified: a.modified,
          ),
    ];
    if (items.isEmpty) return Future.value(0);
    return _addItems(items);
  }

  Future<int> _addItems(List<VideoItem> items, {void Function(int, int)? onProgress}) async {
    // All at once, so a large import shows up immediately; posters fill in as they are made.
    state = state.copyWith(videos: [...items.reversed, ...state.videos]);

    await _makePosters(items, onProgress: onProgress);
    if (!ref.mounted) return items.length;
    // Every import is analysed right away (videos are indexed first), or as soon as the
    // app has its models (first-run setup; see resumePending).
    for (final item in items) {
      final v = state.byId(item.id);
      if (v == null || _waitingForSetup) continue;
      if (!v.isImage && indexStateOf(v) == IndexState.waitingForModel) continue; // starts once a model is set
      unawaited(analyze(v.id));
    }
    return items.length;
  }

  /// Posters for [items]: a few at a time (thousands of photos must not start thousands of decoders).
  Future<void> _makePosters(List<VideoItem> items, {void Function(int, int)? onProgress}) async {
    var done = 0;
    var next = 0;
    Future<void> worker() async {
      while (next < items.length && ref.mounted) {
        final item = items[next++];
        try {
          final output = ref.read(libraryRepositoryProvider).posterPathFor(item.id);
          if (item.assetId case final asset?) {
            // Drawn by Photos (no need to write the original out).
            if (!await ref.read(platformServicesProvider).photoThumbnail(asset, output)) {
              throw StateError('not in the Photos library');
            }
            final current = state.byId(item.id);
            if (current != null && ref.mounted) _replace(current.copyWith(posterPath: output, lastError: () => null));
            if (!ref.mounted) return;
            onProgress?.call(++done, items.length);
            continue;
          }
          final source = MediaFiles.isCached(item) ? await _media.local(item) : item.path;
          if (source == null) throw StateError('cannot read ${item.name}');
          final poster = await _engine.extractPoster(source, output);
          final current = state.byId(item.id);
          if (current != null && ref.mounted) {
            _replace(
              current.copyWith(
                durationSec: poster.info.durationSec,
                width: poster.info.width,
                height: poster.info.height,
                posterPath: poster.path,
                lastError: () => null,
              ),
            );
          }
        } catch (e) {
          final current = state.byId(item.id);
          if (current != null && ref.mounted) _replace(current.copyWith(lastError: () => e.toString()));
        }
        if (!ref.mounted) return;
        onProgress?.call(++done, items.length);
        if (done % 50 == 0) await _save();
      }
    }

    await Future.wait([for (var i = 0; i < math.min(4, items.length); i++) worker()]);
    if (ref.mounted) await _save();
  }

  /// Imports whose analysis never finished (the app was closed or stopped by the system
  /// while they waited or ran) continue where they left off.
  void resumePending() {
    if (_waitingForSetup) return; // setup calls this again when its downloads are done
    for (final v in state.videos) {
      if (!v.pendingAnalysis || v.analyzedDepth != null || !fileExists(v)) continue;
      // Twice started and never finished: the system stopped the app while it ran (on
      // phones, for memory). Starting it again would stop it again; the user can retry.
      if (v.analysisAttempts >= maxUnfinishedAttempts) {
        state = state.copyWith(analysisFailed: {...state.analysisFailed, v.id: stoppedBySystem});
        continue;
      }
      if (!v.isImage && indexStateOf(v) == IndexState.waitingForModel) continue;
      unawaited(analyze(v.id));
    }
  }

  /// Items whose poster is missing (never made, or the file was deleted) get one.
  Future<void> ensurePosters() async {
    final missing = [
      for (final v in state.videos)
        if ((v.posterPath == null || !File(v.posterPath!).existsSync()) && fileExists(v)) v,
    ];
    if (missing.isNotEmpty) await _makePosters(missing);
  }

  /// Files and folders (chosen or dropped): folders are searched, including subfolders,
  /// for videos and images; everything found is added and analysed.
  Future<ImportOutcome> importPaths(List<String> paths, {void Function(int, int)? onProgress}) async {
    final media = <String>[];
    var folders = 0;
    for (final path in paths) {
      if (await FileSystemEntity.isDirectory(path)) {
        folders++;
        media.addAll(await mediaInFolder(path));
      } else {
        media.add(path);
      }
    }
    final added = media.isEmpty ? 0 : await addFiles(media, onProgress: onProgress);
    return ImportOutcome(
      found: media.where(isMediaPath).length,
      candidates: media.length,
      added: added,
      folders: folders,
    );
  }

  /// Every video and image in [dir] ([recursive]: also in its subfolders); hidden files
  /// and folders are skipped. Returns the paths found (for [addFiles]).
  /// [skip] leaves out paths (relative to [dir]) under folders not to look in.
  static Future<List<String>> mediaInFolder(
    String dir, {
    bool recursive = true,
    bool Function(String relative)? skip,
  }) async {
    final out = <String>[];
    try {
      await for (final entity in Directory(dir).list(recursive: recursive, followLinks: false)) {
        if (entity is! File) continue;
        final rel = p.relative(entity.path, from: dir);
        if (p.split(rel).any((part) => part.startsWith('.'))) continue;
        if (skip != null && skip(rel)) continue;
        if (isMediaPath(entity.path)) out.add(entity.path);
      }
    } on FileSystemException {
      // unreadable folder: add what was found
    }
    out.sort();
    return out;
  }

  /// Add every video and image in a folder (and its subfolders).
  Future<int> addFolder(String dir, {bool recursive = true, void Function(int, int)? onProgress}) async =>
      addFiles(await mediaInFolder(dir, recursive: recursive), onProgress: onProgress);

  /// Index (or re-index) a video. Completes with true on success.
  /// [analyzeAfter] = false for proxy maintenance: it must not start writing scripts.
  Future<bool> index(String id, {bool force = false, bool rebuildProxy = false, bool analyzeAfter = true}) {
    final running = _completers[id];
    if (running != null) return running.future;
    final item = state.byId(id);
    if (item != null && item.isImage) return analyze(id); // an image has no separate index step
    if (item == null || _activeEncoderId == null) return Future.value(false);

    final completer = Completer<bool>();
    _completers[id] = completer;
    state = state.copyWith(
      progress: {
        ...state.progress,
        id: const IndexProgress(stage: 'queued', fraction: 0),
      },
      failed: {...state.failed}..remove(id),
    );
    unawaited(
      _media.local(item).then((local) {
        if (!ref.mounted) return completer.complete(false);
        if (local == null) {
          state = state.copyWith(failed: {...state.failed, id: 'not_found'}, progress: {...state.progress}..remove(id));
          _completers.remove(id);
          return completer.complete(false);
        }
        _startIndex(id, item, local, completer, force: force, rebuildProxy: rebuildProxy, analyzeAfter: analyzeAfter);
      }),
    );
    return completer.future;
  }

  void _startIndex(
    String id,
    VideoItem item,
    String local,
    Completer<bool> completer, {
    required bool force,
    required bool rebuildProxy,
    required bool analyzeAfter,
  }) {
    final job = _engine.index(
      IndexRequest(video: local, key: item.contentKey, force: force, rebuildProxy: rebuildProxy),
    );
    _jobs[id] = job;
    final sub = job.events.listen((event) {
      if (event is ProgressEvent && ref.mounted && _progressChanged('i:$id', event.stage, event.fraction)) {
        state = state.copyWith(
          progress: {
            ...state.progress,
            id: IndexProgress(stage: event.stage, fraction: event.fraction),
          },
        );
      }
    });
    job.result
        .then(
          (result) async {
            final current = state.byId(id) ?? item;
            _replace(
              current.copyWith(
                contentKey: result.fingerprint.isEmpty || result.fingerprint == 'fake' ? null : result.fingerprint,
                indexedWith: () => result.encoder,
                frames: result.frames,
                shots: result.shots,
                cuts: result.cuts,
                thumbnails: result.thumbnails,
                durationSec: result.info.durationSec > 0 ? result.info.durationSec : null,
                width: result.info.width > 0 ? result.info.width : null,
                height: result.info.height > 0 ? result.info.height : null,
                lastError: () => null,
                proxyPath: () => result.proxy?.path,
                proxyHeight: result.proxy == null ? 0 : math.min(result.proxy!.width, result.proxy!.height),
                proxyBytes: result.proxy?.bytes ?? 0,
                proxyStatus: () => result.proxyStatus,
              ),
            );
            await _save();
            completer.complete(true);
            final updated = state.byId(id);
            if (ref.mounted && analyzeAfter && updated != null && (force || updated.analyzedDepth == null)) {
              unawaited(analyze(id));
            }
          },
          onError: (Object e) {
            if (!(e is EmaiException && e.isCancelled) && ref.mounted) {
              state = state.copyWith(failed: {...state.failed, id: e is EmaiException ? e.message : e.toString()});
            }
            completer.complete(false);
          },
        )
        .whenComplete(() {
          sub.cancel();
          _jobs.remove(id);
          _completers.remove(id);
          _lastProgress.remove('i:$id');
          if (ref.mounted) state = state.copyWith(progress: {...state.progress}..remove(id));
        });
  }

  /// Index if needed; completes with true when the video is ready to search.
  Future<bool> ensureIndexed(String id) async {
    final v = state.byId(id);
    if (v == null) return false;
    return switch (indexStateOf(v)) {
      IndexState.ready => true,
      IndexState.waitingForModel => false,
      _ => index(id),
    };
  }

  void cancelIndex(String id) => _jobs[id]?.cancel();

  /// Extract the video's script (scene descriptions, speech, tags, safety flags).
  /// Indexes first when needed. Completes with true on success.
  Future<bool> analyze(String id, {AnalysisDepth? depth}) async {
    final item = state.byId(id);
    if (item == null || !_analyzing.add(id)) return false;
    try {
      return await _analyze(id, item, depth);
    } finally {
      _analyzing.remove(id);
    }
  }

  Future<bool> _analyze(String id, VideoItem original, AnalysisDepth? depth) async {
    // Counted (and saved) before the work starts, so a run the system cuts short is
    // remembered at the next start (see resumePending).
    final item = original.copyWith(
      depth: depth != null && depth != original.depth ? () => depth : null,
      analysisAttempts: original.analysisAttempts + 1,
    );
    _replace(item);
    await _save();
    if (item.isImage) return _analyzeImage(id, item);
    state = state.copyWith(
      analysis: {
        ...state.analysis,
        id: const IndexProgress(stage: 'queued', fraction: 0),
      },
      analysisFailed: {...state.analysisFailed}..remove(id),
    );
    if (!await ensureIndexed(id)) {
      if (ref.mounted) {
        state = state.copyWith(
          analysis: {...state.analysis}..remove(id),
          analysisFailed: {...state.analysisFailed, id: state.failed[id] ?? 'not_indexed'},
        );
      }
      return false;
    }
    if (!ref.mounted) return false;
    final settings = ref.read(settingsProvider);
    final chosen = depthOf(item);
    final local = await _media.local(state.byId(id) ?? item);
    if (!ref.mounted) return false;
    if (local == null) {
      state = state.copyWith(
        analysis: {...state.analysis}..remove(id),
        analysisFailed: {...state.analysisFailed, id: 'not_found'},
      );
      return false;
    }
    final job = _engine.analyze(
      AnalyzeRequest(
        video: local,
        key: state.byId(id)?.contentKey ?? item.contentKey,
        depth: chosen,
        language: settings.speechLanguage,
      ),
    );
    _analysisJobs[id] = job;
    final live = videoAnalysisProvider(id);
    if (ref.exists(live)) ref.read(live.notifier).begin(const ['tags', 'speech', 'scenes']);
    final sub = job.events.listen((event) {
      if (!ref.mounted) return;
      switch (event) {
        case ProgressEvent(:final stage, :final fraction):
          if (_progressChanged('a:$id', stage, fraction)) {
            state = state.copyWith(
              analysis: {
                ...state.analysis,
                id: IndexProgress(stage: stage, fraction: fraction),
              },
            );
          }
        case AnnotationEvent(:final annotation):
          _queueAnnotation(id, annotation);
        default:
          break;
      }
    });
    try {
      final result = await job.result;
      if (!ref.mounted) return true;
      _rememberKey(id, result.fingerprint);
      final current = state.byId(id) ?? item;
      _replace(
        current.copyWith(
          analyzedDepth: () => chosen,
          annotationCount: result.analysis.annotations.length,
          pendingAnalysis: false,
          analysisAttempts: 0,
        ),
      );
      _pendingAnnotations.remove(id);
      if (ref.exists(live)) ref.read(live.notifier).replace(result.analysis);
      await _save();
      return true;
    } on EmaiException catch (e) {
      if (ref.mounted && !e.isCancelled) {
        state = state.copyWith(analysisFailed: {...state.analysisFailed, id: e.message});
      }
      if (ref.mounted && ref.exists(live)) unawaited(ref.read(live.notifier).reload());
      return false;
    } finally {
      unawaited(sub.cancel());
      _analysisJobs.remove(id);
      _lastProgress.remove('a:$id');
      if (ref.mounted) state = state.copyWith(analysis: {...state.analysis}..remove(id));
    }
  }

  final _imageJobs = <String, AnalysisJob<ImageResult>>{};

  /// Tags, description, objects and masks of a still image.
  Future<bool> _analyzeImage(String id, VideoItem item) async {
    state = state.copyWith(
      analysis: {
        ...state.analysis,
        id: const IndexProgress(stage: 'queued', fraction: 0),
      },
      analysisFailed: {...state.analysisFailed}..remove(id),
    );
    final chosen = depthOf(item);
    final local = await _media.local(item);
    if (!ref.mounted) return false;
    if (local == null) {
      state = state.copyWith(
        analysis: {...state.analysis}..remove(id),
        analysisFailed: {...state.analysisFailed, id: 'not_found'},
      );
      return false;
    }
    final job = _engine.analyzeImage(AnalyzeImageRequest(image: local, key: item.contentKey, depth: chosen));
    _imageJobs[id] = job;
    final live = videoAnalysisProvider(id);
    if (ref.exists(live)) ref.read(live.notifier).begin(const ['describe', 'objects', 'tags']);
    final sub = job.events.listen((event) {
      if (!ref.mounted) return;
      switch (event) {
        case ProgressEvent(:final stage, :final fraction):
          if (_progressChanged('a:$id', stage, fraction)) {
            state = state.copyWith(
              analysis: {
                ...state.analysis,
                id: IndexProgress(stage: stage, fraction: fraction),
              },
            );
          }
        case AnnotationEvent(:final annotation):
          _queueAnnotation(id, annotation);
        default:
          break;
      }
    });
    try {
      final result = await job.result;
      if (!ref.mounted) return true;
      _rememberKey(id, result.fingerprint);
      final current = state.byId(id) ?? item;
      final annotations = result.analysis.annotations;
      _replace(
        current.copyWith(
          analyzedDepth: () => chosen,
          pendingAnalysis: false,
          analysisAttempts: 0,
          annotationCount: annotations.length,
          objectCount: annotations.where((a) => a.kind == 'object').length,
          indexedWith: () => result.stages.contains('embed') ? (_activeEncoderId ?? 'image') : null,
          width: result.info.width > 0 ? result.info.width : null,
          height: result.info.height > 0 ? result.info.height : null,
          lastError: () => null,
        ),
      );
      _pendingAnnotations.remove(id);
      if (ref.exists(live)) ref.read(live.notifier).replace(result.analysis);
      await _save();
      return true;
    } on EmaiException catch (e) {
      if (ref.mounted && !e.isCancelled) {
        state = state.copyWith(analysisFailed: {...state.analysisFailed, id: e.message});
      }
      if (ref.mounted && ref.exists(live)) unawaited(ref.read(live.notifier).reload());
      return false;
    } finally {
      unawaited(sub.cancel());
      _imageJobs.remove(id);
      _lastProgress.remove('a:$id');
      if (ref.mounted) state = state.copyWith(analysis: {...state.analysis}..remove(id));
    }
  }

  void cancelAnalysis(String id) {
    _analysisJobs[id]?.cancel();
    _imageJobs[id]?.cancel();
    // Cancelled by the user: not resumed at the next start.
    final v = state.byId(id);
    if (v != null && (v.pendingAnalysis || v.analysisAttempts > 0)) {
      _replace(v.copyWith(pendingAnalysis: false, analysisAttempts: 0));
      unawaited(_save());
    }
  }

  /// Change how finely a video is described; takes effect on the next analysis.
  Future<void> setDepth(String id, AnalysisDepth depth) async {
    final v = state.byId(id);
    if (v == null) return;
    _replace(v.copyWith(depth: () => depth));
    await _save();
  }

  /// Takes items out of the library with everything the app made for them (poster,
  /// analysis, cached copies). The files themselves are never touched.
  Future<void> remove(String id) => removeAll([id]);

  Future<void> removeAll(Iterable<String> ids) async {
    final gone = {for (final id in ids) ?state.byId(id)};
    if (gone.isEmpty) return;
    for (final v in gone) {
      cancelIndex(v.id);
      cancelAnalysis(v.id);
    }
    final dropped = gone.map((v) => v.id).toSet();
    state = state.copyWith(videos: state.videos.where((v) => !dropped.contains(v.id)).toList());
    await _save();
    // Another item with the same content (the same file added twice) keeps the analysis.
    final keysInUse = {for (final v in state.videos) ?v.contentKey};
    for (final v in gone) {
      await ref.read(libraryRepositoryProvider).deleteVideoData(v.id);
      _media.evict(v);
      if (v.contentKey case final key? when !keysInUse.contains(key)) {
        await _engine.forget(key).catchError((Object _) => false);
      }
    }
  }

  /// Items whose files moved (paths followed by the system's bookmarks).
  Future<void> relocate(Map<String, String> moved) async {
    if (moved.isEmpty) return;
    var changed = false;
    final videos = <VideoItem>[];
    for (final v in state.videos) {
      final to = _movedPath(v.path, moved);
      if (to == null || to == v.path) {
        videos.add(v);
        continue;
      }
      changed = true;
      videos.add(VideoItem.fromJson({...v.toJson(), 'path': to, 'name': p.basename(to)}));
    }
    if (!changed) return;
    state = state.copyWith(videos: videos);
    await _save();
  }

  /// [path] under a moved file or folder, at its new place.
  static String? _movedPath(String path, Map<String, String> moved) {
    for (final MapEntry(key: from, value: to) in moved.entries) {
      if (path == from) return to;
      if (p.isWithin(from, path)) return p.join(to, p.relative(path, from: from));
    }
    return null;
  }

  /// Taken out of the library by the user: a watched source does not add it again.
  Future<void> removeByUser(String id) async {
    final v = state.byId(id);
    if (v == null) return;
    await ref.read(sourcesProvider.notifier).exclude(v);
    await remove(id);
  }

  /// Items added one by one that a watched source now covers.
  Future<void> adopt(List<String> ids, String sourceId) async {
    if (ids.isEmpty) return;
    for (final id in ids) {
      if (state.byId(id) case final v?) _replace(v.copyWith(sourceId: () => sourceId));
    }
    await _save();
  }

  /// Photos albums of every Photos item (the folders view lists them).
  Future<void> setAlbums(Map<String, List<String>> albums) async {
    final byAsset = <String, List<String>>{};
    for (final MapEntry(key: name, value: ids) in albums.entries) {
      for (final id in ids) {
        (byAsset[id] ??= []).add(name);
      }
    }
    var changed = false;
    final videos = <VideoItem>[];
    for (final v in state.videos) {
      final names = v.assetId == null ? null : byAsset[v.assetId] ?? const <String>[];
      if (names == null || _sameList(names, v.albums)) {
        videos.add(v);
      } else {
        changed = true;
        videos.add(v.copyWith(albums: names));
      }
    }
    if (!changed) return;
    state = state.copyWith(videos: videos);
    await _save();
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Items whose content changed (edited photo, replaced file): analysed again.
  Future<void> refreshChanged(Iterable<String> ids) async {
    for (final id in ids) {
      final v = state.byId(id);
      if (v == null) continue;
      _media.evict(v);
      _replace(
        v.copyWith(
          analyzedDepth: () => null,
          pendingAnalysis: true,
          size: v.isPhotosAsset ? null : _sizeOf(v.path),
          modified: v.isPhotosAsset ? null : _modifiedOf(v.path),
          indexedWith: () => null,
        ),
      );
    }
    await _save();
    final changed = [for (final id in ids) ?state.byId(id)];
    await _makePosters(changed);
    if (_waitingForSetup) return;
    for (final v in changed) {
      unawaited(analyze(v.id));
    }
  }

  /// Whether the item can be read (Photos items count as present: the library reports
  /// when they are deleted).
  bool fileExists(VideoItem v) => v.isPhotosAsset || File(v.path).existsSync();
}
