import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/app_paths.dart';
import '../../core/json.dart';
import '../../domain/entities/video_item.dart';
import 'sqlite.dart';
import 'text_index.dart';

/// A marker (a moment) or a trim (a range, [start] to [end]) on a library video, in seconds.
typedef LocalMark = ({int id, String name, double start, double end, String note, bool marker});

/// Which items a list shows.
enum KindFilter { all, videos, images }

/// A view of the library: one kind, one folder (or Photos album), newest first.
/// The order of a library list (the web's sort menu).
enum LibrarySort {
  newest('added DESC, id'),
  oldest('added ASC, id'),
  nameAz('name COLLATE NOCASE ASC, id'),
  nameZa('name COLLATE NOCASE DESC, id'),
  longest("json_extract(data, '\$.duration_sec') DESC, added DESC, id"),
  shortest("json_extract(data, '\$.duration_sec') ASC, added DESC, id"),
  largest('size DESC, added DESC, id');

  const LibrarySort(this.orderBy);
  final String orderBy;
}

/// A collection of the library besides folders: the user's favourites, or what was opened
/// lately (most recent first).
enum LibraryCollection { favorites, recent }

class LibraryQuery {
  const LibraryQuery({
    this.kind = KindFilter.all,
    this.dir,
    this.album,
    this.photos = false,
    this.sort = LibrarySort.newest,
    this.collection,
  });

  final KindFilter kind;
  final LibrarySort sort;
  final LibraryCollection? collection;

  /// Items directly in this folder (stored form of the path).
  final String? dir;

  /// Items in this Photos album.
  final String? album;

  /// Every Photos item.
  final bool photos;

  @override
  bool operator ==(Object other) =>
      other is LibraryQuery &&
      other.kind == kind &&
      other.dir == dir &&
      other.album == album &&
      other.photos == photos &&
      other.sort == sort &&
      other.collection == collection;

  @override
  int get hashCode => Object.hash(kind, dir, album, photos, sort, collection);

  LibraryQuery copyWith({LibrarySort? sort}) =>
      LibraryQuery(kind: kind, dir: dir, album: album, photos: photos, sort: sort ?? this.sort, collection: collection);

  /// The ORDER BY of this query: lately opened first in [LibraryCollection.recent].
  String get orderBy => collection == LibraryCollection.recent
      ? '(SELECT at FROM item_recent r WHERE r.id = items.id) DESC, id'
      : sort.orderBy;

  (String, List<Object?>) where() {
    final parts = <String>[];
    final args = <Object?>[];
    switch (kind) {
      case KindFilter.videos:
        parts.add('kind = 0');
      case KindFilter.images:
        parts.add('kind = 1');
      case KindFilter.all:
        break;
    }
    if (dir != null) {
      parts.add('dir = ?');
      args.add(dir);
    }
    if (photos) parts.add(photosCondition);
    if (album != null) {
      parts.add('id IN (SELECT id FROM item_albums WHERE album = ?)');
      args.add(album);
    }
    switch (collection) {
      case LibraryCollection.favorites:
        parts.add('id IN (SELECT id FROM item_favorites)');
      case LibraryCollection.recent:
        parts.add('id IN (SELECT id FROM item_recent)');
      case null:
        break;
    }
    return (parts.isEmpty ? '' : 'WHERE ${parts.join(' AND ')}', args);
  }
}

/// Every Photos item (`photos://…`), as a range of the path index ('0' follows '/'; LIKE
/// would read every row).
const photosCondition = "path >= 'photos://' AND path < 'photos:/0'";

/// [column] is [path] or anything under it, by its index (see [photosCondition]).
(String, List<Object?>) underPath(String column, String path) =>
    ('($column = ? OR ($column > ? AND $column < ?))', [path, '$path/', '${path}0']);

/// A library item's copy in Easy MAM Cloud.
class CloudLink {
  const CloudLink({required this.server, required this.project, required this.asset, this.bin, required this.uploaded});

