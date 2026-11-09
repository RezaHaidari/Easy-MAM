import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_api_features.dart';
import 'cloud_client.dart';
import 'cloud_models.dart';

/// A page of search results.
typedef AssetPage = ({List<CloudAsset> items, int total, JsonMap raw});

/// A library asset found by media: where it matched (seconds; `srcStart` null when the engine
/// does not say) and how strongly (0–100).
class MediaMatch {
  const MediaMatch({required this.libStart, required this.libEnd, required this.srcStart, required this.score});
  final double libStart;
  final double libEnd;
  final double? srcStart;
  final int score;
}

/// Someone recognised on screen (the proposed `Vision/people`, a preview feature).
class RecognisedPerson {
  const RecognisedPerson({required this.id, this.name, this.avatarUrl, this.assets = 0});

  factory RecognisedPerson.fromJson(JsonMap j) => RecognisedPerson(
    id: (j['id'] as num?)?.toInt() ?? 0,
    name: j['name'] as String?,
    avatarUrl: j['avatarUrl'] as String?,
    assets: (j['assets'] as num?)?.toInt() ?? 0,
  );

  final int id;
  final String? name;
  final String? avatarUrl;
  final int assets;
}

/// The search calls of the web's `lib/api/endpoints.ts`, sent the same way.
extension CloudSearchApi on CloudApi {
  /// The API takes 10–100 rows per page.
  static int clampLimit(int limit) => limit.clamp(10, 100);

  /// The structured search (`Asset/getAssetList3`) with the web's filter body; assets only.
  Future<AssetPage> searchStructured(Map<String, Object?> body, {int index = 0, int limit = 40, int? parentBin}) async {
    final data = asJsonMap(
      await client.send(
        'POST',
        'Asset/getAssetList3',
        query: {'index': index, 'limit': clampLimit(limit), 'included_bins': false, 'id_parent_bin': parentBin},
        body: body,
        timeout: const Duration(seconds: 60),
      ),
    );
    return (
      items: [
        for (final a in asJsonList(data['assetList']))
          if (asJsonMap(a)['type'] != 'Bin') CloudAsset.fromJson(asJsonMap(a)),
      ],
      total: (data['totalCount'] as num?)?.toInt() ?? 0,
      raw: data,
    );
  }

  /// The project's metadata groups and fields (the schema the filters offer).
  Future<List<MetadataPage>> metadataSchema() async => [
    for (final p in asJsonList(await client.get('AssetMetadata/getMetadataPageList')))
      MetadataPage.fromJson(asJsonMap(p)),
  ];

  /// Scenes described in words, paged (the vector search runs as a job, followed until done).
  Future<List<VisualHit>> searchVisualPage(
    String text, {
    int index = 0,
    int limit = 20,
    double maxDistance = 0.75,
    void Function(String status)? onStatus,
  }) async {
    final accepted = asJsonMap(
      await client.send(
        'POST',
        'Asset/vectorSearch',
        query: {
          'limit': limit.clamp(1, 100),
          'index': index.clamp(0, 10000),
          'maxDistance': maxDistance,
          'segmentsPerAsset': 10,
          'minMatchesPerAsset': 1,
          'mergeGapSeconds': 5,
        },
        body: text.trim(),
        timeout: const Duration(minutes: 2),
      ),
    );
    return awaitVisualJob(accepted, onStatus: onStatus);
  }

  /// Assets containing the audio or video of [file] (fingerprint), from [minimumMatch] %.
  Future<AssetPage> fingerprintByMedia(File file, int minimumMatch, {int index = 0}) async {
    final boundary = 'easymam${DateTime.now().microsecondsSinceEpoch}';
    final name = file.uri.pathSegments.last.replaceAll('"', '');
    final head = utf8.encode(
      '--$boundary\r\nContent-Disposition: form-data; name="$name"; filename="$name"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    );
    final tail = utf8.encode('\r\n--$boundary--\r\n');
    final bytes = Uint8List.fromList([...head, ...await file.readAsBytes(), ...tail]);
    return _fingerprintPage(
      await client.send(
        'POST',
        'Asset/fingerprintSearchByMedia',
        query: {'minimumMatchPercent': minimumMatch.clamp(0, 100), ..._paging(index)},
        body: RawBody(bytes, 'multipart/form-data; boundary=$boundary'),
        timeout: const Duration(minutes: 2),
      ),
    );
  }

  Future<AssetPage> fingerprintByAsset(int assetId, int minimumMatch, {int index = 0}) async => _fingerprintPage(
    await client.post(
      'Asset/fingerprintSearchByAsset',
      query: {'id_asset': assetId, 'minimumMatchPercent': minimumMatch, ..._paging(index)},
    ),
  );

  Future<AssetPage> fingerprintByTrimpoint(int markId, int minimumMatch, {int index = 0}) async => _fingerprintPage(
    await client.post(
      'Asset/fingerprintSearchByTrimpoint',
      query: {'id_trimpoint': markId, 'minimumMatchPercent': minimumMatch, ..._paging(index)},
    ),
  );

  static Map<String, Object?> _paging(int index) => {'index': index.clamp(0, 10000), 'limit': 40};

  static AssetPage _fingerprintPage(Object? raw) {
    final data = asJsonMap(raw);
    final list = asJsonList(data['assetList']);
    return (
      items: [for (final a in list) CloudAsset.fromJson(asJsonMap(a))],
      total: (data['totalCount'] as num?)?.toInt() ?? list.length,
      raw: data,
    );
  }

  /// People recognised on screen; empty where the server has no Vision API.
  Future<List<RecognisedPerson>> people() async {
    try {
      return [for (final p in asJsonList(await client.get('Vision/people'))) RecognisedPerson.fromJson(asJsonMap(p))];
    } on CloudException catch (e) {
      if (e.status == 404) return const [];
      rethrow;
    }
  }
}

/// The matches of a fingerprint result row (`fingerprintMatches`), as the web reads them.
List<MediaMatch> fingerprintMatchesOf(JsonMap asset) {
  double seconds(Object? v) {
    if (v == null || v == '') return 0;
    if (v is num) return v.toDouble();
    final text = '$v'.trim();
    if (!text.contains(':')) return double.tryParse(text) ?? 0;
    final parts = text.split(':');
    // hh:mm:ss:ff or hh:mm:ss(.fff)
    final nums = [for (final p in parts) double.tryParse(p) ?? 0];
    if (nums.length == 4) return nums[0] * 3600 + nums[1] * 60 + nums[2] + nums[3] / 25;
    return nums.fold(0.0, (t, p) => t * 60 + p);
  }

  return [
    for (final f in asJsonList(asset['fingerprintMatches']))
      () {
        final m = asJsonMap(f);
        final duration = seconds(m['sourceDurationFormatted']);
        final start = seconds(m['startPosition']);
        return MediaMatch(
          libStart: start,
          libEnd: ((start + duration) * 1000).round() / 1000,
          srcStart: seconds(m['sourceStartsTime']),
          score: ((m['matchPercent'] as num?) ?? 0).round(),
        );
      }(),
  ];
}
