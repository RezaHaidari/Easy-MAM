import 'dart:math' as math;

import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_api_more.dart';
import 'cloud_client.dart';
import 'cloud_models.dart';

/// A spoken line of an asset's transcript (seconds).
class AskTranscriptLine {
  const AskTranscriptLine({required this.id, required this.start, required this.end, required this.text});
  final int id;
  final double start;
  final double end;
  final String text;
}

/// A piece of text found in a file's pictures (seconds; [at] is its clearest frame).
class AskOcrLine {
  const AskOcrLine({required this.id, required this.index, required this.start, required this.end, required this.at, required this.text});
  final int id;
  final int index;
  final double start;
  final double end;
  final double at;
  final String text;
}

/// A face seen in a file (seconds), with the person it belongs to when known.
class AskFace {
  const AskFace({required this.id, required this.start, required this.end, this.personId, this.personName});
  final int id;
  final double start;
  final double end;
  final int? personId;
  final String? personName;
}

/// A named person of face recognition (the web's `AskPerson` source).
class AskPersonRow {
  const AskPersonRow({required this.id, required this.name, required this.labelled, this.media = 0, this.thumbnailFaceId});
  final int id;
  final String? name;
  final bool labelled;
  final int media;
  final int? thumbnailFaceId;
}

/// Seconds from the server's time spans: a number, `{totalSeconds}` / `{ticks}`, or
/// `[d.]hh:mm:ss[.fff]` (the web's `parseTimeSpan`).
double? parseTimeSpan(Object? value) {
  if (value is num) return value.isFinite && value >= 0 ? value.toDouble() : null;
  if (value is Map) {
    final total = value['totalSeconds'];
    final ticks = value['ticks'];
    final s = total is num ? total.toDouble() : (ticks is num ? ticks / 10000000 : double.nan);
    return s.isFinite && s >= 0 ? s : null;
  }
  if (value is! String) return null;
  final m = RegExp(r'^\s*(?:(\d+)\.)?(\d{1,2}):(\d{2}):(\d{2})(?:\.(\d+))?\s*$').firstMatch(value);
  if (m == null) return RegExp(r'^\s*\d+(\.\d+)?\s*$').hasMatch(value) ? double.parse(value.trim()) : null;
  final frac = m[5];
  return int.parse(m[1] ?? '0') * 86400 +
      int.parse(m[2]!) * 3600 +
      int.parse(m[3]!) * 60 +
      int.parse(m[4]!) +
      (frac != null ? double.parse('0.$frac') : 0);
}

double _ms(Object? v) => v is num && v.isFinite ? (v < 0 ? 0 : v / 1000) : 0;
int? _int(Object? v) => v is num ? v.toInt() : null;

/// Find and Work (`/ask`): the requests behind its answers and action cards that the other API
/// groups do not have (the web's `lib/api/endpoints.ts`, `face.ts`, `speech.ts` and `ocr.ts`).
extension CloudAskApi on CloudApi {
  /// The full-text search (`Asset/search`) as Ask sends it: pages counted from 1, and the
  /// transcript and the text in the picture searched too when asked.
  Future<List<CloudAsset>> askTextSearch(
    String text, {
    int limit = 100,
    bool transcript = false,
    bool ocr = false,
  }) async {
    final data = asJsonMap(
      await client.send(
        'POST',
        'Asset/search',
        body: {
          'searchText': text,
          'pageSize': limit.clamp(1, 100),
          'pageIndex': 1,
          'fromNewToOld': true,
          if (transcript) 'includeTranscript': true,
          if (ocr) 'includeOcr': true,
        },
        timeout: const Duration(seconds: 60),
      ),
    );
    return [for (final a in asJsonList(data['items'])) CloudAsset.fromJson(asJsonMap(a))];
  }

  /// Assets where [personId] is on screen (`Asset/faceSearch`), up to three faces each.
  Future<List<CloudAsset>> askFaceSearch(int personId, {int limit = 100}) async {
    final data = asJsonMap(
      await client.post(
        'Asset/faceSearch',
        body: {
          'person_id': personId,
          'include_similar': true,
          'threshold': 0.55,
          'index': 0,
          'limit': limit,
          'facesPerAsset': 3,
        },
      ),
    );
    return [for (final a in asJsonList(data['items'])) CloudAsset.fromJson(asJsonMap(a))];
  }

  /// People of face recognition, a page at a time (`Face/persons`).
  Future<({List<AskPersonRow> items, int total})> askPersons({int offset = 0, int limit = 100}) async {
    final data = asJsonMap(await client.get('Face/persons', query: {'offset': offset, 'limit': limit.clamp(1, 100)}));
    final items = [
      for (final raw in asJsonList(data['items']))
        () {
          final p = asJsonMap(raw);
          final name = (p['name'] as String?)?.trim();
          return AskPersonRow(
            id: _int(p['id_person']) ?? 0,
            name: name == null || name.isEmpty ? null : p['name'] as String,
            labelled: p['is_labelled'] as bool? ?? (name != null && name.isNotEmpty),
            media: _int(p['media_count']) ?? 0,
            thumbnailFaceId: _int(p['thumbnail_face_id']),
          );
        }(),
    ];
    return (items: items, total: _int(data['total']) ?? items.length);
  }

