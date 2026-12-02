import 'dart:math' as math;

import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_client.dart';

/// What the server saw and heard in an asset, for its page: the transcript (speech to text,
/// `Asset/transcript`), the text in the picture (`Ocr/*`), the faces of its file (`Face/faces`)
/// and the analysis jobs of the asset (`ProcessServerJob/getTaskListOfAsset`). Times leave here
/// in seconds; boxes are fractions (0–1) of the picture, origin top-left. As the web's
/// lib/api/speech.ts, lib/api/ocr.ts and the asset half of lib/api/face.ts.
extension CloudVisionApi on CloudApi {
  // ---- speech to text ------------------------------------------------------------------------

  /// The clip's transcript in playing order; empty when its file has none (yet). 403: the
  /// project's license has no speech to text; 404: the asset has no media file.
  Future<List<TranscriptSegment>> transcript(int assetId) async {
    final list = asJsonList(await client.get('Asset/transcript', query: {'id_asset': assetId}));
    final out = [for (final s in list) TranscriptSegment.fromJson(asJsonMap(s))];
    // The server orders by start and segment index already; keep that order for equal starts.
    return _stableSort(out, (a, b) => a.start.compareTo(b.start));
  }

  /// Corrects the text of one segment; its timecodes stay. The server trims and rejects blank text.
  Future<TranscriptSegment> editTranscriptSegment(int assetId, TranscriptSegment segment, String text) async {
    final data = await client.put('Asset/transcript/${segment.id}', query: {'id_asset': assetId}, body: {'text': text});
    final map = asJsonMap(data);
    return map['id_file_transcript'] is num
        ? TranscriptSegment.fromJson(map, model: segment.model)
        : segment.copyWith(text: text.trim());
  }

  /// Asked before every new transcription: a successful run replaces the transcript.
  Future<({int existing, bool replaces})> transcriptRegenerationImpact(int assetId) async {
    final j = asJsonMap(await client.get('Asset/transcript/regeneration-impact', query: {'id_asset': assetId}));
    return (existing: asIntOr(j['existingSegmentCount'], 0), replaces: j['willReplaceExistingTranscript'] == true);
  }

  /// Queues transcription of media files (file ids, not asset ids).
  Future<void> startTranscription(List<int> fileIds) => client.post(
    'ProcessServerJob/Create',
    body: {'id_file_list': fileIds, 'job_type': speechJobType, 'priority': 2},
  );

  // ---- OCR -----------------------------------------------------------------------------------

  /// Whether the project has OCR (`Ocr/capabilities`; `enabled: false` or any error is no).
  Future<bool> ocrAvailable() async {
    try {
      return asJsonMap(await client.get('Ocr/capabilities'))['enabled'] != false;
    } on CloudException {
      return false;
    }
  }

  /// Every piece of text found in a file, in segment order (all pages of 500).
  Future<List<OcrSegment>> ocrSegments(int fileId) async {
    final out = <OcrSegment>[];
    for (var offset = 0; offset < 20000;) {
      final data = asJsonMap(
        await client.get('Ocr/files/$fileId/segments', query: {'offset': offset, 'limit': 500}),
      );
      final items = asJsonList(data['items']);
      for (var i = 0; i < items.length; i++) {
        out.add(OcrSegment.fromJson(asJsonMap(items[i]), offset + i));
      }
      offset += items.length;
      if (items.isEmpty || offset >= asIntOr(data['total'], 0)) break;
    }
    return out..sort((a, b) => a.index.compareTo(b.index));
  }

  /// Reads the text in files (at most 100).
  Future<void> startOcr(List<int> fileIds) => client.post(
    'ProcessServerJob/Create',
    body: {'id_file_list': fileIds.toSet().take(100).toList(), 'job_type': ocrJobType, 'priority': 2},
  );

  /// The OCR jobs of an asset, newest first, in OCR's own states.
  Future<List<OcrJob>> ocrJobs(int assetId) async {
    final tasks = await _tasksOf(assetId, ocrJobType, 'Ocr_Generation');
    return [for (final t in tasks) OcrJob.fromJson(t)]..sort((a, b) => b.id.compareTo(a.id));
  }

  // ---- faces ---------------------------------------------------------------------------------

