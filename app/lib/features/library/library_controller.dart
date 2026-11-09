import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../data/db/item_store.dart';
import '../../data/db/sqlite.dart' show SqliteException;
import '../../core/json.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../domain/entities/video_item.dart';
import '../../domain/services/analysis_engine.dart';
import '../../platform/background_work.dart';
import '../../platform/platform_services.dart';
import '../models/models_controller.dart';
import 'media_files.dart';
import 'media_scan.dart';
import 'source_sync.dart' show FolderSyncResult, newItemId;
import 'sources_controller.dart';
import '../setup/setup_controller.dart';
import '../script/script_controller.dart';
import '../settings/settings_controller.dart';

export 'media_scan.dart' show imageExtensions, isImagePath, isMediaPath, isVideoPath, videoExtensions;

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

/// The library as the UI sees it. The items themselves live in [store] (SQLite, a
/// page at a time); this state carries what changes often and is small: the running
/// jobs, failures, counts, and a [revision] that moves on every change.
class LibraryState {
  const LibraryState({
    required this.store,
    this.revision = 0,
    this.layout = 0,
    this.total = 0,
    this.videoCount = 0,
    this.imageCount = 0,
    this.queued = 0,
    this.progress = const {},
    this.failed = const {},
    this.analysis = const {},
    this.analysisFailed = const {},
  });

  final ItemStore store;

  /// Moves on every change of the items.
  final int revision;

  /// Moves when items come or go ([ItemStore.structure]): lists re-read which items they show.
  final int layout;
  final int total, videoCount, imageCount;

  /// Items waiting to be analysed.
  final int queued;

  /// Running or queued indexing jobs by video id.
  final Map<String, IndexProgress> progress;

  /// Videos whose last indexing attempt failed (message).
  final Map<String, String> failed;

  /// Running or queued analysis jobs by video id.
  final Map<String, IndexProgress> analysis;

  /// Videos whose last analysis failed (message).
  final Map<String, String> analysisFailed;

  VideoItem? byId(String id) => store.get(id);

  /// Every item. Small libraries and tests only: lists read pages from [store].
  List<VideoItem> get videos => store.all();

  LibraryState copyWith({
    int? revision,
    int? layout,
    int? total,
    int? videoCount,
    int? imageCount,
    int? queued,
    Map<String, IndexProgress>? progress,
    Map<String, String>? failed,
    Map<String, IndexProgress>? analysis,
    Map<String, String>? analysisFailed,
  }) => LibraryState(
    store: store,
    revision: revision ?? this.revision,
    layout: layout ?? this.layout,
    total: total ?? this.total,
    videoCount: videoCount ?? this.videoCount,
    imageCount: imageCount ?? this.imageCount,
    queued: queued ?? this.queued,
    progress: progress ?? this.progress,
    failed: failed ?? this.failed,
    analysis: analysis ?? this.analysis,
    analysisFailed: analysisFailed ?? this.analysisFailed,
  );
}

final libraryProvider = NotifierProvider<LibraryController, LibraryState>(LibraryController.new);