  final String server;
  final int project;
  final int asset;
  final int? bin;
  final DateTime uploaded;
}

/// Counts of a folder for the folders view.
class DirStat {
  const DirStat(this.dir, this.count, this.poster);
  final String dir;
  final int count;
  final String? poster;
}

/// The library, kept in SQLite: millions of items, read a page at a time, with the
/// items in use cached. Paths are kept in their stored form (see [AppPaths.toStored]).
///
/// One connection per isolate; scans open their own ([ItemStore.open] on the same file).
class ItemStore {
  ItemStore._(this.db, this.paths, this.file);

  factory ItemStore.open(String file, AppPaths paths) {
    final db = Database.open(file);
    _migrate(db);
    return ItemStore._(db, paths, file);
  }

  final Database db;
  final AppPaths paths;
  final String file;

  /// The words of every analysis, for searching (same database).
  late final TextIndex text = TextIndex.open(db);

  static const _cacheSize = 4000;
  final _cache = <String, VideoItem>{}; // insertion-ordered: the oldest goes first
  final _versions = <String, int>{};
  var _version = 0;

  static void _migrate(Database db) {
    db.execute('''CREATE TABLE IF NOT EXISTS items(
      id TEXT PRIMARY KEY,
      path TEXT NOT NULL UNIQUE,
      dir TEXT NOT NULL,
      name TEXT NOT NULL,
      kind INTEGER NOT NULL,
      source TEXT,
      added INTEGER NOT NULL,
      modified INTEGER,
      size INTEGER NOT NULL DEFAULT 0,
      key TEXT,
      poster INTEGER NOT NULL DEFAULT 0,
      pending INTEGER NOT NULL DEFAULT 0,
      priority INTEGER NOT NULL DEFAULT 0,
      analyzed INTEGER NOT NULL DEFAULT 0,
      poster_path TEXT,
      proxy_bytes INTEGER NOT NULL DEFAULT 0,
      data TEXT NOT NULL)''');
    db.execute('CREATE INDEX IF NOT EXISTS items_added ON items(added DESC, id)');
    db.execute('CREATE INDEX IF NOT EXISTS items_kind ON items(kind, added DESC, id)');
    db.execute('CREATE INDEX IF NOT EXISTS items_dir ON items(dir, added DESC, id)');
    db.execute('CREATE INDEX IF NOT EXISTS items_source ON items(source)');
    db.execute('CREATE INDEX IF NOT EXISTS items_key ON items(key)');
    db.execute('CREATE INDEX IF NOT EXISTS items_pending ON items(priority DESC, added DESC) WHERE pending = 1');
    db.execute('CREATE INDEX IF NOT EXISTS items_no_poster ON items(added DESC) WHERE poster = 0');
    db.execute('CREATE TABLE IF NOT EXISTS item_albums(album TEXT NOT NULL, id TEXT NOT NULL, PRIMARY KEY(album, id))');
    db.execute('CREATE INDEX IF NOT EXISTS item_albums_id ON item_albums(id)');
    db.execute('CREATE INDEX IF NOT EXISTS items_analyzed ON items(key) WHERE analyzed = 1');
    // Items uploaded to Easy MAM Cloud: which asset of which project holds them.
    db.execute(
      'CREATE TABLE IF NOT EXISTS cloud_links(item_id TEXT PRIMARY KEY, server TEXT NOT NULL, project INTEGER NOT NULL, '
      'asset INTEGER NOT NULL, bin INTEGER, uploaded INTEGER NOT NULL)',
    );
    db.execute('CREATE INDEX IF NOT EXISTS cloud_links_asset ON cloud_links(server, project, asset)');
    // The user's favourites, and the items opened lately (when).
    db.execute('CREATE TABLE IF NOT EXISTS item_favorites(id TEXT PRIMARY KEY, at INTEGER NOT NULL)');
    db.execute('CREATE TABLE IF NOT EXISTS item_recent(id TEXT PRIMARY KEY, at INTEGER NOT NULL)');
    // Markers and trims the user put on a video (as the cloud keeps them for its files).
    db.execute(
      'CREATE TABLE IF NOT EXISTS item_marks(id INTEGER PRIMARY KEY AUTOINCREMENT, item TEXT NOT NULL, '
      "name TEXT NOT NULL, start REAL NOT NULL, end REAL NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT '', "
      'marker INTEGER NOT NULL DEFAULT 0)',
    );
    db.execute('CREATE INDEX IF NOT EXISTS item_marks_item ON item_marks(item, start)');
    // Cloud files the user starred (per server and project, as the web keeps them).
    db.execute(
      'CREATE TABLE IF NOT EXISTS cloud_favorites(server TEXT NOT NULL, project INTEGER NOT NULL, '
      'asset INTEGER NOT NULL, data TEXT NOT NULL, at INTEGER NOT NULL, PRIMARY KEY(server, project, asset))',
    );
    // Small preferences kept as JSON by key (saved and recent searches, the filter layout).
    db.execute('CREATE TABLE IF NOT EXISTS prefs(key TEXT PRIMARY KEY, data TEXT NOT NULL)');

    // Counts kept by triggers (every connection's writes, scans included): reading them
    // costs nothing, where counting a million rows would hold up the UI each time.
    db.transaction(() {
      final fresh = db.scalar("SELECT 1 FROM sqlite_master WHERE name = 'item_stats'") == null;
      db.execute(
        'CREATE TABLE IF NOT EXISTS item_stats(id INTEGER PRIMARY KEY CHECK (id = 0), total INTEGER NOT NULL, '
        'images INTEGER NOT NULL, pending INTEGER NOT NULL)',
      );
      if (fresh) {
        db.execute(
          'INSERT INTO item_stats VALUES (0, (SELECT COUNT(*) FROM items), '
          '(SELECT COUNT(*) FROM items WHERE kind = 1), (SELECT COUNT(*) FROM items WHERE pending = 1))',
        );
      }
      db.execute(
        'CREATE TRIGGER IF NOT EXISTS items_added_stats AFTER INSERT ON items BEGIN UPDATE item_stats SET '
        'total = total + 1, images = images + (NEW.kind = 1), pending = pending + (NEW.pending = 1); END',
      );
      db.execute(
        'CREATE TRIGGER IF NOT EXISTS items_removed_stats AFTER DELETE ON items BEGIN UPDATE item_stats SET '
        'total = total - 1, images = images - (OLD.kind = 1), pending = pending - (OLD.pending = 1); END',
      );
      db.execute(
        'CREATE TRIGGER IF NOT EXISTS items_changed_stats AFTER UPDATE OF kind, pending ON items BEGIN '
        'UPDATE item_stats SET images = images + (NEW.kind = 1) - (OLD.kind = 1), '
        'pending = pending + (NEW.pending = 1) - (OLD.pending = 1); END',
      );
    });
  }