  /// Every face of a file, in playing order (all pages; a clip rarely has more than a few hundred).
  Future<List<AssetFace>> facesOfFile(int fileId) async {
    final out = <AssetFace>[];
    for (var offset = 0; offset < 1000; offset += 100) {
      final data = asJsonMap(
        await client.get('Face/faces', query: {'file_id': fileId, 'offset': offset, 'limit': 100}),
      );
      final items = [for (final f in asJsonList(data['items'])) AssetFace.fromJson(asJsonMap(f))];
      out.addAll(items);
      if (items.length < 100 || out.length >= asIntOr(data['total'], out.length)) break;
    }
    return _stableSort(out, (a, b) => a.start.compareTo(b.start));
  }

  /// Faces to one person: an existing card ([personId]) or a new one named [name]. At most 200.
  Future<int> assignAssetFaces(List<int> faceIds, {int? personId, String? name}) async {
    final data = asJsonMap(
      await client.post(
        'Face/faces/assign',
        body: {
          'faceIds': faceIds.take(200).toList(),
          if (personId != null) 'personId': personId else 'name': (name ?? '').trim(),
        },
      ),
    );
    return asIntOr(data['person_id'], personId ?? 0);
  }

  /// confirm: it is them. reject: not them. thumbnail: use as the card's picture.
  Future<void> reviewAssetFace(int faceId, String action) =>
      client.post('Face/faces/$faceId/review', body: {'action': action});

  /// Named people, to pick from when naming a face (first 200).
  Future<List<({int id, String? name, int? thumbnailFaceId})>> facePersons({String q = ''}) async {
    final out = <({int id, String? name, int? thumbnailFaceId})>[];
    for (var offset = 0; offset < 200; offset += 100) {
      final data = asJsonMap(
        await client.get('Face/persons', query: {'offset': offset, 'limit': 100, if (q.trim().isNotEmpty) 'q': q.trim()}),
      );
      final items = asJsonList(data['items']);
      for (final raw in items) {
        final p = asJsonMap(raw);
        final name = '${p['name'] ?? ''}'.trim();
        out.add((
          id: asIntOr(p['id_person'], 0),
          name: name.isEmpty ? null : name,
          thumbnailFaceId: (p['thumbnail_face_id'] as num?)?.toInt(),
        ));
      }
      if (items.length < 100 || out.length >= asIntOr(data['total'], out.length)) break;
    }
    return out;
  }

  /// Face analysis of files.
  Future<void> startFaceJobs(List<int> fileIds) => client.post('Face/jobs', body: {'fileIds': fileIds});

  // ---- jobs of an asset -----------------------------------------------------------------------

  /// An asset's jobs of one type, newest first, with the state the job list shows for them
  /// (the web's `getAssetJobsOfType`): speech ([speechJobType]) and faces ([faceJobType]).
  Future<List<AssetJob>> assetJobsOfType(int assetId, int type, String name) async {
    final tasks = await _tasksOf(assetId, type, name);
    return [for (final t in tasks) AssetJob.fromJson(t)]..sort((a, b) => b.id.compareTo(a.id));
  }

  Future<List<JsonMap>> _tasksOf(int assetId, int type, String name) async {
    final data = await client.post('ProcessServerJob/getTaskListOfAsset', query: {'id_asset': assetId});
    return [
      for (final raw in asJsonList(data))
        if (raw is Map && raw['id_archive_job'] is num)
          if ('${raw['job_type']}' == '$type' || raw['job_type'] == name) asJsonMap(raw),
    ];
  }

  /// Runs a job again; [force] also re-runs one that did not fail.
  Future<void> retryAssetJob(int jobId, {bool force = false}) => client.post(
    'ProcessServerJob/retryArchiveJob',
    query: {'id_archiveJob': jobId, if (force) 'force': true},
  );
}

/// Process-server job types.
const speechJobType = 6;
const faceJobType = 8;
const ocrJobType = 9;

