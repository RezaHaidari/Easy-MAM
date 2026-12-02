import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_ask.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_search.dart';
import '../../data/cloud/cloud_models.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_capabilities.dart';
import '../cloud/search/media_search.dart';
import 'logic/media.dart';
import 'logic/query.dart';
import 'logic/run.dart';

/// Results asked of each engine; filters checked here need a wide first page.
const _limit = 100;

const _weight = {
  EvidenceKind.footage: 6,
  EvidenceKind.similar: 4,
  EvidenceKind.person: 5,
  EvidenceKind.transcript: 3,
  EvidenceKind.ocr: 3,
  EvidenceKind.visual: 3,
  EvidenceKind.marker: 2,
  EvidenceKind.tag: 2,
  EvidenceKind.title: 2,
  EvidenceKind.description: 1,
  EvidenceKind.metadata: 1,
};

/// The file a request searched with is not here any more (the app was restarted).
class MissingMediaError implements Exception {
  const MissingMediaError();

  @override
  String toString() => 'Attach the file again to search with it.';
}

/// Where a search with a file is: sending the file (0–1), then matching it.
typedef MediaProgress = ({bool uploading, double fraction});

/// What the server can answer with, for this project (the web's `useEngines`).
final askEnginesProvider = Provider<AskEngines>((ref) {
  final caps = ref.watch(cloudCapabilitiesProvider).value;
  final faces = ref.watch(faceAvailableProvider).value ?? false;
  return AskEngines(
    visual: caps?.visualSearch ?? false,
    faces: faces,
    transcript: caps?.speechModule ?? false,
    ocr: caps?.ocrModule ?? false,
  );
});

/// The fingerprint search is offered (shared storage, and the server says so).
final askFingerprintProvider = Provider<bool>((ref) => ref.watch(mediaEngineProvider) == MediaEngine.fingerprint);

/// Named people of face recognition, so their names in a request become a person.
final askPeopleProvider = FutureProvider<List<AskPerson>>((ref) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  if (!(ref.watch(faceAvailableProvider).value ?? false)) return const [];
  final api = ref.read(cloudApiProvider);
  try {
    final first = await api.askPersons(limit: 100);
    final more = first.total > 100 ? await api.askPersons(offset: 100, limit: 100) : null;
    return [
      for (final p in [...first.items, ...?more?.items])
        if (p.labelled && (p.name?.trim().isNotEmpty ?? false))
          AskPerson(id: p.id, name: p.name, thumbnailFaceId: p.thumbnailFaceId, media: p.media),
    ];
  } catch (_) {
    return const [];
  }
});

/// Matches below this share are left out (Settings → Preferences, 70 % by default).
final askMatchMinimumProvider = Provider<int>((ref) => ref.watch(mediaSearchProvider.select((s) => s.minimumMatch)));

