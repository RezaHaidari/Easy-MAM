import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/json.dart';
import '../../data/cloud/cloud_api_favorites.dart';
import '../../data/cloud/cloud_models.dart';
import '../library/library_controller.dart';
import 'cloud_account.dart';
import 'search/search_home.dart' show pinnedFoldersProvider;

/// Where bookmarks are kept: unknown until the server answered whether it keeps them.
enum BookmarkMode { unknown, server, local }

/// One bookmark in a list (the web's `BookmarkRow`).
class BookmarkRow {
  const BookmarkRow({
    required this.folder,
    required this.id,
    required this.name,
    required this.type,
    required this.addedAt,
    this.parentBin,
    this.mediaId = '',
    this.thumbnailUrl = '',
    this.asset,
  });

  final bool folder;
  final int id;
  final String name;

  /// Media type, or `Bin` for a folder.
  final String type;
  final int? parentBin;
  final String addedAt;

  /// Media ID and thumbnail: known only for bookmarks kept on this device.
  final String mediaId;
  final String thumbnailUrl;

  /// What was kept of the asset (bookmarks kept on this device).
  final CloudAsset? asset;

  String get key => folder ? 'b:$id' : 'a:$id';

  BookmarkRow copyWith({String? mediaId, String? thumbnailUrl}) => BookmarkRow(
    folder: folder,
    id: id,
    name: name,
    type: type,
    addedAt: addedAt,
    parentBin: parentBin,
    mediaId: mediaId ?? this.mediaId,
    thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
    asset: asset,
  );

  factory BookmarkRow.fromServer(FavoriteItem i) => i.binId != null && i.assetId == null
      ? BookmarkRow(
          folder: true,
          id: i.binId!,
          name: i.name,
          type: 'Bin',
          parentBin: i.parentBin,
          addedAt: i.createdAt,
        )
      : BookmarkRow(
          folder: false,
          id: i.assetId ?? 0,
          name: i.name,
          type: i.type ?? 'File',
          parentBin: i.parentBin,
          addedAt: i.createdAt,
        );
}

class BookmarksState {
  const BookmarksState({
    this.mode = BookmarkMode.unknown,
    this.overrides = const {},
    this.local = const [],
    this.revision = 0,
  });

  final BookmarkMode mode;

  /// Toggles made here since the project was opened, by `a:<id_asset>` / `b:<id_bin>`.
  final Map<String, bool> overrides;

  /// Bookmarked assets kept on this device (servers without the API), newest first.
  final List<CloudAsset> local;

  /// Bumped after every change on the server, so bookmark lists load again.
  final int revision;

  /// Whether asset [id] is bookmarked; [isFavorite] is the list row's `is_favorite` flag.
  bool asset(int id, {bool? isFavorite}) {
    bool inLocal() => local.any((a) => a.id == id);
    if (mode == BookmarkMode.local) return inLocal();
    return overrides['a:$id'] ?? isFavorite ?? (mode == BookmarkMode.unknown && inLocal());
  }

  /// Whether folder [id] is bookmarked on the server (local mode: see [Bookmarks.folder]).
  bool folderOnServer(int id, {bool? isFavorite}) => overrides['b:$id'] ?? (isFavorite ?? false);

  BookmarksState copyWith({BookmarkMode? mode, Map<String, bool>? overrides, List<CloudAsset>? local, int? revision}) =>
      BookmarksState(
        mode: mode ?? this.mode,
        overrides: overrides ?? this.overrides,
        local: local ?? this.local,
        revision: revision ?? this.revision,
      );
}

/// A bookmark change that did not go through on the server.
class BookmarkError implements Exception {
  const BookmarkError(this.failed);
  final int failed;

  @override
  String toString() => '$failed bookmark change(s) failed';
}

/// The row flag of a server list (`is_favorite`), when the server sends one.
bool? isFavoriteFlag(JsonMap raw) => raw['is_favorite'] is bool ? raw['is_favorite'] as bool : null;

final bookmarksProvider = NotifierProvider<Bookmarks, BookmarksState>(Bookmarks.new);

/// Bookmarked assets and folders (the web's `lib/favorites.ts`). The server keeps them per user
/// and project (`UserFavorite/*`) and marks list rows with `is_favorite`; a toggle here shows at
/// once (an override over the row's flag) without reloading any list. Servers without the API
/// keep the earlier behaviour: bookmarked assets on this device, and folders pinned to the start
/// page.
///
/// Results views and Find/Work read [BookmarksState.asset] / [folder] and call [setAssets] /
/// [setFolders]; Saved lists them with [bookmarkListProvider].
class Bookmarks extends Notifier<BookmarksState> {
  static const _parallel = 4;
  var _generation = 0;

