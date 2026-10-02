import 'package:path/path.dart' as p;

import '../../domain/entities/library_source.dart';
import '../../domain/entities/video_item.dart';

enum FolderKind { root, photos, album, directory }

/// A folder of the library as it is on the device: a real directory, the Photos library
/// or one of its albums.
class FolderNode {
  FolderNode({required this.id, required this.name, required this.kind, this.path, this.source});

  /// Unique within the tree (used to navigate).
  final String id;
  final String name;
  final FolderKind kind;

  /// The directory (kind [FolderKind.directory]).
  final String? path;

  /// The watched source this folder is the root of.
  final LibrarySource? source;

  final children = <FolderNode>[];

  /// Items directly in this folder, in library order (newest first).
  final items = <VideoItem>[];

  /// Every item in it and its subfolders.
  Iterable<VideoItem> get allItems sync* {
    yield* items;
    for (final c in children) {
      yield* c.allItems;
    }
  }

  int get total => items.length + children.fold(0, (sum, c) => sum + c.total);

  /// Shown on the folder's tile.
  VideoItem? get cover => items.firstOrNull ?? children.map((c) => c.cover).nonNulls.firstOrNull;

  FolderNode? find(String id) {
    if (this.id == id) return this;
    for (final c in children) {
      if (c.find(id) case final f?) return f;
    }
    return null;
  }

  /// The folders from the root to [id] (inclusive), for breadcrumbs.
  List<FolderNode> pathTo(String id) {
    if (this.id == id) return [this];
    for (final c in children) {
      final sub = c.pathTo(id);
      if (sub.isNotEmpty) return [this, ...sub];
    }
    return const [];
  }

  void _sort() {
    children.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    for (final c in children) {
      c._sort();
    }
  }
}

/// The library by folders: the Photos library (with its albums), each watched folder,
/// and the folders that files added one by one are in. Chains of folders that hold
/// nothing but one folder are folded ("Users › me › Movies › Trip" becomes "Trip").
FolderNode buildFolderTree(
  List<VideoItem> items,
  List<LibrarySource> sources, {
  required String photosName,
  required String everythingName,
}) {
  final root = FolderNode(id: '', name: '', kind: FolderKind.root);
  final sourceById = {for (final s in sources) s.id: s};

  // Photos library and albums.
  final photos = [
    for (final v in items)
      if (v.isPhotosAsset) v,
  ];
  if (photos.isNotEmpty) {
    final node = FolderNode(id: 'photos', name: photosName, kind: FolderKind.photos, source: sourceById['photos']);
    node.items.addAll(photos);
    final albums = <String, FolderNode>{};
    for (final v in photos) {
      for (final a in v.albums) {
        albums.putIfAbsent(a, () => FolderNode(id: 'photos/album:$a', name: a, kind: FolderKind.album)).items.add(v);
      }
    }
    node.children.addAll(albums.values);
    root.children.add(node);
  }

  // Files: under their watched folder, or where they are.
  final bySourceRoot = <String, FolderNode>{};
  final loose = <VideoItem>[];
  for (final v in items) {
    if (v.isPhotosAsset) continue;
    final source = v.sourceId == null ? null : sourceById[v.sourceId];
    final base = source?.path;
    if (source == null || base == null || !p.isWithin(base, v.path)) {
      loose.add(v);
      continue;
    }
    final top = bySourceRoot.putIfAbsent(
      base,
      () => FolderNode(
        id: base,
        name: source.kind == SourceKind.everything ? everythingName : source.name,
        kind: FolderKind.directory,
        path: base,
        source: source,
      ),
    );
    _place(top, v);
  }
  root.children.addAll(bySourceRoot.values);

  // Loose files: a tree of their directories (per drive), folded from the top.
  final drives = <String, FolderNode>{};
  for (final v in loose) {
    final prefix = p.rootPrefix(v.path);
    final drive = drives.putIfAbsent(
      prefix,
      () => FolderNode(id: prefix, name: prefix, kind: FolderKind.directory, path: prefix),
    );
    _place(drive, v);
  }
  for (final drive in drives.values) {
    root.children.addAll(_foldTop(drive));
  }
  root._sort();
  return root;
}

/// Puts [v] into the folder of its directory under [top] (the folder at `top.path`),
/// creating the folders in between.
void _place(FolderNode top, VideoItem v) {
  final rel = p.relative(p.dirname(v.path), from: top.path!);
  var node = top;
  if (rel != '.') {
    var path = top.path!;
    for (final part in p.split(rel)) {
      path = p.join(path, part);
      var child = node.children.where((c) => c.id == path).firstOrNull;
      if (child == null) {
        child = FolderNode(id: path, name: part, kind: FolderKind.directory, path: path);
        node.children.add(child);
      }
      node = child;
    }
  }
  node.items.add(v);
}

/// The highest folders worth showing: down from the drive while a folder holds no
/// files and only one folder.
List<FolderNode> _foldTop(FolderNode drive) {
  var node = drive;
  while (node.items.isEmpty && node.children.length == 1) {
    node = node.children.single;
  }
  return node == drive && drive.items.isEmpty ? drive.children : [node];
}
