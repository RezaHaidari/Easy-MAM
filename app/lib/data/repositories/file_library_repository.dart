import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/app_paths.dart';
import '../../core/json.dart';
import '../../core/json_store.dart';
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
    return asJsonList(data['videos']).map((v) => VideoItem.fromJson(asJsonMap(v))).toList();
  }

  @override
  Future<void> saveVideos(List<VideoItem> videos) =>
      JsonStore(paths.libraryFile).write({'schema': 1, 'videos': videos.map((v) => v.toJson()).toList()});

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
