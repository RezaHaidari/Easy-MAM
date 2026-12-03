import 'dart:convert';
import 'dart:typed_data';

import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_client.dart';
import 'cloud_models.dart';

/// Face recognition (`Face/*` and `Asset/faceSearch`, the web's `lib/api/face.ts`). The server
/// answers `Face/capabilities` when the module is on for the project; otherwise the UI hides
/// people altogether. Face times come in milliseconds and leave here in seconds.
extension CloudPeopleApi on CloudApi {
  /// Whether face recognition answers for this project (the web's `faceAvailable` probe:
  /// `Face/capabilities`; any error counts as no).
  Future<bool> faceAvailable() async {
    try {
      await client.get('Face/capabilities');
      return true;
    } on CloudException {
      return false;
    }
  }

  // ---- people and faces --------------------------------------------------------------------

  /// Person cards, named first then by how many media they are in; [q] finds by name.
  Future<Paged<FacePerson>> listPersons({String q = '', int offset = 0, int limit = 30}) async {
    final data = asJsonMap(
      await client.get(
        'Face/persons',
        query: {if (q.trim().isNotEmpty) 'q': q.trim(), 'offset': offset, 'limit': _clamp(limit)},
      ),
    );
    final items = [for (final p in asJsonList(data['items'])) FacePerson.fromJson(asJsonMap(p))];
    return Paged(total: _int(data['total']) ?? items.length, items: items);
  }

  /// Names a card; the same name on two cards does not merge them.
  Future<void> renamePerson(int id, String name) =>
      client.send('PATCH', 'Face/persons/$id', body: {'name': name.trim()});

  /// Everything of [source] moves to [target], which keeps its name and picture; [source] goes.
  Future<void> mergePerson(int source, int target) =>
      client.post('Face/persons/$source/merge', body: {'targetPersonId': target});

  /// Faces by [filter]; [assetName] narrows to media whose name contains it (`asset_name`).
  Future<Paged<FaceCard>> listFaces(FaceFilter filter, {int offset = 0, int limit = 100, String assetName = ''}) async {
    final data = asJsonMap(
      await client.get(
        'Face/faces',
        query: {
          ...filter.query,
          'offset': offset,
          'limit': _clamp(limit),
          if (assetName.trim().isNotEmpty) 'asset_name': assetName.trim(),
        },
      ),
    );
    final items = [for (final f in asJsonList(data['items'])) FaceCard.fromJson(asJsonMap(f))];
    return Paged(total: _int(data['total']) ?? items.length, items: items);
  }