  /// Items, images and items waiting to be analysed (kept by triggers: no counting).
  (int, int, int) stats() {
    final r = db.prepare('SELECT total, images, pending FROM item_stats').rows();
    return r.isEmpty ? (0, 0, 0) : (r.first[0]! as int, r.first[1]! as int, r.first[2]! as int);
  }

  /// Bumped on every change (inserts, updates, deletes).
  int get version => _version;

  /// Bumped when items come or go (lists re-read which items they show; an item's own
  /// changes reach its tile through [versionOf]).
  int get structure => _structure;
  var _structure = 0;

  /// Bumped when [id] changes (list tiles rebuild only for their own item).
  int versionOf(String id) => _versions[id] ?? 0;

  // ---- rows <-> items ---------------------------------------------------------------------

  /// Applies [f] to every file path of a saved item (media, poster, proxy, thumbnails).
  static JsonMap mapPaths(JsonMap item, String Function(String) f) {
    final out = Map<String, dynamic>.of(item);
    for (final key in const ['path', 'poster', 'proxy_path']) {
      if (out[key] case final String v) out[key] = f(v);
    }
    if (out['thumbnails'] case final List<dynamic> thumbs) {
      out['thumbnails'] = [
        for (final t in thumbs)
          if (t case final Map<String, dynamic> m) {...m, if (m['path'] case final String v) 'path': f(v)} else t,
      ];
    }
    return out;
  }

