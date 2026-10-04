import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../data/db/item_store.dart' show underPath;
import '../../domain/entities/library_source.dart';
import '../../domain/entities/video_item.dart';
import '../../platform/platform_services.dart';
import 'library_controller.dart';
import 'media_scan.dart';
import 'source_sync.dart';

class SourcesState {
  const SourcesState({this.sources = const [], this.scanning = false});

  final List<LibrarySource> sources;

  /// A source is being read (first scan of a large library can take a while).
  final bool scanning;

  LibrarySource? get photos => sources.where((s) => s.kind == SourceKind.photos).firstOrNull;
  LibrarySource? get everything => sources.where((s) => s.kind == SourceKind.everything).firstOrNull;
  List<LibrarySource> get folders => [
    for (final s in sources)
      if (s.kind == SourceKind.folder) s,
  ];

  SourcesState copyWith({List<LibrarySource>? sources, bool? scanning}) =>
      SourcesState(sources: sources ?? this.sources, scanning: scanning ?? this.scanning);
}

/// What turning on the Photos library led to.
enum PhotosWatchResult { on, denied }

final sourcesProvider = NotifierProvider<SourcesController, SourcesState>(SourcesController.new);

/// Keeps the library in step with the places the user chose to watch (all off by
/// default): the Photos library, folders, or every photo and video on a Mac. New files
/// there are added and analysed, deleted ones leave the library with their data; files
/// are always used where they are. Changes are noticed while the app runs (system
/// notifications, file-system events), when it comes back to the foreground, and at launch.
///
/// Files added one by one are checked too: when one is deleted (its folder still there),
/// it leaves the library.
class SourcesController extends Notifier<SourcesState> {
  final _watchers = <String, StreamSubscription<FileSystemEvent>>{};
  final _debounce = <String, Timer>{};
  final _scans = <String, Future<void>>{};
  StreamSubscription<void>? _photosChanged;
  AppLifecycleListener? _lifecycle;

  PlatformServices get _platform => ref.read(platformServicesProvider);
  LibraryController get _library => ref.read(libraryProvider.notifier);

  @override
  SourcesState build() {
    ref.onDispose(() {
      for (final t in _eventTimers.values) {
        t.cancel();
      }
      for (final w in _watchers.values) {
        unawaited(w.cancel());
      }
      for (final t in _debounce.values) {
        t.cancel();
      }
      unawaited(_photosChanged?.cancel());
      _lifecycle?.dispose();
    });
    Future.microtask(() {
      if (ref.mounted) unawaited(_start());
    });
    return SourcesState(sources: ref.read(bootstrapProvider).sources);
  }