  @override
  BookmarksState build() {
    final project = ref.watch(cloudAccountProvider.select((s) => s.signedIn ? s.project?.id : null));
    final generation = ++_generation;
    final local = _readLocal();
    if (project != null) unawaited(_probe(generation));
    return BookmarksState(local: local);
  }

  (String, int)? get _where {
    final project = ref.read(cloudAccountProvider).project;
    if (project == null) return null;
    return (ref.read(cloudClientProvider).server, project.id);
  }

  List<CloudAsset> _readLocal() {
    final where = _where;
    if (where == null) return const [];
    return [
      for (final j in ref.read(libraryProvider).store.cloudFavorites(where.$1, where.$2)) CloudAsset.fromJson(j),
    ];
  }

  Future<void> _probe(int generation) async {
    final api = ref.read(cloudApiProvider);
    final server = await api.favoritesAvailable();
    if (!ref.mounted || generation != _generation) return;
    if (!server) {
      state = state.copyWith(mode: BookmarkMode.local);
      return;
    }
    // The server list replaces this device's bookmarks; pinned folders become folder bookmarks.
    final where = _where;
    if (where != null) {
      final store = ref.read(libraryProvider).store;
      for (final a in state.local) {
        store.setCloudFavorite(where.$1, where.$2, a.id, null);
      }
    }
    state = state.copyWith(mode: BookmarkMode.server, local: const []);
    final pins = ref.read(pinnedFoldersProvider);
    if (pins.isEmpty) return;
    final failed = await _settle(pins, (p) => api.addFavorite(bin: p.$1));
    if (!ref.mounted || generation != _generation) return;
    final pinned = ref.read(pinnedFoldersProvider.notifier);
    for (final p in pins) {
      if (!failed.contains(p) && pinned.has(p.$1)) pinned.toggle(p.$1, p.$2);
    }
    state = state.copyWith(revision: state.revision + 1);
  }

  /// The server's answer, waiting for it when a toggle comes before it.
  Future<BookmarkMode> _resolveMode() async {
    if (state.mode != BookmarkMode.unknown) return state.mode;
    final server = await ref.read(cloudApiProvider).favoritesAvailable();
    if (!ref.mounted) return BookmarkMode.local;
    if (state.mode == BookmarkMode.unknown) {
      state = state.copyWith(mode: server ? BookmarkMode.server : BookmarkMode.local);
    }
    return state.mode;
  }

  /// Runs [call] a few at a time; the items whose call failed.
  static Future<List<T>> _settle<T>(List<T> items, Future<void> Function(T item) call) async {
    final failed = <T>[];
    var next = 0;
    Future<void> worker() async {
      while (next < items.length) {
        final item = items[next++];
        try {
          await call(item);
        } on Object {
          failed.add(item);
        }
      }
    }

    await Future.wait([for (var i = 0; i < _parallel && i < items.length; i++) worker()]);
    return failed;
  }

  /// Shows the change at once, sends it, and puts back what failed.
  Future<void> _apply(String prefix, List<int> ids, bool on, Future<void> Function(int id) call) async {
    if (ids.isEmpty) return;
    final generation = _generation;
    state = state.copyWith(overrides: {...state.overrides, for (final id in ids) '$prefix:$id': on});
    final failed = await _settle(ids, call);
    if (!ref.mounted || generation != _generation) return;
    state = state.copyWith(
      revision: state.revision + 1,
      overrides: {...state.overrides, for (final id in failed) '$prefix:$id': !on},
    );
    if (failed.isNotEmpty) throw BookmarkError(failed.length);
  }

  /// Whether folder [id] is bookmarked (pinned to the start page on servers without bookmarks).
  bool folder(int id, {bool? isFavorite}) => state.mode == BookmarkMode.local
      ? ref.read(pinnedFoldersProvider.notifier).has(id)
      : state.folderOnServer(id, isFavorite: isFavorite);