/// Runs an Ask query live on every engine that can answer it, then explains each result (the
/// web's `runAsk`):
///  - a file → the same footage (fingerprint) and look-alikes (visual search by media);
///  - a named person → face search (where they are on screen);
///  - describing words → visual search and the full-text search over titles, descriptions,
///    tags, markers, metadata, the transcript and text in the picture;
///  - "says …" → the transcript; text "…" → text in the picture;
///  - filters only → the server's filtered search.
/// Every result is checked against the filters here as well.
Future<AskResult> runAsk(
  CloudApi api,
  AskQuery q,
  AskEngines engines, {
  required int minimum,
  required bool canFingerprint,
  void Function(MediaProgress p)? onProgress,
}) async {
  final jobs = <(AskSource, Future<List<CloudAsset>> Function())>[];
  final scene = q.scene.trim();
  final media = q.media;
  if (media != null) {
    final file = mediaFile(media.ref);
    if (file is! String) throw const MissingMediaError();
    final f = File(file);
    final by = mediaEngines(media.kind, media.size, canFingerprint: canFingerprint, vectorSearch: engines.visual);
    // One bar for the file, however many searches send it.
    final sent = <String, double>{};
    void report(String key, double fraction) {
      sent[key] = fraction;
      final done = sent.values.fold<double>(0, (n, v) => n + v) / (sent.isEmpty ? 1 : sent.length);
      onProgress?.call((uploading: done < 1, fraction: done));
    }

    if (by.fingerprint) {
      sent['footage'] = 0;
      jobs.add((
        AskSource.footage,
        () async {
          final page = await api.fingerprintByMedia(f, minimum);
          report('footage', 1);
          return page.items;
        },
      ));
    }
    if (by.visual) {
      sent['similar'] = 0;
      // A similarity of at least the minimum: a distance of at most 1 − minimum.
      final distance = ((1 - minimum / 100) * 1000).round() / 1000;
      jobs.add((
        AskSource.similar,
        () async {
          final hits = await api.searchVisualByMedia(
            f,
            limit: _limit,
            maxDistance: distance < 0.01 ? 0.01 : distance,
            onStatus: (s) => report('similar', s == 'Uploading' ? 0.5 : 1),
          );
          return [for (final h in hits) _withVisual(h)];
        },
      ));
    }
  }
  final person = q.person;
  if (person != null && engines.faces) {
    // Each person named is searched; with several, a result must have them all (checked below).
    for (final p in [person, ...?q.others]) {
      jobs.add((
        AskSource.faces,
        () async => [
          for (final a in await api.askFaceSearch(p.id, limit: _limit)) _withFaceNames(a, p),
        ],
      ));
    }
  }
  if (scene.isNotEmpty && engines.visual) {
    jobs.add((
      AskSource.visual,
      () async => [for (final h in await api.searchVisualPage(scene, limit: _limit)) _withVisual(h)],
    ));
  }
  // The full-text search reads the transcript and the text in the picture too, wherever they exist.
  if (scene.isNotEmpty) {
    jobs.add((AskSource.text, () => api.askTextSearch(scene, transcript: engines.transcript, ocr: engines.ocr)));
  }
  final said = q.said;
  if (said != null && said.isNotEmpty) {
    jobs.add((AskSource.transcript, () => api.askTextSearch(said, transcript: engines.transcript)));
  }
  final onScreen = q.onScreen;
  if (onScreen != null && onScreen.isNotEmpty) {
    jobs.add((AskSource.ocr, () => api.askTextSearch(onScreen, ocr: engines.ocr)));
  }
  if (jobs.isEmpty) {
    final body = askStructuredBody(q);
    jobs.add((AskSource.filters, () async => (await api.searchStructured(body, limit: _limit)).items));
  }

  final settled = await Future.wait([
    for (final (_, run) in jobs)
      run().then<({List<CloudAsset>? items, Object? error})>(
        (v) => (items: v, error: null),
        onError: (Object e) => (items: null, error: e),
      ),
  ]);
  final failed = [
    for (final (i, j) in jobs.indexed)
      if (settled[i].items == null) j.$1,
  ];
  if (failed.length == jobs.length) throw settled.first.error!;

  // The same asset from several searches: one result carrying every search's findings.
  final byId = <int, ({CloudAsset asset, Set<AskSource> sources, List<Evidence> found})>{};
  var unfiltered = 0;
  for (final (i, job) in jobs.indexed) {
    for (final asset in settled[i].items ?? const <CloudAsset>[]) {
      if (asset.raw['type'] == 'Bin') continue;
      unfiltered++;
      final seen = byId[asset.id];
      byId[asset.id] = (
        asset: seen == null ? asset : _mergeFindings(seen.asset, asset),
        sources: {...?seen?.sources, job.$1},
        found: [...?seen?.found, ..._foundBy(job.$1, asset, q, minimum)],
      );
    }
  }

  final words = keywords([q.scene, q.said, q.onScreen].whereType<String>().where((s) => s.isNotEmpty).join(' '));
  final fileFailed = failed.contains(AskSource.footage) && failed.contains(AskSource.similar);
  final hits = <AskHit>[];
  for (final (:asset, :sources, :found) in byId.values) {
    if (!passesFilters(asset, q)) continue;
    final evidence = [...found, ...explain(asset, sources, words, q)];
    bool has(EvidenceKind k) => evidence.any((e) => e.kind == k);
    // What was asked for must be there: the file, the person, the words said, the text in the picture.
    if (q.media != null && !fileFailed && !has(EvidenceKind.footage) && !has(EvidenceKind.similar)) continue;
    if (q.person != null && engines.faces && !failed.contains(AskSource.faces) && !has(EvidenceKind.person)) continue;
    if ((q.others?.isNotEmpty ?? false) && engines.faces && !failed.contains(AskSource.faces)) {
      final ids = {for (final f in _faces(asset)) f['personId']};
      if (![q.person!, ...q.others!].every((p) => ids.contains(p.id))) continue;
    }
    if ((q.said?.isNotEmpty ?? false) &&
        engines.transcript &&
        !failed.contains(AskSource.transcript) &&
        !has(EvidenceKind.transcript)) {
      continue;
    }
    if ((q.onScreen?.isNotEmpty ?? false) && engines.ocr && !failed.contains(AskSource.ocr) && !has(EvidenceKind.ocr)) {
      continue;
    }
    final rank = evidence.fold<double>(
      0,
      (n, e) => n + _weight[e.kind]! * (e.score != null ? (e.score! < 0.3 ? 0.3 : e.score!) : 1),
    );
    hits.add(AskHit(asset: asset, evidence: evidence, at: firstMoment(evidence), rank: rank));
  }
  hits.sort((a, b) => b.rank.compareTo(a.rank));
  return AskResult(
    hits: hits,
    used: [
      for (final (s, _) in jobs)
        if (!failed.contains(s)) s,
    ],
    failed: failed,
    unfiltered: unfiltered,
    at: DateTime.now().millisecondsSinceEpoch,
  );
}