  /// The row of [v] (stored paths), in the column order of [_upsertSql].
  static List<Object?> rowOf(VideoItem v, String Function(String) toStored) {
    final stored = toStored(v.path);
    return [
      v.id,
      stored,
      v.isPhotosAsset ? '' : p.dirname(stored),
      v.name,
      v.isImage ? 1 : 0,
      v.sourceId,
      v.addedAt.millisecondsSinceEpoch,
      v.modified?.millisecondsSinceEpoch,
      v.size,
      v.contentKey,
      v.posterPath != null ? 1 : 0,
      v.pendingAnalysis ? 1 : 0,
      0,
      v.analyzedDepth != null || v.indexedWith != null ? 1 : 0,
      v.posterPath == null ? null : toStored(v.posterPath!),
      v.hasProxy ? v.proxyBytes : 0,
      jsonEncode(mapPaths(v.toJson(), toStored)),
    ];
  }

  static const _upsertSql =
      'INSERT INTO items(id, path, dir, name, kind, source, added, modified, size, key, poster, pending, priority, '
      'analyzed, poster_path, proxy_bytes, data) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET path = excluded.path, dir = excluded.dir, name = excluded.name, '
      'kind = excluded.kind, source = excluded.source, modified = excluded.modified, size = excluded.size, '
      'key = excluded.key, poster = excluded.poster, pending = excluded.pending, analyzed = excluded.analyzed, '
      'poster_path = excluded.poster_path, proxy_bytes = excluded.proxy_bytes, data = excluded.data';

  /// The queue flag is its own column (so many items can be queued in one statement).
  VideoItem _decode(String data, Object? pending) =>
      VideoItem.fromJson({...mapPaths(asJsonMap(jsonDecode(data)), paths.resolve), 'pending': pending == 1});

  void _remember(VideoItem v) {
    _cache.remove(v.id);
    _cache[v.id] = v;
    if (_cache.length > _cacheSize) _cache.remove(_cache.keys.first);
  }

  void _touched(String id) {
    _versions[id] = (_versions[id] ?? 0) + 1;
    _version++;
  }

  // ---- reads ------------------------------------------------------------------------------

  VideoItem? get(String id) {
    final cached = _cache.remove(id);
    if (cached != null) {
      _cache[id] = cached;
      return cached;
    }
    final rows = db.prepare('SELECT data, pending FROM items WHERE id = ?').rows([id]);
    if (rows.isEmpty) return null;
    final v = _decode(rows.first[0]! as String, rows.first[1]);
    _remember(v);
    return v;
  }

  /// An item with this engine key (copies of one file share it).
  VideoItem? byKey(String key) {
    final id = db.scalar('SELECT id FROM items WHERE key = ? ORDER BY added DESC LIMIT 1', [key]);
    return id is String ? get(id) : null;
  }

  /// Analysed items whose words are not in [text] yet (analysed before it existed).
  List<(String, String, String)> notInTextIndex({int limit = 200}) => !text.available
      ? const []
      : [
          for (final r
              in db
                  .prepare(
                    'SELECT id, path, key FROM items WHERE analyzed = 1 AND key IS NOT NULL '
                    'AND key NOT IN (SELECT key FROM notes_keys) LIMIT ?',
                  )
                  .rows([limit]))
            (r[0]! as String, paths.resolve(r[1]! as String), r[2]! as String),
        ];

  VideoItem? byPath(String path) {
    final id = db.scalar('SELECT id FROM items WHERE path = ?', [paths.toStored(path)]);
    return id is String ? get(id) : null;
  }