  /// Every face of a file in playing order (all pages: one clip rarely has more than a few
  /// hundred). For the asset page's people.
  Future<List<FaceCard>> facesOfFile(int fileId) async {
    final out = <FaceCard>[];
    for (var offset = 0; offset < 1000; offset += 100) {
      final p = await listFaces(FaceFilter.file(fileId), offset: offset);
      out.addAll(p.items);
      if (p.items.length < 100 || out.length >= p.total) break;
    }
    return out..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Every face on a person's card.
  Future<List<FaceCard>> facesOfPerson(int personId) async {
    final out = <FaceCard>[];
    for (var offset = 0; offset < 2000; offset += 100) {
      final p = await listFaces(FaceFilter.person(personId), offset: offset);
      out.addAll(p.items);
      if (p.items.length < 100 || out.length >= p.total) break;
    }
    return out;
  }

  /// Faces to one person: an existing card ([personId]) or a new one named [name]. At most
  /// 200 at a time; returns the person's id.
  Future<int> assignFaces(List<int> faceIds, {int? personId, String? name}) async {
    final data = await client.post(
      'Face/faces/assign',
      body: {
        'faceIds': faceIds.take(200).toList(),
        if (personId != null) 'personId': personId else 'name': (name ?? '').trim(),
      },
    );
    return _int(data is Map ? data['person_id'] : null) ?? personId ?? 0;
  }

  /// confirm: it is them. reject: not them (back to the unnamed faces). thumbnail: the card's
  /// picture.
  Future<void> reviewFace(int id, FaceReview action) =>
      client.post('Face/faces/$id/review', body: {'action': action.name});

  /// Faces like this one (to gather one person before naming them), and named people it may be.
  Future<SimilarFaces> similarFaces(int faceId, double threshold) async {
    final data = asJsonMap(
      await client.get('Face/faces/$faceId/similar', query: {'threshold': threshold, 'limit': 100}),
    );
    return SimilarFaces(
      faces: [for (final f in asJsonList(data['items'])) FaceCard.fromJson(asJsonMap(f))],
      persons: [for (final p in asJsonList(data['persons'])) PersonCandidate.fromJson(asJsonMap(p))],
    );
  }

  /// Faces that look like this person's, not on their card yet.
  Future<List<FaceCard>> personLookalikes(int personId, double threshold) async {
    final data = asJsonMap(
      await client.get('Face/persons/$personId/search', query: {'threshold': threshold, 'limit': 100}),
    );
    return [for (final f in asJsonList(data['items'])) FaceCard.fromJson(asJsonMap(f))];
  }

  /// The address of a face crop (`Face/faces/{id}/thumbnail`, an API path) with the project;
  /// load it with [CloudClient.mediaHeaders].
  String faceThumbnailUrl(String path) =>
      client.api(path, {if (client.session != null) 'id_project': client.session!.token.project.id}).toString();

  // ---- analysis jobs -----------------------------------------------------------------------

  /// Media files that can be analysed, with their state.
  Future<Paged<FaceFile>> listFaceFiles({String q = '', int offset = 0, int limit = 30}) async {
    final data = asJsonMap(
      await client.get(
        'Face/files',
        query: {if (q.trim().isNotEmpty) 'q': q.trim(), 'offset': offset, 'limit': _clamp(limit)},
      ),
    );
    final items = [for (final f in asJsonList(data['items'])) FaceFile.fromJson(asJsonMap(f))];
    return Paged(total: _int(data['total']) ?? items.length, items: items);
  }

  /// Analyses files (all or nothing: one unsuitable file fails the request). At most 100.
  Future<List<int>> startFaceJobs(List<int> fileIds) async {
    final data = await client.post('Face/jobs', body: {'fileIds': fileIds.take(100).toList()});
    return [for (final id in asJsonList(data is Map ? data['job_ids'] : null)) ?_int(id)];
  }

  Future<Paged<FaceJob>> listFaceJobs({int offset = 0, int limit = 30}) async {
    final data = asJsonMap(await client.get('Face/jobs', query: {'offset': offset, 'limit': _clamp(limit)}));
    final items = [for (final j in asJsonList(data['items'])) FaceJob.fromJson(asJsonMap(j))];
    return Paged(total: _int(data['total']) ?? items.length, items: items);
  }

  /// Runs a failed analysis again (the same job).
  Future<void> retryFaceJob(int id) => client.post('Face/jobs/$id/retry');

  /// The face analysis jobs of one asset, newest first (the general job list, type 8).
  Future<List<FaceAssetJob>> faceJobsOfAsset(int assetId) async {
    final data = await client.post('ProcessServerJob/getTaskListOfAsset', query: {'id_asset': assetId});
    final jobs = [
      for (final raw in asJsonList(data))
        if (raw is Map && _isFaceJob(raw['job_type']) && raw['id_archive_job'] is num)
          FaceAssetJob.fromJson(asJsonMap(raw)),
    ];
    return jobs..sort((a, b) => b.id.compareTo(a.id));
  }

  // ---- search ------------------------------------------------------------------------------

  /// Assets where a person (or the faces of a photo) appear, best match first, with where.
  /// The body is the web's `FaceSearch`: `person_id` (+ `include_similar`) or `request_id`
  /// (+ `face_indices`, `match_mode`), with `threshold`, `index`, `limit`, `facesPerAsset`.
  Future<({List<CloudAsset> items, int total, Map<int, List<FaceMatch>> matches})> faceSearch(
    Map<String, Object?> body,
  ) async {
    final data = asJsonMap(await client.post('Asset/faceSearch', body: body));
    final items = <CloudAsset>[];
    final matches = <int, List<FaceMatch>>{};
    for (final raw in asJsonList(data['items'])) {
      if (raw is! Map) continue;
      final a = CloudAsset.fromJson(asJsonMap(raw));
      items.add(a);
      matches[a.id] = [
        for (final m in asJsonList(raw['faceMatches']))
          if (m is Map && m['id_file_face'] is num) FaceMatch.fromJson(asJsonMap(m)),
      ];
    }
    return (items: items, total: _int(data['totalItem']) ?? items.length, matches: matches);
  }

  /// Uploads a photo to search with (JPEG, PNG or WebP, at most 8 MB); its faces are found in
  /// the background.
  Future<FaceQuery> uploadFaceQuery(Uint8List bytes, String fileName, String contentType) async {
    final boundary = 'easymam${DateTime.now().microsecondsSinceEpoch}';
    final name = fileName.replaceAll('"', '');
    final head = utf8.encode(
      '--$boundary\r\nContent-Disposition: form-data; name="image"; filename="$name"\r\n'
      'Content-Type: $contentType\r\n\r\n',
    );
    final tail = utf8.encode('\r\n--$boundary--\r\n');
    final data = asJsonMap(
      await client.send(
        'POST',
        'Face/queries',
        body: RawBody(Uint8List.fromList([...head, ...bytes, ...tail]), 'multipart/form-data; boundary=$boundary'),
        timeout: const Duration(minutes: 2),
      ),
    );
    return FaceQuery.fromJson('${data['request_id'] ?? ''}', data);
  }

  Future<FaceQuery> getFaceQuery(String id) async =>
      FaceQuery.fromJson(id, asJsonMap(await client.get('Face/queries/${Uri.encodeComponent(id)}')));
}

const faceJobType = 8;
bool _isFaceJob(Object? type) => type == faceJobType || type == 'Face_Vector_Generation' || '$type' == '$faceJobType';

int _clamp(int limit, [int max = 100]) => limit.clamp(1, max);
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
String? _str(Object? v) => v is String ? v : null;

/// Milliseconds (or null) to seconds, never negative.
double _ms(Object? v) {
  final n = _num(v);
  return n == null ? 0 : (n < 0 ? 0 : n) / 1000;
}

/// An API URL as a path under the API root ("Face/faces/901/thumbnail"), without the project:
/// the client adds the server, the session and the project.
String apiPath(String url) {
  final u = Uri.parse(url.startsWith('http') ? url : 'https://api.invalid/${url.replaceFirst(RegExp('^/'), '')}');
  final query = {...u.queryParameters}..remove('id_project');
  final path = u.path.replaceFirst(RegExp(r'^.*?/api/', caseSensitive: false), '').replaceFirst(RegExp('^/'), '');
  return query.isEmpty ? path : '$path?${Uri(queryParameters: query).query}';
}

/// The crop of a face.
String faceThumbPath(int faceId) => 'Face/faces/$faceId/thumbnail';

/// A page of a list.
class Paged<T> {
  const Paged({required this.total, required this.items});
  final int total;
  final List<T> items;
}

/// Which faces `Face/faces` lists.
class FaceFilter {
  const FaceFilter._(this.query);
  FaceFilter.unassigned() : this._({'unassigned': true});
  FaceFilter.person(int id) : this._({'person_id': id});
  FaceFilter.file(int id) : this._({'file_id': id});
  final Map<String, Object?> query;
}

enum FaceReview { confirm, reject, thumbnail }

/// A normalised box (0–1): left, top, width and height of the picture.
class FaceBox {
  const FaceBox(this.x, this.y, this.w, this.h);
  final double x, y, w, h;