/// The library for a page about item [id]: rebuilt when that item, its progress or the set
/// of items changes, not for every step of every other file's analysis.
LibraryState watchLibraryItem(WidgetRef ref, String id) {
  ref.watch(
    libraryProvider.select(
      (s) => (s.store.versionOf(id), s.progress[id], s.failed[id], s.analysis[id], s.analysisFailed[id], s.layout),
    ),
  );
  return ref.read(libraryProvider);
}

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
      _notify?.cancel();
      _recount?.cancel();
      for (final job in [..._jobs.values, ..._analysisJobs.values, ..._imageJobs.values]) {
        job.cancel();
      }
    });
    final store = ref.read(libraryRepositoryProvider).items;
    // Turned on in Settings: the work waiting for it starts.
    ref.listen(settingsProvider.select((s) => (s.localAiOn, s.localProcessingOn)), (_, _) {
      ensurePosters();
      unawaited(ensureProxies());
      resumePending();
    });
    Future.microtask(() {
      if (!ref.mounted) return;
      // Videos indexed before proxies existed (or while they were off) get one now.
      unawaited(ensureProxies());
      ensurePosters();
      resumePending();
      unawaited(_fillTextIndex());
    });
    return _counted(LibraryState(store: store));
  }

  ItemStore get _store => state.store;

  LibraryState _counted(LibraryState s) {
    final images = s.store.count(const LibraryQuery(kind: KindFilter.images));
    final total = s.store.count();
    return s.copyWith(
      total: total,
      imageCount: images,
      videoCount: total - images,
      queued: s.store.pendingCount(),
      revision: s.store.version,
      layout: s.store.structure,
    );
  }

  // ---- change notifications ------------------------------------------------------------------
  // Writes go to the store at once; the UI hears about them at most every 120 ms, however
  // many items changed (a scan adds thousands at a time).

  Timer? _notify;
  var _countsStale = false;
  var _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  void _changed({bool structure = false}) {
    if (structure) _countsStale = true;
    if (_notify != null) return;
    final wait = const Duration(milliseconds: 120) - DateTime.now().difference(_lastNotify);
    if (wait <= Duration.zero) {
      _emit(); // the first change shows at once; a burst after it is coalesced
    } else {
      _notify = Timer(wait, () {
        _notify = null;
        _emit();
      });
    }
  }

  // Counting a million rows takes a few milliseconds: done at most once a second.
  var _lastCount = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _recount;

  void _emit() {
    if (!ref.mounted) return;
    final now = DateTime.now();
    _lastNotify = now;
    if (_countsStale && now.difference(_lastCount) >= const Duration(seconds: 1)) {
      _countsStale = false;
      _lastCount = now;
      state = _counted(state);
      return;
    }
    if (_countsStale) {
      _recount ??= Timer(const Duration(seconds: 1) - now.difference(_lastCount), () {
        _recount = null;
        if (_countsStale) _emit();
      });
    }
    state = state.copyWith(revision: _store.version, layout: _store.structure);
  }

  /// Something about an item changed outside this controller (its cloud copy).
  void notifyItemChanged() => _changed();

  /// A folder sync (another connection, see [syncFolder]) changed the database: the
  /// cache is dropped, changed items get new posters, removed ones are cleaned up.
  void afterSync(FolderSyncResult result) {
    _store.invalidate();
    for (final id in result.changed) {
      _posterFailed.remove(id);
      _skipped.remove(id);
      final v = _store.get(id);
      if (v == null) continue;
      _media.evict(v);
      if (v.posterPath != null) _store.put(v.withoutPoster());
    }
    _changed(structure: true);
    unawaited(cleanUp(result.removed));
    ensurePosters();
    resumePending();
  }

  bool get proxiesEnabled =>
      _processing && asBoolOr(ref.read(settingsProvider.notifier).pipelineValue('indexing.proxy.enabled'), true);

  /// On-device AI (indexing, descriptions) and processing (thumbnails, proxies): off by
  /// default, the app working fully in the cloud as the web does.
  bool get _ai => ref.read(settingsProvider).localAiOn;
  bool get _processing => ref.read(settingsProvider).localProcessingOn;

  /// Build proxies for indexed videos that have not been checked with proxies on.
  Future<void> ensureProxies() async {
    if (!proxiesEnabled || _activeEncoderId == null) return;
    for (final id in _store.idsWhere('kind = 0 AND analyzed = 1 AND proxy_bytes = 0')) {
      if (!ref.mounted) return;
      final v = _store.get(id);
      if (v == null) continue;
      final unchecked = v.proxyStatus == null || v.proxyStatus == 'disabled';
      if (v.indexedWith != null && unchecked && fileExists(v)) await index(v.id, analyzeAfter: false);
    }
  }

  /// Re-check every indexed video after the proxy settings changed; proxies whose
  /// settings are unchanged are kept (the engine compares them), others are rebuilt.
  Future<void> applyProxySettings() async {
    for (final id in _store.idsWhere('kind = 0 AND analyzed = 1')) {
      if (!ref.mounted) return;
      final v = _store.get(id);
      if (v != null && v.indexedWith != null && fileExists(v)) await index(v.id, analyzeAfter: false);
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
  }

  Future<void> deleteAllProxies() async {
    for (final id in _store.idsWhere('proxy_bytes > 0')) {
      await deleteProxy(id);
    }
  }

  int get proxyBytes => _store.proxyBytes();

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

  /// Puts an analysis's words in the search index (see [TextIndex]).
  void _indexText(String id, String key, List<Annotation> annotations) {
    final k = key.isNotEmpty ? key : state.byId(id)?.contentKey;
    if (k == null || k.isEmpty) return;
    try {
      _store.text.put(k, annotations);
    } on SqliteException catch (e) {
      debugPrint('search index: $e');
    }
  }

  /// Files analysed before the search index existed: their words are added, a few at a
  /// time, while the app is idle enough.
  Future<void> _fillTextIndex() async {
    while (ref.mounted) {
      final batch = _store.notInTextIndex(limit: 50);
      if (batch.isEmpty) return;
      for (final (_, path, key) in batch) {
        VideoAnalysis? analysis;
        try {
          analysis = await _engine.analysis(path, key: key);
        } on Object catch (_) {
          analysis = null;
        }
        if (!ref.mounted) return;
        _store.text.put(key, analysis?.annotations ?? const []);
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  /// New files wait to be analysed while the app is still downloading its models, and
  /// during a background task (the system woke the app; analysis needs it open).
  bool get _waitingForSetup => !_ai || ref.read(setupProvider).active || ref.read(backgroundTaskProvider) != null;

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
    if (v.analyzedDepth != null) return AnalysisState.analyzed;
    // In the queue (it is worked through in order, newest first).
    return v.pendingAnalysis && !_skipped.contains(v.id) ? AnalysisState.queued : AnalysisState.notAnalyzed;
  }

  /// The depth this video is analyzed with.
  AnalysisDepth depthOf(VideoItem v) => v.depth ?? ref.read(settingsProvider).defaultDepth;

  void _replace(VideoItem item) {
    _store.put(item);
    _changed();
  }

  /// Add video and image files; unsupported and duplicate paths are skipped. Returns the number added.
  /// [depth] sets how finely the new items are described (default: settings).
  /// [onProgress] reports (done, total) while they are added (large imports).
  /// [sourceId]: they belong to a watched source.
  Future<int> addFiles(
    Iterable<String> paths, {
    AnalysisDepth? depth,
    void Function(int, int)? onProgress,
    String? sourceId,
  }) async {
    final candidates = paths.where(isMediaPath).toSet().toList();
    if (candidates.isEmpty) return 0;
    final now = DateTime.now();
    var added = 0;
    // In chunks, so a folder of 100 000 files shows up as it is added and the UI stays live.
    for (var start = 0; start < candidates.length; start += 2000) {
      final chunk = candidates.sublist(start, math.min(candidates.length, start + 2000));
      final known = _store.existing(chunk);
      final items = [
        for (final path in chunk)
          if (!known.contains(path))
            VideoItem(
              id: newItemId(path, now.microsecondsSinceEpoch, added++),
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
      _store.putAll(items);
      onProgress?.call(math.min(candidates.length, start + chunk.length), candidates.length);
      if (!ref.mounted) return added;
      if (start + 2000 < candidates.length) await Future<void>.delayed(Duration.zero); // stay responsive
    }
    _afterAdding();
    return added;
  }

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
  Future<int> addAssets(Iterable<PhotoAsset> assets, {String? sourceId, AnalysisDepth? depth}) async {
    final list = assets.toList();
    final now = DateTime.now();
    var added = 0;
    for (var start = 0; start < list.length; start += 2000) {
      final chunk = list.sublist(start, math.min(list.length, start + 2000));
      final known = _store.existing([for (final a in chunk) '${VideoItem.photosScheme}${a.id}']);
      _store.putAll([
        for (final a in chunk)
          if (!known.contains('${VideoItem.photosScheme}${a.id}'))
            VideoItem(
              id: newItemId(a.id, now.microsecondsSinceEpoch, added++),
              path: '${VideoItem.photosScheme}${a.id}',
              name: a.name ?? (a.isVideo ? 'Video' : 'Photo'),
              // The library and the queue go newest first: by when it was taken.
              addedAt: a.created ?? now,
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
      ]);
      if (!ref.mounted) return added;
      if (start + 2000 < list.length) await Future<void>.delayed(Duration.zero);
    }
    _afterAdding();
    return added;
  }

  /// New items: shown, given posters and queued for analysis (newest first).
  void _afterAdding() {
    _changed(structure: true);
    ensurePosters();
    resumePending();
  }

  // ---- posters ---------------------------------------------------------------------------------
  // A small pool works through the items without one, newest first; the ones on screen go
  // first (tiles ask for theirs).

  static const _posterWorkers = 3;
  var _posterRunning = 0;
  final _posterWanted = <String>{}; // on screen, without a poster
  final _posterBusy = <String>{};
  final _posterFailed = <String>{};

  /// A tile shows [id] without a poster: make it soon.
  void wantPoster(String id) {
    if (!_processing) return;
    if (_posterFailed.contains(id) || _posterBusy.contains(id)) return;
    _posterWanted.add(id);
    ensurePosters();
  }

  /// Items without a poster get one (in the background, a few at a time).
  void ensurePosters() {
    if (!_processing) return;
    while (_posterRunning < _posterWorkers) {
      _posterRunning++;
      unawaited(_posterWorker().whenComplete(() => _posterRunning--));
    }
  }

  String? _nextPoster() {
    while (_posterWanted.isNotEmpty) {
      final id = _posterWanted.last;
      _posterWanted.remove(id);
      final v = _store.get(id);
      if (v != null && v.posterPath == null && !_posterBusy.contains(id)) return id;
    }
    final next = _store.withoutPoster(limit: 1, skip: {..._posterBusy, ..._posterFailed});
    return next.firstOrNull;
  }

  Future<void> _posterWorker() async {
    while (ref.mounted) {
      final id = _nextPoster();
      if (id == null) return;
      _posterBusy.add(id);
      try {
        final ok = await _makePoster(id);
        if (!ok) _posterFailed.add(id);
      } finally {
        _posterBusy.remove(id);
      }
    }
  }

  Future<bool> _makePoster(String id) async {
    final item = _store.get(id);
    if (item == null) return true;
    try {
      final output = ref.read(libraryRepositoryProvider).posterPathFor(item.id);
      if (item.assetId case final asset?) {
        // Drawn by Photos (no need to write the original out).
        if (!await ref.read(platformServicesProvider).photoThumbnail(asset, output)) {
          throw StateError('not in the Photos library');
        }
        final current = _store.get(id);
        if (current != null && ref.mounted) _replace(current.copyWith(posterPath: output, lastError: () => null));
        return true;
      }
      final source = MediaFiles.isCached(item) ? await _media.local(item) : item.path;
      if (source == null) throw StateError('cannot read ${item.name}');
      final poster = await _engine.extractPoster(source, output);
      final current = _store.get(id);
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
      return true;
    } catch (e) {
      final current = _store.get(id);
      if (current != null && ref.mounted) _replace(current.copyWith(lastError: () => e.toString()));
      return false;
    }
  }

  // ---- the analysis queue ----------------------------------------------------------------------
  // One worker goes through the items waiting for analysis (pending in the store), the
  // ones asked for first, then newest first. The engine runs one heavy job at a time
  // anyway; a queue in the database survives restarts and costs nothing per waiting item.

  var _queueRunning = false;
  final _skipped = <String>{}; // failed this session: not retried until asked
  final _waiters = <String, List<Completer<bool>>>{};

  /// Starts (or wakes) the worker for every item waiting to be analysed, unless the app is
  /// still downloading its models or running a background task.
  void resumePending() {
    if (_waitingForSetup || _queueRunning || !ref.mounted) return;
    unawaited(_runQueue());
  }

  Future<void> _runQueue() async {
    _queueRunning = true;
    unawaited(ref.read(platformServicesProvider).setBusy(true));
    try {
      while (ref.mounted && !_waitingForSetup) {
        final videos = _activeEncoderId != null; // videos need the frame encoder
        final id = _store.nextPending(skip: _skipped, videos: videos);
        if (id == null) break;
        final v = _store.get(id);
        if (v == null) continue;
        if (v.analyzedDepth != null && !_waiters.containsKey(id)) {
          _replace(v.copyWith(pendingAnalysis: false));
          continue;
        }
        // Twice started and never finished: the system stopped the app while it ran (on
        // phones, for memory). Starting it again would stop it again; the user can retry.
        if (v.analysisAttempts >= maxUnfinishedAttempts && !_waiters.containsKey(id)) {
          state = state.copyWith(analysisFailed: {...state.analysisFailed, id: stoppedBySystem});
          _replace(v.copyWith(pendingAnalysis: false));
          continue;
        }
        final ok = await _analyze(id, v, _requestedDepth.remove(id));
        if (!ok) _skipped.add(id);
        for (final c in _waiters.remove(id) ?? const <Completer<bool>>[]) {
          c.complete(ok);
        }
        if (ref.mounted) state = state.copyWith(queued: _store.pendingCount());
      }
    } finally {
      _queueRunning = false;
      if (ref.mounted) unawaited(ref.read(platformServicesProvider).setBusy(false));
    }
    // Someone asked while the worker was finishing.
    if (ref.mounted && !_waitingForSetup && _waiters.isNotEmpty) resumePending();
  }

  final _requestedDepth = <String, AnalysisDepth>{};

  /// Queues every item matching [condition] (on the store's columns) that has not been
  /// analysed yet: one statement for any number of items.
  void queueWhere(String condition, [List<Object?> args = const []]) {
    _store.markPending('analyzed = 0 AND ($condition)', args);
    _skipped.clear();
    _changed(structure: true);
    resumePending();
  }

  /// Items that could be queued with [queueWhere].
  int notAnalyzedCount() => _store.countWhere('analyzed = 0 AND pending = 0');

  // ---- importing --------------------------------------------------------------------------------

  /// Files and folders (chosen or dropped): folders are searched, including subfolders,
  /// for videos and images; everything found is added and analysed.
  Future<ImportOutcome> importPaths(List<String> paths, {void Function(int, int)? onProgress}) async {
    final media = <String>[];
    var folders = 0;
    var candidates = 0;
    for (final path in paths) {
      if (await FileSystemEntity.isDirectory(path)) {
        folders++;
        final found = await mediaInFolder(path);
        media.addAll(found);
        candidates += found.length;
      } else {
        media.add(path);
        candidates++;
      }
    }
    final added = media.isEmpty ? 0 : await addFiles(media, onProgress: onProgress);
    return ImportOutcome(
      found: media.where(isMediaPath).length,
      candidates: candidates,
      added: added,
      folders: folders,
    );
  }

  /// Every video and image in [dir] and its subfolders (developer, cache and app folders
  /// skipped; see [scanFolder]), found in a background isolate.
  static Future<List<String>> mediaInFolder(String dir, {ScanRules rules = const ScanRules()}) async {
    final files = await Isolate.run(() => scanFolder(dir, rules));
    return [for (final f in files) f.path]..sort();
  }

  /// Add every video and image in a folder (and its subfolders).
  Future<int> addFolder(String dir, {void Function(int, int)? onProgress}) async =>
      addFiles(await mediaInFolder(dir), onProgress: onProgress);

  /// Index (or re-index) a video. Completes with true on success.
  /// [analyzeAfter] = false for proxy maintenance: it must not start writing scripts.
  Future<bool> index(String id, {bool force = false, bool rebuildProxy = false, bool analyzeAfter = true}) {
    final running = _completers[id];
    if (running != null) return running.future;
    final item = state.byId(id);
    if (item != null && item.isImage) return analyze(id); // an image has no separate index step
    if (item == null || _activeEncoderId == null || !_ai) return Future.value(false);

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
      _ => index(id, analyzeAfter: false),
    };
  }

  void cancelIndex(String id) => _jobs[id]?.cancel();

  /// Extract the item's script (scene descriptions, speech, tags, safety flags; objects
  /// and masks of an image). It goes to the front of the queue; videos are indexed first
  /// when needed. Completes with true on success.
  Future<bool> analyze(String id, {AnalysisDepth? depth}) {
    final item = _store.get(id);
    if (item == null || !_ai) return Future.value(false);
    if (depth != null) _requestedDepth[id] = depth;
    _skipped.remove(id);
    final completer = Completer<bool>();
    (_waiters[id] ??= []).add(completer);
    if (!_analyzing.contains(id)) {
      if (!item.pendingAnalysis) _replace(item.copyWith(pendingAnalysis: true));
      _store.prioritize(id);
      state = state.copyWith(
        analysis: {
          ...state.analysis,
          id: const IndexProgress(stage: 'queued', fraction: 0),
        },
        analysisFailed: {...state.analysisFailed}..remove(id),
        queued: _store.pendingCount(),
      );
    }
    resumePending();
    return completer.future;
  }

  Future<bool> _analyze(String id, VideoItem original, AnalysisDepth? depth) async {
    _analyzing.add(id);
    try {
      final ok = await _analyzeNow(id, original, depth);
      // A run that failed (not one the system cut short) is not repeated by itself.
      final current = _store.get(id);
      if (!ok && current != null && current.analyzedDepth == null && ref.mounted) {
        _replace(current.copyWith(pendingAnalysis: false, analysisAttempts: 0));
      }
      return ok;
    } finally {
      _analyzing.remove(id);
      if (ref.mounted && state.analysis[id]?.stage == 'queued') {
        state = state.copyWith(analysis: {...state.analysis}..remove(id));
      }
    }
  }

  Future<bool> _analyzeNow(String id, VideoItem original, AnalysisDepth? depth) async {
    // Counted (and stored) before the work starts, so a run the system cuts short is
    // remembered at the next start (see resumePending).
    final item = original.copyWith(
      depth: depth != null && depth != original.depth ? () => depth : null,
      analysisAttempts: original.analysisAttempts + 1,
    );
    _replace(item);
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
      _indexText(id, result.fingerprint, result.analysis.annotations);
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
      _indexText(id, result.fingerprint, result.analysis.annotations);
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
    }
    for (final c in _waiters.remove(id) ?? const <Completer<bool>>[]) {
      c.complete(false);
    }
    if (state.analysis[id]?.stage == 'queued') state = state.copyWith(analysis: {...state.analysis}..remove(id));
  }

  /// Change how finely a video is described; takes effect on the next analysis.
  Future<void> setDepth(String id, AnalysisDepth depth) async {
    final v = state.byId(id);
    if (v == null) return;
    _replace(v.copyWith(depth: () => depth));
  }

  /// Takes items out of the library with everything the app made for them (poster,
  /// analysis, cached copies). The files themselves are never touched.
  Future<void> remove(String id) => removeAll([id]);

  Future<void> removeAll(Iterable<String> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return;
    for (final id in list) {
      if (_jobs.containsKey(id) || _analysisJobs.containsKey(id) || _imageJobs.containsKey(id)) {
        cancelIndex(id);
        cancelAnalysis(id);
      }
    }
    final gone = _store.delete(list);
    if (gone.isEmpty) return;
    _changed(structure: true);
    await cleanUp(gone);
  }

  /// Deletes what the app made for [gone] items (poster, labels, written-out copies, the
  /// engine's analysis unless another item has the same content).
  Future<void> cleanUp(List<VideoItem> gone) async {
    final repo = ref.read(libraryRepositoryProvider);
    for (final (i, v) in gone.indexed) {
      if (!ref.mounted) return;
      await repo.deleteVideoData(v.id);
      _media.evict(v);
      if (v.contentKey case final key? when !_store.keyInUse(key)) {
        _store.text.remove(key);
        await _engine.forget(key).catchError((Object _) => false);
      }
      if (i % 200 == 199) await Future<void>.delayed(Duration.zero); // stay responsive
    }
  }

  /// Items whose files moved (paths followed by the system's bookmarks).
  Future<void> relocate(Map<String, String> moved) async {
    if (moved.isEmpty) return;
    final updated = <VideoItem>[];
    for (final MapEntry(key: from, value: _) in moved.entries) {
      final stored = _store.paths.toStored(from);
      final (under, args) = underPath('path', stored);
      for (final id in _store.idsWhere(under, args)) {
        final v = _store.get(id);
        final to = v == null ? null : _movedPath(v.path, moved);
        if (v != null && to != null && to != v.path) {
          updated.add(VideoItem.fromJson({...v.toJson(), 'path': to, 'name': p.basename(to)}));
        }
      }
    }
    if (updated.isEmpty) return;
    _store.putAll(updated);
    _changed(structure: true);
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
    _store.putAll([
      for (final id in ids)
        if (_store.get(id) case final v?) v.copyWith(sourceId: () => sourceId),
    ]);
    _changed();
  }

  /// Photos albums of every Photos item (the folders view lists them).
  Future<void> setAlbums(Map<String, List<String>> albums) async {
    _store.setAlbums(albums);
    _changed(structure: true);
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
    _invalidatePosters(ids);
    ensurePosters();
    resumePending();
  }

  /// Changed items need new posters.
  void _invalidatePosters(Iterable<String> ids) {
    for (final id in ids) {
      _posterFailed.remove(id);
      _skipped.remove(id);
      if (_store.get(id) case final v? when v.posterPath != null) {
        _store.put(v.withoutPoster());
      }
    }
    _changed();
  }

  /// Whether the item can be read (Photos items count as present: the library reports
  /// when they are deleted).
  bool fileExists(VideoItem v) => v.isPhotosAsset || File(v.path).existsSync();
}