  /// Of [paths], the ones already in the library.
  Set<String> existing(Iterable<String> paths) {
    final out = <String>{};
    final stmt = db.prepare('SELECT 1 FROM items WHERE path = ?');
    for (final path in paths) {
      if (stmt.rows([this.paths.toStored(path)]).isNotEmpty) out.add(path);
    }
    return out;
  }

  int count([LibraryQuery q = const LibraryQuery()]) {
    if (q.dir == null && q.album == null && !q.photos && q.collection == null) {
      final (total, images, _) = stats();
      return switch (q.kind) {
        KindFilter.all => total,
        KindFilter.images => images,
        KindFilter.videos => total - images,
      };
    }
    final (where, args) = q.where();
    return (db.scalar('SELECT COUNT(*) FROM items $where', args) as int?) ?? 0;
  }

  /// Ids of a page of [q], in its order (newest first by default).
  List<String> ids(LibraryQuery q, {int offset = 0, int limit = 100}) {
    final (where, args) = q.where();
    return [
      for (final r in db.prepare('SELECT id FROM items $where ORDER BY ${q.orderBy} LIMIT ? OFFSET ?').rows([
        ...args,
        limit,
        offset,
      ]))
        r[0]! as String,
    ];
  }

  /// A page of [q] as items (cached for the tiles that show them).
  List<VideoItem> page(LibraryQuery q, {int offset = 0, int limit = 100}) {
    final (where, args) = q.where();
    final out = <VideoItem>[];
    for (final r
        in db.prepare('SELECT id, data, pending FROM items $where ORDER BY ${q.orderBy} LIMIT ? OFFSET ?').rows([
          ...args,
          limit,
          offset,
        ])) {
      final id = r[0]! as String;
      final v = _cache[id] ?? _decode(r[1]! as String, r[2]);
      _remember(v);
      out.add(v);
    }
    return out;
  }

  /// Every item (small libraries and tests; prefer [page]).
  List<VideoItem> all() => page(const LibraryQuery(), limit: 1 << 30);

  /// The item next to [id] in [q] (newer: -1, older: +1).
  String? neighbour(String id, LibraryQuery q, int step) {
    final v = get(id);
    if (v == null) return null;
    final (where, args) = q.where();
    final cond = step > 0 ? '(added < ? OR (added = ? AND id > ?))' : '(added > ? OR (added = ? AND id < ?))';
    final order = step > 0 ? 'added DESC, id' : 'added ASC, id DESC';
    final filter = where.isEmpty ? 'WHERE $cond' : '$where AND $cond';
    final t = v.addedAt.millisecondsSinceEpoch;
    return db.scalar('SELECT id FROM items $filter ORDER BY $order LIMIT 1', [...args, t, t, id]) as String?;
  }

  /// Items waiting to be analysed, best first: asked for (priority), then newest.
  /// [videos] = false while there is no frame encoder (videos need one).
  String? nextPending({Set<String> skip = const {}, bool videos = true}) {
    final kind = videos ? '' : 'AND kind = 1';
    final stmt = db.prepare('SELECT id FROM items WHERE pending = 1 $kind ORDER BY priority DESC, added DESC LIMIT ?');
    final batch = skip.length + 1;
    for (final r in stmt.rows([batch])) {
      final id = r[0]! as String;
      if (!skip.contains(id)) return id;
    }
    return null;
  }

  /// Items matching a condition on the columns.
  int countWhere(String condition, [List<Object?> args = const []]) =>
      (db.scalar('SELECT COUNT(*) FROM items WHERE $condition', args) as int?) ?? 0;

  /// Where [id] is in [q] (0 = newest).
  int positionOf(String id, LibraryQuery q) {
    final v = get(id);
    if (v == null) return 0;
    final (where, args) = q.where();
    final t = v.addedAt.millisecondsSinceEpoch;
    final cond = '(added > ? OR (added = ? AND id < ?))';
    return (db.scalar('SELECT COUNT(*) FROM items ${where.isEmpty ? 'WHERE $cond' : '$where AND $cond'}', [
          ...args,
          t,
          t,
          id,
        ]) as int?) ??
        0;
  }