  /// The clip's transcript in playing order (`Asset/transcript`); empty when it has none.
  Future<List<AskTranscriptLine>> askTranscript(int assetId) async {
    final list = [
      for (final raw in asJsonList(await client.get('Asset/transcript', query: {'id_asset': assetId})))
        () {
          final s = asJsonMap(raw);
          final start = parseTimeSpan(s['start_time']) ?? 0;
          final end = parseTimeSpan(s['end_time']) ?? start;
          return AskTranscriptLine(
            id: _int(s['id_file_transcript']) ?? 0,
            start: start,
            end: end < start ? start : end,
            text: '${s['text'] ?? ''}',
          );
        }(),
    ];
    return list..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Every piece of text found in a file (`Ocr/files/{id}/segments`, all pages of 500).
  Future<List<AskOcrLine>> askOcr(int fileId) async {
    final out = <AskOcrLine>[];
    for (var offset = 0; offset < 20000;) {
      final data = asJsonMap(await client.get('Ocr/files/$fileId/segments', query: {'offset': offset, 'limit': 500}));
      final items = asJsonList(data['items']);
      for (final (i, raw) in items.indexed) {
        final s = asJsonMap(raw);
        final start = _ms(s['start_ms']);
        final end = _ms(s['end_ms']);
        out.add(
          AskOcrLine(
            id: _int(s['id_file_ocr']) ?? 0,
            index: _int(s['segment_index']) ?? offset + i,
            start: start,
            end: end < start ? start : end,
            at: s['representative_ms'] != null ? _ms(s['representative_ms']) : start,
            text: '${s['text'] ?? ''}',
          ),
        );
      }
      offset += items.length;
      if (items.isEmpty || offset >= (_int(data['total']) ?? 0)) break;
    }
    return out..sort((a, b) => a.index.compareTo(b.index));
  }

  /// Every face of a file, in playing order (`Face/faces?file_id=`).
  Future<List<AskFace>> askFacesOfFile(int fileId) async {
    final out = <AskFace>[];
    for (var offset = 0; offset < 1000; offset += 100) {
      final data = asJsonMap(await client.get('Face/faces', query: {'file_id': fileId, 'offset': offset, 'limit': 100}));
      final items = asJsonList(data['items']);
      for (final raw in items) {
        final f = asJsonMap(raw);
        final start = _ms(f['start_ms']);
        final end = _ms(f['end_ms']);
        out.add(
          AskFace(
            id: _int(f['id_file_face']) ?? 0,
            start: start,
            end: end < start ? start : end,
            personId: _int(f['id_person']),
            personName: f['person_name'] as String?,
          ),
        );
      }
      if (items.length < 100 || out.length >= (_int(data['total']) ?? 0)) break;
    }
    return out..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Name and description of an asset (`Asset/editAsset`).
  Future<void> askEditAsset(int assetId, String name, String description) =>
      client.post('Asset/editAsset', query: {'id_asset': assetId, 'new_name': name, 'description': description});

  /// Removes a shortcut (its original stays).
  Future<void> askDeleteShortcut(int shortcutId) =>
      client.post('AssetShortcut/Delete', query: {'id_assetShortcut': shortcutId});

  /// Adds a tag; the new tag's id when the server says it.
  Future<int?> askAddTag(int assetId, String tag) async {
    final answer = await client.post('AssetMetadata/addAssetTag', query: {'id_asset': assetId, 'tag_string': tag});
    return answer is num ? answer.toInt() : null;
  }

  /// Adds a marker (type 1) or trim (type 0); the server's answer (the new id, or 1).
  Future<Object?> askAddTrimPoint({
    required int assetId,
    required String name,
    required String description,
    required int markIn,
    required int markOut,
    required int type,
  }) => client.post(
    'Asset/addNewTrimPoint',
    query: {'id_asset': assetId},
    body: {
      'id_asset': assetId,
      'name': name,
      'description': description,
      'mark_in': markIn,
      'mark_out': markOut,
      'type': type,
      'assetId': assetId,
      'action': 0,
      'id_parent_asset': assetId,
    },
  );
}

extension CloudAskExportApi on CloudApi {
  /// Renders [ranges] (milliseconds, joined in order) of [assetId] into one MP4 (an export job),
  /// as the web's `startExport` with several segments.
  Future<CloudExport> askStartExport(int assetId, List<({int start, int duration})> ranges, {required String fileName}) async =>
      CloudExport.fromJson(
        asJsonMap(
          await client.post(
            'Export/jobs',
            query: {'id_asset': assetId},
            body: {
              'source': 'Original',
              'clientRequestId': '${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 30)}',
              'segments': [
                for (final r in ranges) {'startMilliseconds': r.start, 'durationMilliseconds': math.max(1, r.duration)},
              ],
              'output': {
                'container': 'mp4',
                'videoCodec': 'libx264',
                'audioCodec': 'aac',
                'cutMode': 'FrameAccurate',
                'fileName': fileName,
              },
            },
          ),
        ),
      );
}

/// A server error as a short sentence for a card.
String askError(Object e) => e is CloudException ? e.message : '$e';
