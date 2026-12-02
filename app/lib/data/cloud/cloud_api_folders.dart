import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_api_search.dart';
import 'cloud_client.dart';

/// A folder's (or the whole library's) totals from `ProjectStatistics/Get` (the web's
/// `lib/api/statistics.ts`, the parts the library shows).
class FolderTotals {
  const FolderTotals({
    required this.assetCount,
    required this.videoDurationMs,
    required this.audioDurationMs,
    required this.storageSizeBytes,
    this.calculatedAt,
  });

  factory FolderTotals.fromJson(JsonMap j) {
    int n(String key) => (j[key] as num?)?.toInt() ?? 0;
    return FolderTotals(
      assetCount: n('asset_count'),
      videoDurationMs: n('video_duration_ms'),
      audioDurationMs: n('audio_duration_ms'),
      storageSizeBytes: n('storage_size_bytes'),
      calculatedAt: DateTime.tryParse('${j['calculated_at'] ?? ''}'),
    );
  }

  final int assetCount;
  final int videoDurationMs;
  final int audioDurationMs;
  final int storageSizeBytes;
  final DateTime? calculatedAt;
}

/// The library's own calls that the other cloud API files have no place for.
extension CloudFoldersApi on CloudApi {
  /// Totals of a folder and its subfolders ([bin] null: the whole project). Null while the
  /// server prepares them (HTTP 202 / `status: preparing`) or when it has none (404 / 405).
  Future<FolderTotals?> folderTotals(int? bin) async {
    try {
      final data = await client.get('ProjectStatistics/Get', query: {'id_bin': ?(bin != null && bin > 0 ? bin : null)});
      if (data is! Map) return null;
      final map = asJsonMap(data);
      if ('${map['status'] ?? ''}'.toLowerCase() == 'preparing' || !map.containsKey('asset_count')) return null;
      return FolderTotals.fromJson(map);
    } on CloudException catch (e) {
      if (e.status == 404 || e.status == 405) return null;
      rethrow;
    }
  }

  /// How many assets a structured search finds (one small page; the server's total).
  Future<int> searchCount(Map<String, Object?> body, {int? parentBin}) async =>
      (await searchStructured(body, limit: 10, parentBin: parentBin)).total;
}