  /// Queues every item matching [condition] for analysis (one statement, any number).
  int markPending(String condition, [List<Object?> args = const []]) {
    final n = db.execute('UPDATE items SET pending = 1 WHERE pending = 0 AND $condition', args);
    _cache.clear();
    _version++;
    return n;
  }

  int pendingCount() => stats().$3;

  /// Items without a poster, newest first.
  List<String> withoutPoster({int limit = 64, Set<String> skip = const {}}) => [
    for (final r in db.prepare('SELECT id FROM items WHERE poster = 0 ORDER BY added DESC LIMIT ?').rows([
      limit + skip.length,
    ]))
      if (!skip.contains(r[0])) r[0]! as String,
  ];

  /// Ids matching a custom condition on the columns (maintenance passes).
  List<String> idsWhere(String condition, [List<Object?> args = const [], int limit = 1 << 30]) => [
    for (final r in db.prepare('SELECT id FROM items WHERE $condition LIMIT ?').rows([...args, limit])) r[0]! as String,
  ];

  /// Item counts per folder (stored form), with the newest item's poster.
  List<DirStat> dirStats() => [
    for (final r
        in db.prepare("SELECT dir, COUNT(*), MAX(added), poster_path FROM items WHERE dir != '' GROUP BY dir").rows())
      DirStat(r[0]! as String, r[1]! as int, _resolved(r[3])),
  ];

  /// Photos albums with their counts and newest poster.
  List<DirStat> albumStats() => [
    for (final r
        in db
            .prepare(
              'SELECT a.album, COUNT(*), MAX(i.added), i.poster_path FROM item_albums a '
              'JOIN items i ON i.id = a.id GROUP BY a.album',
            )
            .rows())
      DirStat(r[0]! as String, r[1]! as int, _resolved(r[3])),
  ];

  (int, String?) photosStat() {
    final r = db.prepare('SELECT COUNT(*), MAX(added), poster_path FROM items WHERE $photosCondition').rows().first;
    return (r[0]! as int, _resolved(r[2]));
  }

  // ---- cloud copies -------------------------------------------------------------------------

  Map<String, CloudLink>? _links;

  Map<String, CloudLink> get _cloudLinks => _links ??= {
    for (final r in db.prepare('SELECT item_id, server, project, asset, bin, uploaded FROM cloud_links').rows())
      r[0]! as String: CloudLink(
        server: r[1]! as String,
        project: r[2]! as int,
        asset: r[3]! as int,
        bin: r[4] as int?,
        uploaded: DateTime.fromMillisecondsSinceEpoch(r[5]! as int),
      ),
  };

  /// Where [id]'s file is in the cloud, if it was uploaded.
  CloudLink? cloudLink(String id) => _cloudLinks[id];

  /// The item whose upload became [asset] of [project] on [server].
  String? itemForCloudAsset(String server, int project, int asset) {
    for (final e in _cloudLinks.entries) {
      final l = e.value;
      if (l.asset == asset && l.project == project && l.server == server) return e.key;
    }
    return null;
  }

  void setCloudLink(String id, CloudLink link) {
    db.execute(
      'INSERT OR REPLACE INTO cloud_links(item_id, server, project, asset, bin, uploaded) VALUES (?, ?, ?, ?, ?, ?)',
      [id, link.server, link.project, link.asset, link.bin, link.uploaded.millisecondsSinceEpoch],
    );
    _cloudLinks[id] = link;
    _touched(id);
  }

  // ---- favourites and recently opened ------------------------------------------------------

  bool isFavorite(String id) => db.scalar('SELECT 1 FROM item_favorites WHERE id = ?', [id]) != null;