  /// Bookmarks ([on]) or removes [list]; throws [BookmarkError] with the number that failed.
  Future<void> setAssets(List<CloudAsset> list, bool on) async {
    final changing = [
      for (final a in list)
        if (state.asset(a.id, isFavorite: isFavoriteFlag(a.raw)) != on) a,
    ];
    if (changing.isEmpty) return;
    if (await _resolveMode() == BookmarkMode.local) {
      final where = _where;
      if (where == null) return;
      final store = ref.read(libraryProvider).store;
      for (final a in changing) {
        store.setCloudFavorite(where.$1, where.$2, a.id, on ? snapshot(a) : null);
      }
      state = state.copyWith(local: _readLocal());
      return;
    }
    final api = ref.read(cloudApiProvider);
    await _apply('a', [for (final a in changing) a.id], on, (id) => on ? api.addFavorite(asset: id) : api.removeFavorite(asset: id));
  }

  /// Bookmarks ([on]) or removes folders ([id], [name]).
  Future<void> setFolders(List<({int id, String name})> list, bool on) async {
    final changing = [
      for (final b in list)
        if (folder(b.id) != on) b,
    ];
    if (changing.isEmpty) return;
    if (await _resolveMode() == BookmarkMode.local) {
      final pins = ref.read(pinnedFoldersProvider.notifier);
      for (final b in changing) {
        if (pins.has(b.id) != on) pins.toggle(b.id, b.name);
      }
      state = state.copyWith(revision: state.revision + 1);
      return;
    }
    final api = ref.read(cloudApiProvider);
    await _apply('b', [for (final b in changing) b.id], on, (id) => on ? api.addFavorite(bin: id) : api.removeFavorite(bin: id));
  }

  /// Bookmarks [asset], or removes it when it is bookmarked; whether it is bookmarked now.
  Future<bool> toggleAsset(CloudAsset asset) async {
    final on = !state.asset(asset.id, isFavorite: isFavoriteFlag(asset.raw));
    await setAssets([asset], on);
    return on;
  }

  /// Bookmark lists load again (a bookmarked folder was renamed or deleted).
  void refresh() => state = state.copyWith(revision: state.revision + 1);

  /// [a] as the server describes it (what [CloudAsset.fromJson] reads back), with when it was
  /// bookmarked.
  static JsonMap snapshot(CloudAsset a) => {
    ...a.raw,
    'id_asset': a.id,
    'name': a.name,
    'type': switch (a.kind) {
      CloudMediaKind.video => 'Video',
      CloudMediaKind.image => 'Image',
      CloudMediaKind.audio => 'Audio',
      CloudMediaKind.other => a.raw['type'] is String ? a.raw['type'] : 'Document',
    },
    'id_parent_bin': ?a.binId,
    'thumbnailUrl': ?a.thumbnailUrl,
    'proxyUrl': ?a.proxyUrl,
    'file_size': a.size,
    'real_duration': (a.durationSec * 1000).round(),
    'width': a.width,
    'height': a.height,
    if (a.created != null) 'createDate': a.created!.toIso8601String(),
    'extension': a.extension,
    'security_status': ?a.securityStatus,
    'description': a.description,
    'fps': a.fps,
    'bookmarkedAt': a.raw['bookmarkedAt'] ?? DateTime.now().toUtc().toIso8601String(),
  };
}

/// The same query answered from this device (servers without bookmarks).
({int total, List<BookmarkRow> rows}) localBookmarks(
  List<CloudAsset> assets,
  List<(int, String)> pins,
  FavoriteQuery q,
) {
  final text = q.searchText.trim().toLowerCase();
  final rows = [
    if (q.type != 'Bin')
      for (final a in assets)
        BookmarkRow(
          folder: false,
          id: a.id,
          name: a.name,
          type: a.raw['type'] is String ? a.raw['type'] as String : 'File',
          addedAt: a.raw['bookmarkedAt'] is String ? a.raw['bookmarkedAt'] as String : '',
          mediaId: a.raw['id'] is String ? a.raw['id'] as String : '',
          thumbnailUrl: a.thumbnailUrl ?? '',
          asset: a,
        ),
    if (q.type != 'Asset')
      for (final (id, name) in pins) BookmarkRow(folder: true, id: id, name: name, type: 'Bin', addedAt: ''),
  ].where((r) => text.isEmpty || r.name.toLowerCase().contains(text)).toList();
  final dir = q.descending ? -1 : 1;
  rows.sort((x, y) => dir * (q.sortBy == 'name' ? x.name.toLowerCase().compareTo(y.name.toLowerCase()) : x.addedAt.compareTo(y.addedAt)));
  final start = q.pageIndex * q.pageSize;
  return (
    total: rows.length,
    rows: rows.sublist(start.clamp(0, rows.length), (start + q.pageSize).clamp(0, rows.length)),
  );
}

