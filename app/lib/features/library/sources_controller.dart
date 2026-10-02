import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../domain/entities/library_source.dart';
import '../../domain/entities/video_item.dart';
import '../../platform/platform_services.dart';
import 'library_controller.dart';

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
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(scanAll()));
    await _schedule();
    await scanAll();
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
    await _library.removeAll([
      for (final v in ref.read(libraryProvider).videos)
        if (v.sourceId == id) v.id,
    ]);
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
              .where((e) => isMediaPath(e.path) || e.isDirectory || e.type == FileSystemEvent.delete)
              .listen((_) => _soon(s.id), onError: (Object _) {});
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

  /// Changes come in bursts (a copy of 200 files): read the source once they settle.
  void _soon(String id) {
    _debounce[id]?.cancel();
    _debounce[id] = Timer(const Duration(seconds: 2), () {
      _debounce.remove(id);
      if (ref.mounted) unawaited(scan(id));
    });
  }

  /// Reads every source, and checks files added one by one.
  Future<void> scanAll() async {
    for (final s in [...state.sources]) {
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

  List<VideoItem> _itemsOf(LibrarySource s) => [
    for (final v in ref.read(libraryProvider).videos)
      if (v.sourceId == s.id) v,
  ];

  Future<void> _scanPhotos(LibrarySource source) async {
    final access = await _platform.photosAccess();
    if (access != PhotosAccess.full && access != PhotosAccess.limited) return;
    final changes = await _platform.photoChanges(source.token);
    if (!ref.mounted) return;
    final items = _itemsOf(source);
    final inLibrary = {for (final v in ref.read(libraryProvider).videos) v.path};
    final List<String> removed;
    final List<String> changed;
    if (changes.reset) {
      final present = {for (final a in changes.added) a.id};
      removed = [
        for (final v in items)
          if (!present.contains(v.assetId)) v.id,
      ];
      final modified = {for (final a in changes.added) a.id: a.modified};
      changed = [
        for (final v in items)
          if (modified[v.assetId] case final m? when v.modified != null && m.isAfter(v.modified!)) v.id,
      ];
    } else {
      final gone = changes.removed.toSet();
      removed = [
        for (final v in items)
          if (gone.contains(v.assetId)) v.id,
      ];
      final edited = {for (final a in changes.changed) a.id: a.modified};
      changed = [
        for (final v in items)
          if (edited.containsKey(v.assetId) && edited[v.assetId] != v.modified) v.id,
      ];
    }
    final fresh = [
      for (final a in changes.added)
        if (!inLibrary.contains('${VideoItem.photosScheme}${a.id}') && !source.excluded.contains(a.id)) a,
    ];
    await _library.removeAll(removed);
    if (changed.isNotEmpty) await _library.refreshChanged(changed);
    if (fresh.isNotEmpty) await _library.addAssets(fresh, sourceId: source.id);
    if (!ref.mounted) return;
    await _save([
      for (final s in state.sources)
        if (s.id == source.id) s.copyWith(token: () => changes.token) else s,
    ]);
    await _library.setAlbums(await _platform.photoAlbums());
  }

  Future<void> _scanFolder(LibrarySource source) async {
    final root = source.path;
    // An unplugged drive or a folder that is not reachable now: keep its items.
    if (root == null || !Directory(root).existsSync()) return;
    final files = await LibraryController.mediaInFolder(root, skip: _skipFor(source));
    if (!ref.mounted) return;
    final found = files.toSet();
    final items = _itemsOf(source);
    final known = {for (final v in ref.read(libraryProvider).videos) v.path};
    final removed = [
      for (final v in items)
        if (!found.contains(v.path)) v.id,
    ];
    final changed = [
      for (final v in items)
        if (found.contains(v.path) && _differs(v)) v.id,
    ];
    final fresh = [
      for (final f in files)
        if (!known.contains(f) && !source.excluded.contains(f)) f,
    ];
    await _library.removeAll(removed);
    if (changed.isNotEmpty) await _library.refreshChanged(changed);
    // Files added one by one earlier now belong to the source.
    await _library.adopt([
      for (final v in ref.read(libraryProvider).videos)
        if (v.sourceId == null && found.contains(v.path)) v.id,
    ], source.id);
    if (fresh.isNotEmpty) await _library.addFiles(fresh, sourceId: source.id);
  }

  /// Folders a "whole Mac" scan skips: system and app data, and this app's own files.
  bool Function(String relative)? _skipFor(LibrarySource source) {
    if (source.kind != SourceKind.everything) return null;
    final own = ref.read(appPathsProvider).root.path;
    return (relative) {
      final first = p.split(relative).first;
      if (first == 'Library' || first == '.Trash') return true;
      final full = p.join(source.path!, relative);
      if (p.isWithin(own, full)) return true;
      return p.split(relative).any((part) => part.endsWith('.app') || part.endsWith('.photoslibrary'));
    };
  }

  static bool _differs(VideoItem v) {
    try {
      final stat = File(v.path).statSync();
      if (v.size > 0 && stat.size != v.size) return true;
      final m = v.modified;
      return m != null && stat.modified.difference(m).inSeconds.abs() > 1;
    } on FileSystemException {
      return false;
    }
  }

  /// Files added one by one: those deleted (their folder still there) leave the library,
  /// and Photos items that left the library too.
  Future<void> _pruneLoose() async {
    final loose = [
      for (final v in ref.read(libraryProvider).videos)
        if (v.sourceId == null) v,
    ];
    final gone = [
      for (final v in loose)
        if (!v.isPhotosAsset && !File(v.path).existsSync() && Directory(p.dirname(v.path)).existsSync()) v.id,
    ];
    final assets = [for (final v in loose) ?v.assetId];
    if (assets.isNotEmpty) {
      final access = await _platform.photosAccess();
      if (access == PhotosAccess.full) {
        final present = {for (final a in await _platform.photoAssets(assets)) a.id};
        gone.addAll([
          for (final v in loose)
            if (v.assetId case final id? when !present.contains(id)) v.id,
        ]);
      }
    }
    if (gone.isNotEmpty && ref.mounted) await _library.removeAll(gone);
  }
}