/// Seconds from a fingerprint's "hh:mm:ss:ff" / "hh:mm:ss.fff" / number.
double? _seconds(Object? v) {
  if (v == null || v == '') return null;
  if (v is num) return v.toDouble();
  final text = '$v'.trim();
  if (!text.contains(':')) return double.tryParse(text);
  final nums = [for (final p in text.split(':')) double.tryParse(p) ?? 0];
  if (nums.length == 4) return nums[0] * 3600 + nums[1] * 60 + nums[2] + nums[3] / 25;
  return nums.fold<double>(0, (t, p) => t * 60 + p);
}

double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// What a picture, face or fingerprint search says about an asset it found; media matches under
/// the minimum are dropped here too, in case the server does not apply it.
List<Evidence> _foundBy(AskSource source, CloudAsset a, AskQuery q, int minimumPercent) {
  final minimum = minimumPercent / 100;
  List<Map<Object?, Object?>> list(String key) => [
    for (final x in (a.raw[key] as List?) ?? const [])
      if (x is Map) x,
  ];
  switch (source) {
    case AskSource.footage:
      return [
        for (final m in list('fingerprintMatches').where((m) => (_num(m['matchPercent']) ?? 0) / 100 >= minimum).take(4))
          Evidence(
            kind: EvidenceKind.footage,
            text: q.media?.name ?? '',
            at: _seconds(m['startPosition']),
            score: (_num(m['matchPercent']) ?? 0) / 100,
          ),
      ];
    case AskSource.similar:
      return [
        for (final v in list('visualMatches').where((v) => (_num(v['score']) ?? 0) >= minimum).take(4))
          Evidence(kind: EvidenceKind.similar, text: q.media?.name ?? '', at: _num(v['start']), score: _num(v['score'])),
      ];
    case AskSource.visual:
      return [
        for (final v in list('visualMatches').take(3))
          Evidence(kind: EvidenceKind.visual, text: q.scene, at: _num(v['start']), score: _num(v['score'])),
      ];
    case AskSource.faces:
      return [
        for (final f in list('faceMatches').take(3))
          Evidence(
            kind: EvidenceKind.person,
            text: '${f['personName'] ?? q.person?.name ?? 'Matching face'}',
            at: _num(f['start']),
          ),
      ];
    default:
      return const [];
  }
}