/// A page of bookmarks, from the server or from this device.
class BookmarkList {
  const BookmarkList({this.rows = const [], this.total = 0, this.pending = false, this.error = false});
  final List<BookmarkRow> rows;
  final int total;
  final bool pending;
  final bool error;
}

final _serverBookmarksProvider = FutureProvider.autoDispose.family<FavoritePage, (int, FavoriteQuery)>((ref, key) {
  final link = ref.keepAlive();
  final timer = Timer(const Duration(seconds: 30), link.close);
  ref.onDispose(timer.cancel);
  return ref.read(cloudApiProvider).favorites(key.$2);
});

/// The bookmarks [q] asks for (the web's `useBookmarkList`); the previous page stays shown while
/// the next one loads.
final bookmarkListProvider = Provider.autoDispose.family<BookmarkList, FavoriteQuery>((ref, q) {
  final s = ref.watch(bookmarksProvider);
  if (s.mode == BookmarkMode.local) {
    final local = localBookmarks(s.local, ref.watch(pinnedFoldersProvider), q);
    return BookmarkList(rows: local.rows, total: local.total);
  }
  if (s.mode == BookmarkMode.unknown) return const BookmarkList(pending: true);
  final page = ref.watch(_serverBookmarksProvider((s.revision, q)));
  return page.when(
    data: (p) => BookmarkList(rows: [for (final i in p.items) BookmarkRow.fromServer(i)], total: p.total),
    loading: () => BookmarkList(
      rows: [for (final i in page.value?.items ?? const <FavoriteItem>[]) BookmarkRow.fromServer(i)],
      total: page.value?.total ?? 0,
      pending: true,
    ),
    error: (_, _) => const BookmarkList(error: true),
  );
});

final cloudFavoritesProvider = NotifierProvider<CloudFavorites, List<CloudAsset>>(CloudFavorites.new);

/// The bookmarked cloud files as a list of assets, for views made before [bookmarksProvider]
/// (they move to it): this device's bookmarks, or the newest hundred on the server, with the
/// toggles made here applied.
class CloudFavorites extends Notifier<List<CloudAsset>> {
  final _known = <int, CloudAsset>{};
  List<CloudAsset> _server = const [];

  @override
  List<CloudAsset> build() {
    final s = ref.watch(bookmarksProvider);
    if (s.mode != BookmarkMode.server) return s.local;
    ref.listen(
      bookmarksProvider.select((s) => s.revision),
      (_, _) => unawaited(_fetch()),
      fireImmediately: _server.isEmpty,
    );
    return _apply(s);
  }

  Future<void> _fetch() async {
    try {
      final page = await ref.read(cloudApiProvider).favorites(const FavoriteQuery(pageSize: 100, type: 'Asset'));
      if (!ref.mounted) return;
      _server = [
        for (final i in page.items)
          _known[i.assetId!] ??
              CloudAsset.fromJson({'id_asset': i.assetId, 'name': i.name, 'type': i.type, 'id_parent_bin': i.parentBin}),
      ];
      state = _apply(ref.read(bookmarksProvider));
    } on Object {
      // Kept as it was; the stars of list rows still come from their own flag.
    }
  }

  List<CloudAsset> _apply(BookmarksState s) {
    final ids = {for (final a in _server) a.id};
    return [
      for (final e in s.overrides.entries)
        if (e.value && e.key.startsWith('a:') && !ids.contains(int.parse(e.key.substring(2))))
          ?_known[int.parse(e.key.substring(2))],
      for (final a in _server)
        if (s.overrides['a:${a.id}'] != false) a,
    ];
  }

  bool has(int id) => ref.read(bookmarksProvider).asset(id) || state.any((a) => a.id == id);

  /// Bookmarks [assets] ([on]) or removes them.
  void set(Iterable<CloudAsset> assets, bool on) {
    for (final a in assets) {
      _known[a.id] = a;
    }
    unawaited(ref.read(bookmarksProvider.notifier).setAssets(assets.toList(), on).catchError((Object _) {}));
  }

  /// Bookmarks [asset], or removes it when it is bookmarked; whether it is bookmarked now.
  bool toggle(CloudAsset asset) {
    final on = !has(asset.id);
    set([asset], on);
    return on;
  }

  /// [a] as the server describes it (what [CloudAsset.fromJson] reads back).
  static JsonMap snapshot(CloudAsset a) => Bookmarks.snapshot(a);
}