  /// Reads a box in any of the usual shapes ({x,y,w,h}, {left,top,width,height} or [x,y,w,h]).
  static FaceBox? read(Object? v) {
    FaceBox? ok(Object? x, Object? y, Object? w, Object? h) {
      final n = [x, y, w, h].map((e) => e is num ? e.toDouble() : double.tryParse('${e ?? ''}')).toList();
      if (n.any((e) => e == null || !e.isFinite)) return null;
      return n[2]! > 0 && n[3]! > 0 ? FaceBox(n[0]!, n[1]!, n[2]!, n[3]!) : null;
    }

    if (v is List && v.length >= 4) return ok(v[0], v[1], v[2], v[3]);
    if (v is Map) return ok(v['x'] ?? v['left'], v['y'] ?? v['top'], v['w'] ?? v['width'], v['h'] ?? v['height']);
    return null;
  }
}

/// One appearance of a face in a file (a range of frames), with its crop. Times in seconds.
class FaceCard {
  const FaceCard({
    required this.id,
    required this.fileId,
    this.assetId,
    this.media = '',
    this.start = 0,
    this.end = 0,
    this.at = 0,
    this.quality = 0,
    this.observations = 0,
    this.personId,
    this.personName,
    this.status,
    this.similarity,
    required this.thumbnailUrl,
    this.box,
  });

