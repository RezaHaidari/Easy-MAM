import '../entities/library_source.dart';
import '../entities/search_label.dart';
import '../entities/video_item.dart';

abstract interface class LibraryRepository {
  Future<List<VideoItem>> loadVideos();
  Future<void> saveVideos(List<VideoItem> videos);
  Future<List<SearchLabel>> loadLabels(String videoId);
  Future<void> saveLabels(String videoId, List<SearchLabel> labels);
  Future<void> deleteVideoData(String videoId);

  /// Where the poster image of a video should be written.
  String posterPathFor(String videoId);

  /// Watched folders and libraries.
  Future<List<LibrarySource>> loadSources();
  Future<void> saveSources(List<LibrarySource> sources);
}