  /// Marks [ids] as favourites (or not).
  void setFavorite(Iterable<String> ids, bool favorite) {
    final now = DateTime.now().millisecondsSinceEpoch;
    db.transaction(() {
      for (final id in ids) {
        if (favorite) {
          db.execute('INSERT OR IGNORE INTO item_favorites(id, at) VALUES (?, ?)', [id, now]);
        } else {
          db.execute('DELETE FROM item_favorites WHERE id = ?', [id]);
        }
        _touched(id);
      }
    });
    _structure++;
  }

  int get favoriteCount =>
      (db.scalar('SELECT COUNT(*) FROM item_favorites WHERE id IN (SELECT id FROM items)') as int?) ?? 0;

  /// Remembers that [id] was opened now (the newest 200 are kept).
  void markOpened(String id) {
    db.execute('INSERT OR REPLACE INTO item_recent(id, at) VALUES (?, ?)', [id, DateTime.now().millisecondsSinceEpoch]);
    db.execute('DELETE FROM item_recent WHERE id NOT IN (SELECT id FROM item_recent ORDER BY at DESC LIMIT 200)');
    _structure++;
    _version++;
  }

  // ---- cloud favourites --------------------------------------------------------------------

  /// The starred cloud files of [project] on [server], newest first: what was kept of each.
  List<JsonMap> cloudFavorites(String server, int project) => [
    for (final r in db.select(
      'SELECT data FROM cloud_favorites WHERE server = ? AND project = ? ORDER BY at DESC, rowid DESC',
      [server, project],
    ))
      asJsonMap(jsonDecode(r['data']! as String)),
  ];

  /// Stars [asset] (keeping [data] to show it by) or, with [data] null, un-stars it.
  void setCloudFavorite(String server, int project, int asset, JsonMap? data) {
    if (data == null) {
      db.execute('DELETE FROM cloud_favorites WHERE server = ? AND project = ? AND asset = ?', [
        server,
        project,
        asset,
      ]);
    } else {
      db.execute('INSERT OR REPLACE INTO cloud_favorites(server, project, asset, data, at) VALUES (?, ?, ?, ?, ?)', [
        server,
        project,
        asset,
        jsonEncode(data),
        DateTime.now().millisecondsSinceEpoch,
      ]);
    }
  }

  // ---- preferences --------------------------------------------------------------------------

  /// The JSON kept under [key], or null.
  Object? readPref(String key) {
    final rows = db.select('SELECT data FROM prefs WHERE key = ?', [key]);
    return rows.isEmpty ? null : jsonDecode(rows.first['data']! as String);
  }

  /// Keeps [value] (JSON) under [key]; null removes it.
  void writePref(String key, Object? value) => value == null
      ? db.execute('DELETE FROM prefs WHERE key = ?', [key])
      : db.execute('INSERT OR REPLACE INTO prefs(key, data) VALUES (?, ?)', [key, jsonEncode(value)]);

  // ---- markers and trims ------------------------------------------------------------------

  /// The markers and trims of [item], in time order.
  List<LocalMark> marks(String item) => [
    for (final r in db.select('SELECT * FROM item_marks WHERE item = ? ORDER BY start, id', [item]))
      (
        id: r['id']! as int,
        name: r['name']! as String,
        start: (r['start']! as num).toDouble(),
        end: (r['end']! as num).toDouble(),
        note: r['note']! as String,
        marker: r['marker'] == 1,
      ),
  ];

  /// Adds [mark] to [item] (an id of 0 or less) or changes it; returns its id.
  int saveMark(String item, LocalMark mark) {
    final values = [mark.name, mark.start, mark.marker ? 0.0 : mark.end, mark.note, mark.marker ? 1 : 0];
    if (mark.id > 0) {
      db.execute('UPDATE item_marks SET name = ?, start = ?, end = ?, note = ?, marker = ? WHERE id = ?', [
        ...values,
        mark.id,
      ]);
      return mark.id;
    }
    db.execute('INSERT INTO item_marks(item, name, start, end, note, marker) VALUES (?, ?, ?, ?, ?, ?)', [
      item,
      ...values,
    ]);
    return db.scalar('SELECT last_insert_rowid()')! as int;
  }