List<T> _stableSort<T>(List<T> list, int Function(T a, T b) compare) {
  final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
  indexed.sort((a, b) {
    final c = compare(a.$2, b.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

double _ms(Object? v) => v is num && v.isFinite ? math.max(0, v.toDouble()) / 1000 : 0;
double _clamp01(double n) => n.clamp(0.0, 1.0);

/// "No date" comes as null, year 1 or the epoch.
bool _isTime(Object? v) {
  final t = v is String ? DateTime.tryParse(v) : null;
  return t != null && t.millisecondsSinceEpoch > 86400000;
}

// ---- speech --------------------------------------------------------------------------------

/// One segment of the transcript: a sentence or phrase as the recogniser split it.
class TranscriptSegment {
  const TranscriptSegment({required this.id, required this.start, required this.end, required this.text, this.model});

  factory TranscriptSegment.fromJson(JsonMap j, {String? model}) {
    final start = parseTimeSpan(j['start_time']) ?? 0;
    return TranscriptSegment(
      id: asIntOr(j['id_file_transcript'], 0),
      start: start,
      end: math.max(start, parseTimeSpan(j['end_time']) ?? start),
      text: '${j['text'] ?? ''}',
      model: asStringOrNull(j['model_name']) ?? model,
    );
  }

  /// `id_file_transcript`: needed to correct the segment's text.
  final int id;
  final double start;
  final double end;
  final String text;

  /// The recogniser model that produced it ("base").
  final String? model;

  TranscriptSegment copyWith({String? text}) =>
      TranscriptSegment(id: id, start: start, end: end, text: text ?? this.text, model: model);

  Map<String, Object?> toJson() => {'id': id, 'start': start, 'end': end, 'text': text, 'model': model};
}

/// A .NET TimeSpan as seconds: "hh:mm:ss", "hh:mm:ss.fffffff" or "d.hh:mm:ss(.f)", a map with
/// `ticks` / `totalSeconds`, or plain seconds. Null when it cannot be read.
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
  return int.parse(m[1] ?? '0') * 86400 +
      int.parse(m[2]!) * 3600 +
      int.parse(m[3]!) * 60 +
      int.parse(m[4]!) +
      (m[5] != null ? double.parse('0.${m[5]}') : 0);
}

// ---- OCR -----------------------------------------------------------------------------------

/// A normalised box (0–1): left, top, width and height of the picture.
class VisionBox {
  const VisionBox(this.x, this.y, this.w, this.h);
  final double x;
  final double y;
  final double w;
  final double h;

  @override
  bool operator ==(Object other) => other is VisionBox && other.x == x && other.y == y && other.w == w && other.h == h;
  @override
  int get hashCode => Object.hash(x, y, w, h);
  @override
  String toString() => 'VisionBox($x, $y, $w, $h)';
}

/// `[xMin, yMin, xMax, yMax]`, normalised, as a box; null when it is not one.
VisionBox? readBbox(Object? v) {
  if (v is! List || v.length < 4) return null;
  final n = [for (final x in v.take(4)) x is num ? x.toDouble() : double.tryParse('$x') ?? double.nan];
  if (!n.every((x) => x.isFinite) || n[2] <= n[0] || n[3] <= n[1]) return null;
  return VisionBox(_clamp01(n[0]), _clamp01(n[1]), _clamp01(n[2]) - _clamp01(n[0]), _clamp01(n[3]) - _clamp01(n[1]));
}

/// Eight numbers (four x, y corners) as points; null otherwise.
List<(double, double)>? readPolygon(Object? v) {
  if (v is! List || v.length < 8 || v.length.isOdd) return null;
  final n = [for (final x in v) x is num ? x.toDouble() : double.tryParse('$x') ?? double.nan];
  if (!n.every((x) => x.isFinite)) return null;
  return [for (var i = 0; i < n.length; i += 2) (_clamp01(n[i]), _clamp01(n[i + 1]))];
}

/// A face box in any of the usual shapes ({x,y,w,h}, {left,top,width,height} or [x,y,w,h]).
VisionBox? readFaceBox(Object? v) {
  VisionBox? ok(Object? x, Object? y, Object? w, Object? h) {
    final n = [for (final k in [x, y, w, h]) k is num ? k.toDouble() : double.tryParse('$k') ?? double.nan];
    return n.every((k) => k.isFinite) && n[2] > 0 && n[3] > 0 ? VisionBox(n[0], n[1], n[2], n[3]) : null;
  }

  if (v is List && v.length >= 4) return ok(v[0], v[1], v[2], v[3]);
  if (v is Map) return ok(v['x'] ?? v['left'], v['y'] ?? v['top'], v['w'] ?? v['width'], v['h'] ?? v['height']);
  return null;
}

/// One piece of text and where (and when) it was seen. Read-only.
class OcrSegment {
  const OcrSegment({
    required this.id,
    required this.index,
    required this.text,
    required this.start,
    required this.end,
    required this.at,
    this.confidence = 0,
    this.box,
    this.polygon,
    this.observations = 1,
    this.model,
  });

  factory OcrSegment.fromJson(JsonMap s, int i) {
    final start = _ms(s['start_ms']);
    return OcrSegment(
      id: asIntOr(s['id_file_ocr'], 0),
      index: asIntOr(s['segment_index'], i),
      text: '${s['text'] ?? ''}',
      start: start,
      end: math.max(start, _ms(s['end_ms'])),
      at: s['representative_ms'] != null ? _ms(s['representative_ms']) : start,
      confidence: asDoubleOr(s['confidence'], 0),
      box: readBbox(s['bbox']),
      polygon: readPolygon(s['polygon']),
      observations: asIntOr(s['observations'], 1),
      model: asStringOrNull(s['model_name']),
    );
  }

  /// `id_file_ocr`.
  final int id;
  final int index;
  final String text;

  /// First and last time it was seen; 0 for photos.
  final double start;
  final double end;

  /// The frame to show it on (a click seeks here).
  final double at;

  /// 0–1; the server keeps only text read with at least 0.8.
  final double confidence;
  final VisionBox? box;

  /// Four corners, clockwise from the top left, when the text is slanted.
  final List<(double, double)>? polygon;

  /// Frames merged into this segment.
  final int observations;
  final String? model;
}

enum OcrJobState { done, canceled, failed, disabled, running, pending }

/// An OCR job of an asset (the archive-job list, read as OCR-API.md says).
class OcrJob {
  const OcrJob({required this.id, required this.state, required this.progress, this.error, this.startTime, this.completeTime});

  factory OcrJob.fromJson(JsonMap j) {
    final (state, error) = ocrJobState(
      complateTime: j['complateTime'],
      startTime: j['startTime'],
      active: j['active'] as bool?,
      result: j['result'] as String?,
    );
    return OcrJob(
      id: asIntOr(j['id_archive_job'], 0),
      state: state,
      error: error,
      progress: state == OcrJobState.done ? 100 : asDoubleOr(j['progress'], 0).round().clamp(0, 100),
      startTime: asStringOrNull(j['startTime']),
      completeTime: asStringOrNull(j['complateTime']),
    );
  }

  final int id;
  final OcrJobState state;

  /// 0–100.
  final int progress;

  /// Why it failed (the text after the failure code), if the server said.
  final String? error;
  final String? startTime;
  final String? completeTime;
}

/// The UI state of an OCR job, checked in the order the API documents.
(OcrJobState, String?) ocrJobState({Object? complateTime, Object? startTime, bool? active, String? result}) {
  final r = result ?? '';
  if (_isTime(complateTime)) {
    if (RegExp('Successed', caseSensitive: false).hasMatch(r)) return (OcrJobState.done, null);
    if (RegExp('Cancel', caseSensitive: false).hasMatch(r)) return (OcrJobState.canceled, null);
    if (RegExp('Failed', caseSensitive: false).hasMatch(r)) {
      final why = r.replaceFirst(RegExp(r'^.*?FailedL\*?\s*[:\-–]?\s*', caseSensitive: false), '').trim();
      return (OcrJobState.failed, why.isEmpty ? null : why);
    }
    return (OcrJobState.done, null);
  }
  if (active == false) return (OcrJobState.disabled, null);
  return (_isTime(startTime) ? OcrJobState.running : OcrJobState.pending, null);
}

// ---- faces ---------------------------------------------------------------------------------

/// One appearance of a face in a file (a range of frames), with its crop.
class AssetFace {
  const AssetFace({
    required this.id,
    required this.fileId,
    required this.start,
    required this.end,
    required this.at,
    required this.thumbnailPath,
    this.assetId,
    this.media = '',
    this.quality = 0,
    this.observations = 0,
    this.personId,
    this.personName,
    this.status,
    this.similarity,
    this.box,
  });

  factory AssetFace.fromJson(JsonMap f) {
    final start = _ms(f['start_ms']);
    final id = asIntOr(f['id_file_face'], 0);
    final thumb = asStringOrNull(f['thumbnail_url']);
    return AssetFace(
      id: id,
      fileId: asIntOr(f['id_file'], 0),
      assetId: (f['id_asset'] as num?)?.toInt(),
      media: '${f['name'] ?? ''}',
      start: start,
      end: math.max(start, _ms(f['end_ms'])),
      at: f['representative_ms'] != null ? _ms(f['representative_ms']) : start,
      quality: asDoubleOr(f['quality'], 0),
      observations: asIntOr(f['observations'], 0),
      personId: (f['id_person'] as num?)?.toInt(),
      personName: asStringOrNull(f['person_name']),
      status: asStringOrNull(f['match_status']),
      similarity: (f['similarity'] as num?)?.toDouble(),
      thumbnailPath: thumb != null && thumb.isNotEmpty ? apiPath(thumb) : faceThumbPath(id),
      box: readFaceBox(f['bbox']),
    );
  }

  final int id;
  final int fileId;
  final int? assetId;

  /// Name of the media.
  final String media;
  final double start;
  final double end;

  /// The frame the crop was taken from.
  final double at;
  final double quality;
  final int observations;
  final int? personId;
  final String? personName;

  /// confirmed | suggested | rejected.
  final String? status;
  final double? similarity;

  /// The crop, as a path under the API root.
  final String thumbnailPath;
  final VisionBox? box;
}

/// The crop of a face, as a path under the API root.
String faceThumbPath(int faceId) => 'Face/faces/$faceId/thumbnail';

/// An API URL as a path under the API root ("Face/faces/901/thumbnail"), without the project.
String apiPath(String url) {
  final u = Uri.parse(url.startsWith('http') ? url : 'https://api.invalid/${url.replaceFirst(RegExp('^/'), '')}');
  final query = Map.of(u.queryParameters)..remove('id_project');
  final path = u.path.replaceFirst(RegExp(r'^.*?/api/', caseSensitive: false), '').replaceFirst(RegExp('^/'), '');
  return query.isEmpty ? path : '$path?${Uri(queryParameters: query).query}';
}

// ---- jobs ----------------------------------------------------------------------------------

enum AssetJobState { active, pending, failed, completed }

/// A job of an asset as the job list reports it.
class AssetJob {
  const AssetJob({required this.id, required this.state, required this.progress, this.result = '', this.createTime, this.completeTime});

  factory AssetJob.fromJson(JsonMap j) {
    final base = assetJobState(
      active: j['active'] as bool?,
      complateTime: j['complateTime'],
      result: j['result'] as String?,
      progress: (j['progress'] as num?)?.toDouble(),
    );
    // A job a server has picked up runs even before it reports any progress.
    final state = base == AssetJobState.pending && j['is_running'] == true ? AssetJobState.active : base;
    return AssetJob(
      id: asIntOr(j['id_archive_job'], 0),
      state: state,
      progress: state == AssetJobState.completed ? 100 : asDoubleOr(j['progress'], 0).round().clamp(0, 100),
      result: '${j['result'] ?? ''}',
      createTime: asStringOrNull(j['createTime']),
      completeTime: asStringOrNull(j['complateTime']),
    );
  }

  final int id;
  final AssetJobState state;
  final int progress;
  final String result;
  final String? createTime;
  final String? completeTime;
}

/// The web's `jobState` (lib/types/ops.ts).
AssetJobState assetJobState({bool? active, Object? complateTime, String? result, double? progress}) {
  final r = (result ?? '').toLowerCase();
  if (r.contains('fail') || r.contains('cancel') || r.contains('error')) return AssetJobState.failed;
  if (r.contains('success') || r.contains('finish') || r.contains('complete')) return AssetJobState.completed;
  if (active == true && !_isTime(complateTime)) {
    return (progress ?? 0) > 0 ? AssetJobState.active : AssetJobState.pending;
  }
  if (_isTime(complateTime)) return AssetJobState.completed;
  return AssetJobState.pending;
}

// ---- the files of an asset and their streams ----------------------------------------------------

/// Every file of an asset (`Asset/getAssetFileList`): its own file and its collection parts,
/// each with its `mediaStreamList` (as the web's `getAssetFiles`).
extension CloudAssetFilesApi on CloudApi {
  Future<List<AssetFileStreams>> assetFiles(int assetId) async => [
    for (final f in asJsonList(await client.get('Asset/getAssetFileList', query: {'id_asset': assetId})))
      AssetFileStreams.fromJson(asJsonMap(f)),
  ];
}

/// One stream of an original file (the web's `MediaStream`): technical metadata only.
class MediaStreamInfo {
  const MediaStreamInfo({
    required this.type,
    this.id,
    this.fileId,
    this.index = 0,
    this.format,
    this.codec,
    this.aspect,
    this.fps,
    this.bitrate,
    this.width,
    this.height,
    this.audioChannels,
    this.language,
  });

  factory MediaStreamInfo.fromJson(JsonMap j) {
    double? n(Object? v) => v is num && v.isFinite && v > 0 ? v.toDouble() : null;
    String? s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    return MediaStreamInfo(
      type: j['stream_type'] as String,
      id: (j['id_media_stream'] as num?)?.toInt(),
      fileId: (j['id_file'] as num?)?.toInt(),
      index: asIntOr(j['stream_index'], 0),
      format: s(j['format']),
      codec: s(j['codec']),
      aspect: s(j['aspect']),
      fps: n(j['fps']),
      bitrate: n(j['bitrate'])?.round(),
      width: n(j['width'])?.round(),
      height: n(j['height'])?.round(),
      audioChannels: n(j['audio_channels'])?.round(),
      language: s(j['language']),
    );
  }

  /// "video", "audio", "image", "text" (subtitles); others may follow.
  final String type;
  final int? id;
  final int? fileId;
  final int index;
  final String? format;
  final String? codec;
  final String? aspect;
  final double? fps;

  /// Bits a second (the asset's own `bitrate` is kb/s).
  final int? bitrate;
  final int? width;
  final int? height;
  final int? audioChannels;
  final String? language;

  /// The server's list as it came; null when it sent none (older servers).
  static List<MediaStreamInfo>? listOf(Object? list) => list is List
      ? [
          for (final s in list)
            if (s is Map && s['stream_type'] is String) MediaStreamInfo.fromJson(asJsonMap(s)),
        ]
      : null;
}

/// A file of an asset with its streams (null: the server does not report streams).
class AssetFileStreams {
  const AssetFileStreams({required this.key, required this.name, required this.streams});

  factory AssetFileStreams.fromJson(JsonMap j) => AssetFileStreams(
    key: '${j['id_file'] ?? 'asset-${j['id_asset']}'}',
    name: '${j['name'] ?? ''}',
    streams: MediaStreamInfo.listOf(j['mediaStreamList']),
  );

  /// The file the streams belong to.
  final String key;
  final String name;
  final List<MediaStreamInfo>? streams;
}

/// The streams to show for an asset, one group per file (the web's `streamGroups`): the file
/// list gives each collection part its own; without it (loading, an older server) the asset's
/// own `mediaStreamList` ([asset] is its record as it came). Empty when nothing reports streams,
/// or when a document, file or folder has none (it never will).
List<AssetFileStreams> streamGroups(JsonMap asset, List<AssetFileStreams>? files) {
  final groups = <AssetFileStreams>[];
  final reported = [...?files?.where((f) => f.streams != null)];
  if (reported.isNotEmpty) {
    final seen = <String>{};
    for (final f in reported) {
      if (seen.add(f.key)) groups.add(f);
    }
  } else {
    final own = MediaStreamInfo.listOf(asset['mediaStreamList']);
    if (own != null) groups.add(AssetFileStreams.fromJson(asset));
  }
  const noStreams = {'Document', 'File', 'Bin'};
  if (noStreams.contains(asset['type']) && groups.every((g) => g.streams?.isEmpty ?? true)) return const [];
  return groups;
}