List<Map<Object?, Object?>> _faces(CloudAsset a) => [
  for (final f in (a.raw['faceMatches'] as List?) ?? const [])
    if (f is Map) f,
];

/// A visual hit's asset, carrying its segments as the web's `visualMatches` (seconds).
CloudAsset _withVisual(VisualHit h) => _withRaw(h.asset, {
  'visualMatches': [
    for (final (i, (start, end)) in h.segments.indexed)
      {'start': start, 'end': end, 'score': i < h.scores.length ? h.scores[i] : h.score},
  ],
});

/// A face search hit, its faces as the web reads them (`toMatch`: seconds, camelCase), named
/// after the person searched for where the server does not say.
CloudAsset _withFaceNames(CloudAsset a, PersonRef p) => _withRaw(a, {
  'faceMatches': [
    for (final f in _faces(a))
      () {
        double sec(Object? v) => v is num && v.isFinite ? (v < 0 ? 0 : v / 1000) : 0;
        final start = f['start'] is num ? (f['start'] as num).toDouble() : sec(f['start_ms']);
        final end = f['end'] is num ? (f['end'] as num).toDouble() : sec(f['end_ms']);
        final faceId = f['faceId'] ?? f['id_file_face'];
        final thumb = f['thumbnailUrl'] ?? f['thumbnail_url'];
        return {
          'faceId': faceId,
          'start': start,
          'end': end < start ? start : end,
          'at': f['at'] ?? (f['representative_ms'] is num ? sec(f['representative_ms']) : start),
          'personId': f['personId'] ?? f['id_person'] ?? p.id,
          'personName': f['personName'] ?? f['person_name'] ?? p.name,
          'thumbnailUrl': thumb is String && thumb.isNotEmpty ? thumb : 'Face/faces/$faceId/thumbnail',
        };
      }(),
  ],
});

CloudAsset _withRaw(CloudAsset a, Map<String, Object?> extra) => CloudAsset.fromJson({...a.raw, ...extra});

/// Text findings each full-text search adds to the same asset, and every face found.
CloudAsset _mergeFindings(CloudAsset seen, CloudAsset next) {
  final extra = <String, Object?>{};
  for (final key in ['matchedTranscriptSegments', 'matchedOcrSegments', 'matchedTags', 'matchedTrimPoints', 'visualMatches', 'fingerprintMatches']) {
    final v = next.raw[key];
    if (v is List && v.isNotEmpty) extra[key] = v;
  }
  extra['faceMatches'] = [..._faces(seen), ..._faces(next)];
  return _withRaw(seen, extra);
}

/// The answer to a query, asked live (`useAnswer`): every engine that can answer it, filters
/// checked on each result. The family key is the query (its JSON equality); progress of a file
/// search is on [askProgressProvider].
final askAnswerProvider = FutureProvider.autoDispose.family<AskResult, AskQuery>((ref, query) async {
  final api = ref.watch(cloudApiProvider);
  final engines = ref.watch(askEnginesProvider);
  // Kept a while after the last turn showing it goes, as the web's query cache keeps answers.
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 5), link.close);
  ref.onDispose(timer.cancel);
  return runAsk(
    api,
    query,
    engines,
    minimum: ref.read(askMatchMinimumProvider),
    canFingerprint: ref.read(askFingerprintProvider),
    onProgress: (p) => ref.read(askProgressProvider(query).notifier).set(p),
  );
});

/// Sending and matching a file, per query.
final askProgressProvider = NotifierProvider.family<AskProgress, MediaProgress?, AskQuery>(AskProgress.new);

class AskProgress extends Notifier<MediaProgress?> {
  AskProgress(this.query);
  final AskQuery query;

  @override
  MediaProgress? build() => null;

  void set(MediaProgress? p) => state = p;
}
