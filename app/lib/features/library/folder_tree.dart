import 'package:path/path.dart' as p;

import '../../data/db/item_store.dart';
import '../../domain/entities/library_source.dart';

enum FolderKind { root, photos, album, directory }

/// A folder of the library as it is on the device: a real directory, the Photos library
/// or one of its albums. Holds counts only; its items are read a page at a time with
/// [query].
class FolderNode {
  FolderNode({
    required this.id,
    required this.name,
    required this.kind,
    this.path,
    this.source,
    this.query,
    this.count = 0,
    this.poster,
  });

  /// Unique within the tree (used to navigate).
  final String id;
  final String name;
  final FolderKind kind;

  /// The directory (kind [FolderKind.directory]).
  final String? path;

  /// The watched source this folder is the root of.
  final LibrarySource? source;

  /// Its own items (null when it holds none directly).
  LibraryQuery? query;

  /// Items directly in it, and a poster of one of them.
  int count;
  String? poster;

  final children = <FolderNode>[];
  final _byId = <String, FolderNode>{};
  FolderNode? parent;

  /// Every folder by id (filled on the root).
  final _index = <String, FolderNode>{};

  void _add(FolderNode child) {
    children.add(child);
    _byId[child.id] = child;
    child.parent = this;
  }

  FolderNode? _child(String id) => _byId[id];

  /// Every item in it and its subfolders.
  late final int total = count + children.fold(0, (sum, c) => sum + c.total);

  /// Shown on the folder's tile.
  String? get cover => poster ?? children.map((c) => c.cover).nonNulls.firstOrNull;

  FolderNode? find(String id) => this.id == id ? this : _index[id];

  /// The folders from the root to [id] (inclusive), for breadcrumbs.
  List<FolderNode> pathTo(String id) {
    final node = find(id);
    if (node == null) return const [];
    final out = <FolderNode>[];
    for (FolderNode? n = node; n != null; n = n.parent) {
      out.insert(0, n);
    }
    return out;
  }

  void _indexFrom(FolderNode node) {
    for (final c in node.children) {
      _index[c.id] = c;
      _indexFrom(c);
    }
  }

  void _sort() {
    children.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    for (final c in children) {
      c._sort();
    }
  }
}

/// The library by folders: the Photos library (with its albums), each watched folder,
/// and the folders that files added one by one are in. Built from per-folder counts (one
/// query), so it costs as much as there are folders, not items. Chains of folders that
/// hold nothing but one folder are folded ("Users › me › Movies › Trip" becomes "Trip").
///
/// [dirs] are stored folder paths; [resolve] gives their real paths.
FolderNode buildFolderTree({
  required List<DirStat> dirs,
  required List<DirStat> albums,
  required (int, String?) photos,
  required List<LibrarySource> sources,
  required String Function(String stored) resolve,
  required String photosName,
  required String everythingName,
}) {
  final root = FolderNode(id: '', name: '', kind: FolderKind.root);

  // Photos library and albums.
  if (photos.$1 > 0) {
    final node = FolderNode(
      id: 'photos',
      name: photosName,
      kind: FolderKind.photos,
      source: sources.where((s) => s.kind == SourceKind.photos).firstOrNull,
      query: const LibraryQuery(photos: true),
      count: photos.$1,
      poster: photos.$2,
    );
    for (final a in albums) {
      node._add(
        FolderNode(
          id: 'photos/album:${a.dir}',
          name: a.dir,
          kind: FolderKind.album,
          query: LibraryQuery(album: a.dir),
          count: a.count,
          poster: a.poster,
        ),
      );
    }
    root._add(node);
  }

  // Watched folders are roots of their own; everything else hangs off its drive.
  final roots = <FolderNode>[
    for (final s in sources)
      if ((s.kind == SourceKind.folder || s.kind == SourceKind.everything) && s.path != null)
        FolderNode(
          id: s.path!,
          name: s.kind == SourceKind.everything ? everythingName : s.name,
          kind: FolderKind.directory,
          path: s.path,
          source: s,
        ),
  ]..sort((a, b) => b.path!.length.compareTo(a.path!.length)); // innermost first
  final drives = <String, FolderNode>{};
  for (final d in dirs) {
    final dir = resolve(d.dir);
    final top =
        roots.where((r) => dir == r.path || p.isWithin(r.path!, dir)).firstOrNull ??
        drives.putIfAbsent(p.rootPrefix(dir), () {
          final prefix = p.rootPrefix(dir);
          return FolderNode(id: prefix, name: prefix, kind: FolderKind.directory, path: prefix);
        });
    final node = _folderFor(top, dir);
    node
      ..count = d.count
      ..poster = d.poster
      ..query = LibraryQuery(dir: d.dir);
  }
  for (final r in roots) {
    if (r.count > 0 || r.children.isNotEmpty) root._add(r);
  }
  for (final drive in drives.values) {
    for (final top in _foldTop(drive)) {
      root._add(top);
    }
  }
  root
    .._sort()
    .._indexFrom(root);
  return root;
}

/// The folder at [dir] under [top] (the folder at `top.path`), creating the ones between.
FolderNode _folderFor(FolderNode top, String dir) {
  final rel = p.relative(dir, from: top.path!);
  var node = top;
  if (rel == '.') return node;
  var path = top.path!;
  for (final part in p.split(rel)) {
    path = p.join(path, part);
    var child = node._child(path);
    if (child == null) {
      child = FolderNode(id: path, name: part, kind: FolderKind.directory, path: path);
      node._add(child);
    }
    node = child;
  }
  return node;
}

/// The highest folders worth showing: down from the drive while a folder holds no
/// files and only one folder.
List<FolderNode> _foldTop(FolderNode drive) {
  var node = drive;
  while (node.count == 0 && node.children.length == 1) {
    node = node.children.single;
  }
  return node == drive && drive.count == 0 ? drive.children : [node];
}