  void deleteMark(int id) => db.execute('DELETE FROM item_marks WHERE id = ?', [id]);

  void removeCloudLink(String id) {
    db.execute('DELETE FROM cloud_links WHERE item_id = ?', [id]);
    if (_cloudLinks.remove(id) != null) _touched(id);
  }

  /// Keys still used by some item (another copy of a removed file keeps the analysis).
  bool keyInUse(String key) => db.scalar('SELECT 1 FROM items WHERE key = ? LIMIT 1', [key]) != null;

  /// Bytes of all proxies.
  int proxyBytes() => (db.scalar('SELECT TOTAL(proxy_bytes) FROM items') as double?)?.round() ?? 0;

  String? _resolved(Object? stored) => stored is String ? paths.resolve(stored) : null;

  // ---- writes -----------------------------------------------------------------------------

  void put(VideoItem v) {
    if (!_cache.containsKey(v.id) && db.scalar('SELECT 1 FROM items WHERE id = ?', [v.id]) == null) _structure++;
    db.execute(_upsertSql, rowOf(v, paths.toStored));
    _remember(v);
    _touched(v.id);
  }

  void putAll(Iterable<VideoItem> items) {
    _structure++;
    db.transaction(() {
      final stmt = db.prepare(_upsertSql);
      for (final v in items) {
        stmt.run(rowOf(v, paths.toStored));
        _remember(v);
        _touched(v.id);
      }
    });
  }

  /// Ask for [id] to be analysed next.
  void prioritize(String id) {
    db.execute('UPDATE items SET priority = ?, pending = 1 WHERE id = ?', [DateTime.now().millisecondsSinceEpoch, id]);
  }

  /// Removes [ids]; returns the items that were there (for cleaning up their data).
  List<VideoItem> delete(Iterable<String> ids) {
    final gone = <VideoItem>[];
    db.transaction(() {
      final del = db.prepare('DELETE FROM items WHERE id = ?');
      final albums = db.prepare('DELETE FROM item_albums WHERE id = ?');
      final links = db.prepare('DELETE FROM cloud_links WHERE item_id = ?');
      final marks = db.prepare('DELETE FROM item_marks WHERE item = ?');
      for (final id in ids) {
        final v = get(id);
        if (v == null) continue;
        del.run([id]);
        albums.run([id]);
        links.run([id]);
        marks.run([id]);
        _links?.remove(id);
        _cache.remove(id);
        _touched(id);
        gone.add(v);
      }
    });
    if (gone.isNotEmpty) _structure++;
    return gone;
  }

  /// Replaces every Photos item's albums.
  void setAlbums(Map<String, List<String>> albums) {
    db.transaction(() {
      db.execute('DELETE FROM item_albums');
      final ids = {
        for (final r in db.prepare('SELECT id, path FROM items WHERE $photosCondition').rows())
          (r[1]! as String).substring(VideoItem.photosScheme.length): r[0]! as String,
      };
      final insert = db.prepare('INSERT OR IGNORE INTO item_albums(album, id) VALUES (?, ?)');
      for (final MapEntry(key: album, value: assets) in albums.entries) {
        for (final asset in assets) {
          if (ids[asset] case final id?) insert.run([album, id]);
        }
      }
    });
    _version++;
    _structure++;
  }

  /// Dropped from the cache after another connection (a scan) changed rows.
  void invalidate() {
    _cache.clear();
    _version++;
    _structure++;
  }

  void close() => db.close();

  // ---- one-time import of the old library.json ----------------------------------------------

  /// Moves an older library.json into the database (once); returns how many items.
  int importJson(File json) {
    if (!json.existsSync() || count() > 0) return 0;
    final data = asJsonMap(jsonDecode(json.readAsStringSync()));
    final items = [
      for (final v in asJsonList(data['videos'])) VideoItem.fromJson(mapPaths(asJsonMap(v), paths.resolve)),
    ];
    putAll(items);
    json.renameSync('${json.path}.imported');
    return items.length;
  }
}
