import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/app_paths.dart';
import '../../core/json.dart';
import '../../core/json_store.dart';
import '../../domain/entities/library_source.dart';
import '../../domain/entities/search_label.dart';
import '../db/item_store.dart';
import '../../domain/repositories/library_repository.dart';

/// The library in library.db (SQLite), plus one `labels/<video-id>.json` per video.
class FileLibraryRepository implements LibraryRepository {
  FileLibraryRepository(this.paths);

  final AppPaths paths;

  JsonStore _labels(String videoId) => JsonStore(File(p.join(paths.labelsDir.path, '$videoId.json')));

  /// The library database (library.db); an older library.json is moved into it once.
  @override
  late final ItemStore items = () {
    final store = ItemStore.open(paths.libraryDb.path, paths);
    store.importJson(paths.libraryFile);
    return store;
  }();

  @override
  Future<List<LibrarySource>> loadSources() async => [
    for (final s in asJsonList(asJsonMap(await JsonStore(paths.sourcesFile).read())['sources']))
      LibrarySource.fromJson(asJsonMap(s)),
  ];

  @override
  Future<void> saveSources(List<LibrarySource> sources) =>
      JsonStore(paths.sourcesFile).write({'schema': 1, 'sources': sources.map((s) => s.toJson()).toList()});

  @override
  Future<List<SearchLabel>> loadLabels(String videoId) async {
    final data = asJsonMap(await _labels(videoId).read());
    return asJsonList(data['labels']).map((l) => SearchLabel.fromJson(asJsonMap(l))).toList();
  }

  @override
  Future<void> saveLabels(String videoId, List<SearchLabel> labels) =>
      _labels(videoId).write({'schema': 1, 'labels': labels.map((l) => l.toJson()).toList()});

  @override
  Future<void> deleteVideoData(String videoId) async {
    for (final f in [_labels(videoId).file, File(posterPathFor(videoId))]) {
      if (await f.exists()) await f.delete();
    }
  }

  @override
  String posterPathFor(String videoId) => p.join(paths.postersDir.path, '$videoId.jpg');
}