  Future<void> _start() async {
    // Files picked earlier are reachable again; follow the ones that moved.
    final moved = await _platform.restoreAccess();
    if (!ref.mounted) return;
    if (moved.isNotEmpty) {
      await _library.relocate(moved);
      await _save([
        for (final s in state.sources)
          if (s.path != null && moved[s.path] != null) s.copyWith(path: moved[s.path]) else s,
      ]);
    }
    for (final s in state.sources) {
      await _watch(s);
    }
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(scanAll(resumed: true)));
    await _schedule();
    await scanAll();
  }

  /// Uploads [id]'s files to the cloud as they come (see CloudAutoUpload), or stops.
  Future<void> setAutoUpload(String id, bool on) async {
    await _save([for (final s in state.sources) s.id == id ? s.copyWith(autoUpload: on) : s]);
  }

  Future<void> _save(List<LibrarySource> sources) async {
    final watching = state.sources.isNotEmpty;
    state = state.copyWith(sources: sources);
    await ref.read(libraryRepositoryProvider).saveSources(sources);
    if (watching != sources.isNotEmpty) await _schedule();
  }

  /// While something is watched the system wakes the app now and then to keep up.
  Future<void> _schedule() async {
    final on = state.sources.isNotEmpty;
    await _platform.scheduleBackgroundTasks(refresh: on, process: on);
    await _platform.setKeepRunning(on); // desktops: in the menu bar when the window closes
  }

  LibrarySource? _byId(String id) => state.sources.where((s) => s.id == id).firstOrNull;

  // ---- turning sources on and off -------------------------------------------------------------

  /// Watch the whole Photos library (asks for access first).
  Future<PhotosWatchResult> watchPhotos() async {
    if (state.photos != null) return PhotosWatchResult.on;
    final access = await _platform.photosAccess(request: true);
    if (access != PhotosAccess.full && access != PhotosAccess.limited) return PhotosWatchResult.denied;
    final source = LibrarySource(id: 'photos', kind: SourceKind.photos, name: '', addedAt: DateTime.now());
    await _save([...state.sources, source]);
    await _watch(source);
    unawaited(scan(source.id));
    return PhotosWatchResult.on;
  }

  /// Watch every photo and video on this Mac.
  Future<void> watchEverything() async {
    if (state.everything != null) return;
    final home = Platform.environment['HOME'];
    if (home == null) return;
    final source = LibrarySource(
      id: 'everything',
      kind: SourceKind.everything,
      name: '',
      path: home,
      addedAt: DateTime.now(),
    );
    await _save([...state.sources, source]);
    await _watch(source);
    unawaited(scan(source.id));
  }

  /// Picks a folder and watches it. Returns false when nothing was chosen.
  Future<bool> addFolder() async {
    final path = await _platform.pickFolder();
    if (path == null || !ref.mounted) return false;
    return watchFolder(path);
  }

  Future<bool> watchFolder(String path) async {
    if (state.folders.any((s) => s.path == path || p.isWithin(s.path!, path))) return true;
    final source = LibrarySource(
      id: 'f${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
      kind: SourceKind.folder,
      name: p.basename(path),
      path: path,
      addedAt: DateTime.now(),
    );
    // A folder inside it that was watched before is now part of it.
    final inside = state.folders.where((s) => p.isWithin(path, s.path!)).toList();
    await _save([...state.sources.where((s) => !inside.contains(s)), source]);
    for (final s in inside) {
      await _unwatch(s);
    }
    await _watch(source);
    unawaited(scan(source.id));
    return true;
  }

  /// Stops watching: its items leave the library (the files stay where they are).
  Future<void> remove(String id) async {
    final source = _byId(id);
    if (source == null) return;
    await _unwatch(source);
    await _save([...state.sources.where((s) => s.id != id)]);
    await _library.removeAll(ref.read(libraryProvider).store.idsWhere('source = ?', [id]));
    if (source.kind == SourceKind.folder) await _platform.forgetAccess(source.path!);
  }

  /// The user took [item] out of the library: its source does not add it again.
  Future<void> exclude(VideoItem item) async {
    final source = item.sourceId == null ? null : _byId(item.sourceId!);
    if (source == null) return;
    await _save([
      for (final s in state.sources)
        if (s.id == source.id) s.copyWith(excluded: {...s.excluded, item.assetId ?? item.path}) else s,
    ]);
  }

  // ---- noticing changes -------------------------------------------------------------------------

  Future<void> _watch(LibrarySource s) async {
    switch (s.kind) {
      case SourceKind.photos:
        await _platform.watchPhotos(true);
        _photosChanged ??= _platform.photosChanged.listen((_) => _soon(s.id));
      case SourceKind.folder || SourceKind.everything:
        final path = s.path;
        if (path == null || !FileSystemEntity.isWatchSupported || _watchers.containsKey(s.id)) return;
        if (!Directory(path).existsSync()) return;
        try {
          _watchers[s.id] = Directory(path)
              .watch(recursive: true)
              .listen((e) => _onFileEvent(s.id, e), onError: (Object _) => _soon(s.id));
        } on FileSystemException {
          // not watchable (network volume): checked at launch and on return instead
        }
    }
  }

  Future<void> _unwatch(LibrarySource s) async {
    await _watchers.remove(s.id)?.cancel();
    _debounce.remove(s.id)?.cancel();
    if (s.kind == SourceKind.photos) {
      await _platform.watchPhotos(false);
      await _photosChanged?.cancel();
      _photosChanged = null;
    }
  }

  // File-system events are handled one path at a time (a copied file is added, a deleted
  // one or folder taken out) instead of reading the whole source again; a burst larger
  // than that (a huge copy, or the system dropped events) reads the source.
  final _eventPaths = <String, Set<String>>{};
  final _eventTimers = <String, Timer>{};
  static const _maxEventPaths = 5000;

  void _onFileEvent(String sourceId, FileSystemEvent e) {
    final source = _byId(sourceId);
    final root = source?.path;
    if (source == null || root == null) return;
    final rules = _rulesFor(source);
    final changed = [e.path, if (e is FileSystemMoveEvent) ?e.destination].where((path) => rules.watches(root, path));
    if (changed.isEmpty) return;
    final paths = _eventPaths.putIfAbsent(sourceId, () => {});
    paths.addAll(changed);
    if (paths.length > _maxEventPaths) {
      _eventPaths.remove(sourceId);
      _eventTimers.remove(sourceId)?.cancel();
      _soon(sourceId);
      return;
    }
    _eventTimers[sourceId]?.cancel();
    _eventTimers[sourceId] = Timer(const Duration(seconds: 1), () {
      _eventTimers.remove(sourceId);
      final batch = _eventPaths.remove(sourceId);
      if (batch != null && ref.mounted) unawaited(_applyEvents(sourceId, batch));
    });
  }

  Future<void> _applyEvents(String sourceId, Set<String> paths) async {
    final source = _byId(sourceId);
    if (source == null) return;
    final rules = _rulesFor(source);
    final store = ref.read(libraryProvider).store;
    final add = <String>[];
    final changed = <String>[];
    final gone = <String>[];
    for (final path in paths) {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        // A file or a whole folder went away (deleted or moved out).
        final stored = store.paths.toStored(path);
        final (under, args) = underPath('path', stored);
        gone.addAll(store.idsWhere('$under AND source = ?', [...args, sourceId]));
        continue;
      }
      if (type == FileSystemEntityType.directory) {
        // A folder moved or copied in: what is inside comes with it.
        if (!rules.skipsFolder(path, p.basename(path), top: false)) {
          add.addAll(await LibraryController.mediaInFolder(path, rules: rules));
        }
        continue;
      }
      if (_excludedPath(source, path)) continue;
      final file = acceptMedia(path, rules);
      if (file == null) continue;
      final known = store.byPath(path);
      if (known == null) {
        add.add(path);
      } else if (known.size != file.size || (known.modified?.millisecondsSinceEpoch ?? 0) != file.modified) {
        changed.add(known.id);
      }
    }
    if (gone.isNotEmpty) await _library.removeAll(gone);
    if (changed.isNotEmpty) await _library.refreshChanged(changed);
    if (add.isNotEmpty) await _library.addFiles(add, sourceId: sourceId);
  }

  bool _excludedPath(LibrarySource source, String path) => source.excluded.contains(path);

  /// How a source's folder is read: a whole home folder skips app data and small images.
  ScanRules _rulesFor(LibrarySource source) =>
      ScanRules(everything: source.kind == SourceKind.everything, ownData: ref.read(appPathsProvider).root.path);

  /// Changes come in bursts (a copy of 200 files): read the source once they settle.
  void _soon(String id) {
    _debounce[id]?.cancel();
    _debounce[id] = Timer(const Duration(seconds: 2), () {
      _debounce.remove(id);
      if (ref.mounted) unawaited(scan(id));
    });
  }

  /// Reads every source, and checks files added one by one. [resumed]: back in the
  /// foreground; folders watched live (desktops) are already up to date then.
  Future<void> scanAll({bool resumed = false}) async {
    for (final s in [...state.sources]) {
      if (resumed && s.kind != SourceKind.photos && _watchers.containsKey(s.id)) continue;
      await scan(s.id);
    }
    await _pruneLoose();
  }

  /// Reads [id] and brings the library in step with it (one scan of a source at a time).
  Future<void> scan(String id) {
    final previous = _scans[id] ?? Future<void>.value();
    final next = previous.then((_) => _scan(id)).catchError((Object _) {});
    _scans[id] = next;
    return next;
  }

  Future<void> _scan(String id) async {
    final source = _byId(id);
    if (source == null || !ref.mounted) return;
    state = state.copyWith(scanning: true);
    try {
      switch (source.kind) {
        case SourceKind.photos:
          await _scanPhotos(source);
        case SourceKind.folder || SourceKind.everything:
          await _scanFolder(source);
      }
    } finally {
      if (ref.mounted) state = state.copyWith(scanning: _scans.length > 1);
    }
  }

  /// (asset id, item id, modified ms) of a Photos source's items.
  List<(String, String, int?)> _photoItems(LibrarySource source) => [
    for (final r
        in ref.read(libraryProvider).store.db.prepare('SELECT path, id, modified FROM items WHERE source = ?').rows([
          source.id,
        ]))
      ((r[0]! as String).substring(VideoItem.photosScheme.length), r[1]! as String, r[2] as int?),
  ];

  Future<void> _scanPhotos(LibrarySource source) async {
    final access = await _platform.photosAccess();
    if (access != PhotosAccess.full && access != PhotosAccess.limited) return;
    final changes = await _platform.photoChanges(source.token);
    if (!ref.mounted) return;
    final items = _photoItems(source);
    final List<String> removed;
    final List<String> changed;
    if (changes.reset) {
      final present = {for (final a in changes.added) a.id: a.modified?.millisecondsSinceEpoch};
      removed = [
        for (final (asset, id, _) in items)
          if (!present.containsKey(asset)) id,
      ];
      changed = [
        for (final (asset, id, modified) in items)
          if (present[asset] case final m? when modified != null && m > modified) id,
      ];
    } else {
      final gone = changes.removed.toSet();
      removed = [
        for (final (asset, id, _) in items)
          if (gone.contains(asset)) id,
      ];
      final edited = {for (final a in changes.changed) a.id: a.modified?.millisecondsSinceEpoch};
      changed = [
        for (final (asset, id, modified) in items)
          if (edited.containsKey(asset) && edited[asset] != modified) id,
      ];
    }
    final fresh = [
      for (final a in changes.added)
        if (!source.excluded.contains(a.id)) a,
    ];
    await _library.removeAll(removed);
    if (changed.isNotEmpty) await _library.refreshChanged(changed);
    if (fresh.isNotEmpty) await _library.addAssets(fresh, sourceId: source.id); // skips known ones
    if (!ref.mounted) return;
    await _save([
      for (final s in state.sources)
        if (s.id == source.id) s.copyWith(token: () => changes.token) else s,
    ]);
    await _library.setAlbums(await _platform.photoAlbums());
  }

  /// A watched folder (or the whole Mac): read and compared with the library in a
  /// background isolate (see [syncFolder]); the UI only hears the outcome.
  Future<void> _scanFolder(LibrarySource source) async {
    final root = source.path;
    // An unplugged drive or a folder that is not reachable now: keep its items.
    if (root == null || !Directory(root).existsSync()) return;
    final paths = ref.read(appPathsProvider);
    final job = FolderSyncJob(
      dbFile: ref.read(libraryProvider).store.file,
      root: paths.root.path,
      documents: paths.documents?.path,
      sourceId: source.id,
      folder: root,
      rules: _rulesFor(source),
      excluded: source.excluded,
    );
    final result = await Isolate.run(() => syncFolder(job));
    if (!ref.mounted) return;
    _library.afterSync(result);
  }

  /// Files added one by one: those deleted (their folder still there) leave the library,
  /// and Photos items that left the library too.
  Future<void> _pruneLoose() async {
    final store = ref.read(libraryProvider).store;
    final gone = <String>[];
    final assets = <String, String>{}; // asset id -> item id
    var checked = 0;
    for (final r in store.db.prepare('SELECT id, path FROM items WHERE source IS NULL').rows()) {
      final id = r[0]! as String;
      final path = store.paths.resolve(r[1]! as String);
      if (path.startsWith(VideoItem.photosScheme)) {
        assets[path.substring(VideoItem.photosScheme.length)] = id;
      } else if (!File(path).existsSync() && Directory(p.dirname(path)).existsSync()) {
        gone.add(id);
      }
      if (++checked % 500 == 0) await Future<void>.delayed(Duration.zero); // stay responsive
      if (!ref.mounted) return;
    }
    if (assets.isNotEmpty && await _platform.photosAccess() == PhotosAccess.full) {
      final present = {for (final a in await _platform.photoAssets(assets.keys.toList())) a.id};
      gone.addAll([
        for (final MapEntry(key: asset, value: id) in assets.entries)
          if (!present.contains(asset)) id,
      ]);
    }
    if (gone.isNotEmpty && ref.mounted) await _library.removeAll(gone);
  }
}