  factory FaceCard.fromJson(JsonMap f) {
    final start = _ms(f['start_ms']);
    final id = _int(f['id_file_face']) ?? 0;
    final thumb = _str(f['thumbnail_url']);
    return FaceCard(
      id: id,
      fileId: _int(f['id_file']) ?? 0,
      assetId: _int(f['id_asset']),
      media: _str(f['name']) ?? '',
      start: start,
      end: _ms(f['end_ms']) < start ? start : _ms(f['end_ms']),
      at: f['representative_ms'] != null ? _ms(f['representative_ms']) : start,
      quality: _num(f['quality']) ?? 0,
      observations: _int(f['observations']) ?? 0,
      personId: _int(f['id_person']),
      personName: _str(f['person_name']),
      status: _str(f['match_status']),
      similarity: _num(f['similarity']),
      thumbnailUrl: thumb != null && thumb.isNotEmpty ? apiPath(thumb) : faceThumbPath(id),
      box: FaceBox.read(f['bbox']),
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

  /// Image quality of the crop, for ordering; not a similarity.
  final double quality;
  final int observations;
  final int? personId;
  final String? personName;

  /// confirmed, suggested, rejected …
  final String? status;
  final double? similarity;
  final String thumbnailUrl;
  final FaceBox? box;
}

/// A person card: a name given by someone, or an automatic "Unknown" card.
class FacePerson {
  const FacePerson({
    required this.id,
    this.name,
    this.labelled = false,
    this.media = 0,
    this.videos = 0,
    this.thumbnailFaceId,
  });

  factory FacePerson.fromJson(JsonMap p) {
    final name = _str(p['name']);
    return FacePerson(
      id: _int(p['id_person']) ?? 0,
      name: name != null && name.trim().isNotEmpty ? name : null,
      labelled: p['is_labelled'] is bool ? p['is_labelled'] as bool : name != null && name.isNotEmpty,
      media: _int(p['media_count']) ?? 0,
      videos: _int(p['video_count']) ?? 0,
      thumbnailFaceId: _int(p['thumbnail_face_id']),
    );
  }

  final int id;
  final String? name;

  /// Named by someone (else an automatic Unknown card).
  final bool labelled;

  /// Distinct media files and videos the person is found in.
  final int media;
  final int videos;

  /// The face whose crop is the card's picture.
  final int? thumbnailFaceId;

  FacePerson withName(String? name) => FacePerson(
    id: id,
    name: name,
    labelled: labelled,
    media: media,
    videos: videos,
    thumbnailFaceId: thumbnailFaceId,
  );
}

/// A labelled person the recogniser thinks a face may be.
class PersonCandidate {
  const PersonCandidate({required this.id, this.name, this.thumbnailFaceId, this.similarity});

  factory PersonCandidate.fromJson(JsonMap p) => PersonCandidate(
    id: _int(p['id_person']) ?? 0,
    name: _str(p['name']),
    thumbnailFaceId: _int(p['thumbnail_face_id']),
    similarity: _num(p['similarity']),
  );

  final int id;
  final String? name;
  final int? thumbnailFaceId;
  final double? similarity;
}

class SimilarFaces {
  const SimilarFaces({required this.faces, required this.persons});
  final List<FaceCard> faces;
  final List<PersonCandidate> persons;
}

enum FaceJobState {
  pending('Pending'),
  running('Running'),
  done('Done'),
  failed('Failed'),
  none('None');

  const FaceJobState(this.label);
  final String label;

  static FaceJobState parse(Object? v) {
    final s = '${v ?? ''}';
    for (final x in values) {
      if (x != none && x.label.toLowerCase() == s.toLowerCase()) return x;
    }
    return s.isEmpty ? none : pending;
  }
}

/// A media file and the state of its face analysis.
class FaceFile {
  const FaceFile({required this.fileId, this.filename = '', this.type = '', this.completed = false, required this.state, this.jobId});

  factory FaceFile.fromJson(JsonMap f) {
    final completed = f['completed'] == true;
    return FaceFile(
      fileId: _int(f['id_file']) ?? 0,
      filename: _str(f['filename']) ?? '',
      type: _str(f['type']) ?? '',
      completed: completed,
      state: completed ? FaceJobState.done : FaceJobState.parse(f['state']),
      jobId: _int(f['job_id']),
    );
  }

  final int fileId;
  final String filename;
  final String type;
  final bool completed;
  final FaceJobState state;
  final int? jobId;

  /// Only media never analysed can start; a failed one is retried as the same job.
  bool get startable => state == FaceJobState.none && !completed;
}

class FaceJob {
  const FaceJob({
    required this.id,
    required this.fileId,
    this.name = '',
    required this.state,
    this.progress = 0,
    this.stage,
    this.retry = 0,
    this.createTime,
    this.startTime,
    this.completeTime,
  });

  factory FaceJob.fromJson(JsonMap j) {
    final state = FaceJobState.parse(j['state']);
    return FaceJob(
      id: _int(j['id_archive_job']) ?? 0,
      fileId: _int(j['id_file']) ?? 0,
      name: _str(j['name']) ?? '',
      state: state,
      progress: j['state'] == 'Done' ? 100 : (_num(j['progress']) ?? 0).round().clamp(0, 100),
      stage: _str(j['stage']),
      retry: _int(j['retry']) ?? 0,
      createTime: DateTime.tryParse(_str(j['createTime']) ?? ''),
      startTime: DateTime.tryParse(_str(j['startTime']) ?? ''),
      completeTime: DateTime.tryParse(_str(j['complateTime']) ?? ''),
    );
  }

  final int id;
  final int fileId;
  final String name;
  final FaceJobState state;

  /// 0–100.
  final int progress;
  final String? stage;
  final int retry;
  final DateTime? createTime;
  final DateTime? startTime;
  final DateTime? completeTime;
}

/// A face analysis job of one asset (`ProcessServerJob/getTaskListOfAsset`, type 8).
class FaceAssetJob {
  const FaceAssetJob({
    required this.id,
    required this.state,
    this.progress = 0,
    this.result = '',
    this.createTime,
    this.completeTime,
  });

  factory FaceAssetJob.fromJson(JsonMap t) {
    final result = '${t['result'] ?? ''}'.toLowerCase();
    final complete = _realTime(t['complateTime']);
    final progress = (_num(t['progress']) ?? 0);
    var state = result.contains('fail') || result.contains('cancel') || result.contains('error')
        ? 'failed'
        : result.contains('success') || result.contains('finish') || result.contains('complete')
        ? 'completed'
        : t['active'] == true && complete == null
        ? (progress > 0 ? 'active' : 'pending')
        : complete != null
        ? 'completed'
        : 'pending';
    // A job a server has picked up runs even before it reports any progress.
    if (state == 'pending' && t['is_running'] == true) state = 'active';
    return FaceAssetJob(
      id: _int(t['id_archive_job']) ?? 0,
      state: state,
      progress: state == 'completed' ? 100 : progress.round().clamp(0, 100),
      result: '${t['result'] ?? ''}',
      createTime: DateTime.tryParse('${t['createTime'] ?? ''}'),
      completeTime: complete,
    );
  }

  final int id;

  /// pending | active | completed | failed (the web's `JobState`).
  final String state;
  final int progress;
  final String result;
  final DateTime? createTime;
  final DateTime? completeTime;

  bool get waitingOrRunning => state == 'pending' || state == 'active';
}

/// The API reports "no date" as year 1 or the Unix epoch.
DateTime? _realTime(Object? v) {
  final t = DateTime.tryParse('${v ?? ''}');
  return t != null && t.millisecondsSinceEpoch > 86400000 ? t : null;
}

/// Where a face search found a face in an asset, in seconds.
class FaceMatch {
  const FaceMatch({
    required this.faceId,
    this.start = 0,
    this.end = 0,
    this.at = 0,
    this.similarity,
    this.queryFace,
    this.personId,
    this.personName,
    this.status,
    required this.thumbnailUrl,
  });

  factory FaceMatch.fromJson(JsonMap m) {
    final start = _ms(m['start_ms']);
    final id = _int(m['id_file_face']) ?? 0;
    final thumb = _str(m['thumbnail_url']);
    return FaceMatch(
      faceId: id,
      start: start,
      end: _ms(m['end_ms']) < start ? start : _ms(m['end_ms']),
      at: m['representative_ms'] != null ? _ms(m['representative_ms']) : start,
      similarity: _num(m['similarity']),
      queryFace: _int(m['query_face_index']),
      personId: _int(m['id_person']),
      personName: _str(m['person_name']),
      status: _str(m['match_status']),
      thumbnailUrl: thumb != null && thumb.isNotEmpty ? apiPath(thumb) : faceThumbPath(id),
    );
  }

  final int faceId;
  final double start;
  final double end;
  final double at;
  final double? similarity;
  final int? queryFace;
  final int? personId;
  final String? personName;
  final String? status;
  final String thumbnailUrl;
}

/// A face found in a photo searched with.
class QueryFace {
  const QueryFace({required this.index, this.box, this.thumb});
  final int index;
  final FaceBox? box;

  /// The crop's bytes (from base64), when the server sent one.
  final Uint8List? thumb;
}

/// A photo search: its faces once read.
class FaceQuery {
  const FaceQuery({required this.id, required this.status, this.faces = const [], this.error, this.expiresAt});

  factory FaceQuery.fromJson(String id, JsonMap d) {
    final status = '${d['status'] ?? ''}';
    return FaceQuery(
      id: _str(d['request_id']) ?? id,
      status: status == 'Completed' || status == 'Failed' ? status : 'Pending',
      faces: [
        for (final raw in asJsonList(d['faces']))
          if (raw is Map && raw['index'] is num)
            QueryFace(
              index: (raw['index'] as num).toInt(),
              box: FaceBox.read(raw['bbox']),
              thumb: _base64(_str(raw['thumbnail_base64'])),
            ),
      ],
      error: _str(d['error']) ?? _str(d['detail']),
      expiresAt: DateTime.tryParse('${d['expires_at_utc'] ?? ''}'),
    );
  }

  final String id;

  /// Pending | Completed | Failed.
  final String status;
  final List<QueryFace> faces;
  final String? error;
  final DateTime? expiresAt;
}

Uint8List? _base64(String? v) {
  if (v == null || v.isEmpty) return null;
  try {
    return base64Decode(v.contains(',') ? v.substring(v.indexOf(',') + 1) : v);
  } on FormatException {
    return null;
  }
}

/// Matching strictness offered to people; the API's default is 0.55.
enum FaceThreshold {
  strict(0.65),
  balanced(0.55),
  loose(0.45);

  const FaceThreshold(this.value);
  final double value;
}

/// "Close match" / "Possible match" for a similarity; null when the server gave none.
bool? isCloseMatch(double? similarity) => similarity == null || !similarity.isFinite ? null : similarity >= 0.65;

/// The server's face error codes.
String faceErrorCode(Object? e) => e is CloudException ? e.code : '';

/// The photo search is gone (another session, or older than 15 minutes).
bool faceQueryExpired(Object? e) =>
    faceErrorCode(e) == 'query_expired' || (e is CloudException && e.status == 404 && e.code != 'not_found');
