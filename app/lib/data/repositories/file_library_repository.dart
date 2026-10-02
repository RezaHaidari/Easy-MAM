import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/app_paths.dart';
import '../../core/json.dart';
import '../../core/json_store.dart';
import '../../domain/entities/library_source.dart';
import '../../domain/entities/search_label.dart';
import '../../domain/entities/video_item.dart';
import '../../domain/repositories/library_repository.dart';

/// Library stored as library.json plus one `labels/<video-id>.json` per video.
class FileLibraryRepository implements LibraryRepository {
  FileLibraryRepository(this.paths);

  final AppPaths paths;

  JsonStore _labels(String videoId) => JsonStore(File(p.join(paths.labelsDir.path, '$videoId.json')));

  @override
  Future<List<VideoItem>> loadVideos() async {
    final data = asJsonMap(await JsonStore(paths.libraryFile).read());
    return asJsonList(data['videos']).map((v) => VideoItem.fromJson(_mapPaths(asJsonMap(v), paths.resolve))).toList();
  }

  @override
  Future<List<LibrarySource>> loadSources() async => [
    for (final s in asJsonList(asJsonMap(await JsonStore(paths.sourcesFile).read())['sources']))
      LibrarySource.fromJson(asJsonMap(s)),
  ];

  @override
  Future<void> saveSources(List<LibrarySource> sources) =>
      JsonStore(paths.sourcesFile).write({'schema': 1, 'sources': sources.map((s) => s.toJson()).toList()});

  @override
  Future<void> saveVideos(List<VideoItem> videos) =>
      JsonStore(paths.libraryFile)
          .write({'schema': 1, 'videos': videos.map((v) => _mapPaths(v.toJson(), paths.toStored)).toList()});

  /// Applies [f] to every file path in a saved item (media, poster, proxy, thumbnails).
  static JsonMap _mapPaths(JsonMap item, String Function(String) f) {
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
