// The results of an Ask query (the web's lib/ask/run.ts, without the searches themselves): what
// a result is, why it answers (its evidence), where it opens, and the words worth looking for.
// The searches (`runAsk`, `foundBy`) are the app's, against its cloud API.

import '../../../data/cloud/cloud_models.dart';
import '../../ai/logic/unicode.dart';
import 'json.dart';
import 'query.dart';

enum EvidenceKind { footage, similar, person, visual, transcript, ocr, title, description, tag, marker, metadata }

/// A finding that says why a result answers.
class Evidence {
  const Evidence({required this.kind, required this.text, this.at, this.score});

  final EvidenceKind kind;

  /// The finding in words: a quote, a name, a tag.
  final String text;

  /// Where it is (seconds), when the search says.
  final double? at;

  /// Visual matches: how close (0–1).
  final double? score;

  @override
  bool operator ==(Object other) =>
      other is Evidence && other.kind == kind && other.text == text && other.at == at && other.score == score;

  @override
  int get hashCode => Object.hash(kind, text, at, score);

  @override
  String toString() => 'Evidence(${kind.name}, $text, $at, $score)';
}

const _keep = Object();

/// One result.
class AskHit {
  const AskHit({required this.asset, this.evidence = const [], this.at, this.rank = 0});

  final CloudAsset asset;
  final List<Evidence> evidence;

  /// Where to start playing (seconds): the best finding with a time.
  final double? at;
  final double rank;

  AskHit copyWith({CloudAsset? asset, List<Evidence>? evidence, Object? at = _keep, double? rank}) => AskHit(
    asset: asset ?? this.asset,
    evidence: evidence ?? this.evidence,
    at: identical(at, _keep) ? this.at : at as double?,
    rank: rank ?? this.rank,
  );
}

/// The engines a project has.
class AskEngines {
  const AskEngines({this.visual = false, this.faces = false, this.transcript = false, this.ocr = false});

  final bool visual;
  final bool faces;
  final bool transcript;
  final bool ocr;
}

enum AskSource { footage, similar, faces, visual, text, transcript, ocr, filters }

/// What a query found.
class AskResult {
  const AskResult({required this.hits, this.used = const [], this.failed = const [], this.unfiltered = 0, this.at = 0});

  final List<AskHit> hits;

  /// Searches that answered, and those that failed (the rest still shows).
  final List<AskSource> used;
  final List<AskSource> failed;

  /// Results found before the filters were checked (to explain an empty answer).
  final int unfiltered;

  /// When (milliseconds since the epoch).
  final int at;
}

/// Results asked of each engine; filters checked here need a wide first page.
const askLimit = 100;

/// How much each kind of finding counts towards a result's rank.
const evidenceWeight = {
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

/// A result's rank from its findings.
double rankOf(List<Evidence> evidence) => evidence.fold(
  0.0,
  (n, e) => n + evidenceWeight[e.kind]! * (e.score != null ? (e.score! < 0.3 ? 0.3 : e.score!) : 1),
);

/// The file a request searched with is not in memory any more (the app restarted).
class MissingMediaError implements Exception {
  const MissingMediaError();

  final String message = 'Attach the file again to search with it.';

  @override
  String toString() => message;
}

enum MediaPhase { uploading, matching }

/// Where a search with a file is: sending the file (0–1), then matching it.
typedef MediaProgress = ({MediaPhase phase, double fraction});

const _momentOrder = [
  EvidenceKind.footage,
  EvidenceKind.similar,
  EvidenceKind.transcript,
  EvidenceKind.marker,
  EvidenceKind.ocr,
  EvidenceKind.person,
  EvidenceKind.visual,
];

/// Where a result opens: the first moment of the most telling finding (what is said, a marker or
/// trim, text in the picture, the person, then the picture match).
double? firstMoment(List<Evidence> evidence) {
  for (final kind in _momentOrder) {
    final times = [
      for (final e in evidence)
        if (e.kind == kind && e.at != null) e.at!,
    ];
    if (times.isNotEmpty) return times.reduce((a, b) => a < b ? a : b);
  }
  return null;
}

const _stop = {
  'the',
  'and',
  'with',
  'from',
  'that',
  'this',
  'into',
  'over',
  'under',
  'about',
  'near',
  'some',
  'someone',
  'something',
};
final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Words worth looking for in titles, descriptions and tags.
List<String> keywords(String text) => {
  for (final w in jsLower(text).split(_nonWord))
    if (w.length >= 3 && !_stop.contains(w)) w,
}.toList();

// ---------------------------------------------------------------- What the searches say about an asset

/// A transcript or OCR line a full-text search matched (milliseconds).
typedef SegmentMatch = ({String text, double? startMs, double? endMs, double? representativeMs});

/// A marker or trim a search matched (milliseconds).
typedef TrimMatch = ({String name, String description, double markIn, double markOut});

/// A face a search matched (seconds), the web's `FaceMatch`.
typedef FaceMatch = ({int? personId, String? personName, double start, double end});

/// A picture match (seconds; score 0–1).
typedef VisualMatch = ({double start, double end, double score});

List<SegmentMatch> _segments(Object? raw) => [
  for (final s in asList(raw))
    if (s is Map)
      (
        text: asString(s['text']) ?? '',
        startMs: asDouble(s['startMs']),
        endMs: asDouble(s['endMs']),
        representativeMs: asDouble(s['representativeMs']),
      ),
];

/// The findings of the searches, as the web's `Asset` carries them (in [CloudAsset.raw]).
extension AskAssetMatches on CloudAsset {
  List<SegmentMatch> get matchedTranscriptSegments => _segments(raw['matchedTranscriptSegments']);
  List<SegmentMatch> get matchedOcrSegments => _segments(raw['matchedOcrSegments']);
  List<TrimMatch> get matchedTrimPoints => [
    for (final m in asList(raw['matchedTrimPoints']))
      if (m is Map)
        (
          name: asString(m['name']) ?? '',
          description: asString(m['description']) ?? '',
          markIn: asDouble(m['mark_in']) ?? 0,
          markOut: asDouble(m['mark_out']) ?? 0,
        ),
  ];
  List<String> get matchedTags => [
    for (final t in asList(raw['matchedTags']))
      if (t is Map && t['value'] is String) t['value'] as String,
  ];
  List<FaceMatch> get faceMatches => [
    for (final f in asList(raw['faceMatches']))
      if (f is Map)
        (
          personId: asInt(f['personId']),
          personName: asString(f['personName']),
          start: asDouble(f['start']) ?? 0,
          end: asDouble(f['end']) ?? 0,
        ),
  ];
  List<VisualMatch> get visualMatches => [
    for (final v in asList(raw['visualMatches']))
      if (v is Map) (start: asDouble(v['start']) ?? 0, end: asDouble(v['end']) ?? 0, score: asDouble(v['score']) ?? 0),
  ];

  /// Metadata values as text ("a, b" for lists).
  List<String> get metadataValues => [
    for (final m in asList(raw['metadataList']))
      if (m is Map)
        [
          if (asString(m['stringValue']) case final s? when s.isNotEmpty) s,
          for (final v in asStrings(m['listValues']))
            if (v.isNotEmpty) v,
        ].join(', '),
  ];
}

final _ws = RegExp(r'\s+');

/// A short excerpt of [text] around the first word found, for a description.
String? _excerpt(String text, List<String> words, [int size = 110]) {
  final lower = jsLower(text);
  final found = [
    for (final w in words)
      if (lower.indexOf(w) case final i when i >= 0) i,
  ];
  if (found.isEmpty) return null;
  final at = found.reduce((a, b) => a < b ? a : b);
  final start = at - 30 < 0 ? 0 : at - 30;
  final end = start + size > text.length ? text.length : start + size;
  final out = text.substring(start, end).replaceAll(_ws, ' ').trim();
  return '${start > 0 ? '…' : ''}$out${start + size < text.length ? '…' : ''}';
}

bool _has(String? text, List<String> words) =>
    text != null && text.isNotEmpty && words.any((w) => jsLower(text).contains(w));

/// Why an asset answers the query, in findings people recognise.
List<Evidence> explain(CloudAsset a, Set<AskSource> sources, List<String> words, AskQuery q) {
  final out = <Evidence>[];
  final seen = <String>{};
  void add(Evidence e) {
    if (seen.add('${e.kind.name}|${e.text}|${e.at == null ? '' : jsNum(e.at!)}')) out.add(e);
  }

  for (final s in a.matchedTranscriptSegments.take(3)) {
    if (s.text.isNotEmpty) {
      add(Evidence(kind: EvidenceKind.transcript, text: s.text, at: s.startMs == null ? null : s.startMs! / 1000));
    }
  }
  for (final s in a.matchedOcrSegments.take(3)) {
    if (s.text.isNotEmpty) {
      final ms = s.representativeMs ?? s.startMs;
      add(
        Evidence(
          kind: EvidenceKind.ocr,
          text: s.text,
          at: assetType(a) == 'Video' ? (ms == null ? double.nan : ms / 1000) : null,
        ),
      );
    }
  }
  for (final m in a.matchedTrimPoints.take(3)) {
    final text = m.name.isNotEmpty ? m.name : (m.description.isNotEmpty ? m.description : 'Marker');
    add(Evidence(kind: EvidenceKind.marker, text: text, at: m.markIn / 1000));
  }
  for (final t in a.matchedTags.take(5)) {
    add(Evidence(kind: EvidenceKind.tag, text: t));
  }
  if (words.isNotEmpty) {
    if (_has(a.name, words)) add(Evidence(kind: EvidenceKind.title, text: a.name));
    final description = _has(a.description, words) ? _excerpt(a.description, words) : null;
    if (description != null) add(Evidence(kind: EvidenceKind.description, text: description));
    for (final value in a.metadataValues.take(40)) {
      if (_has(value, words)) {
        add(Evidence(kind: EvidenceKind.metadata, text: value.length > 90 ? '${value.substring(0, 88)}…' : value));
      }
    }
    // The full-text search found it without saying where: its findings are in the asset's text.
    if (sources.contains(AskSource.text) && out.isEmpty) add(Evidence(kind: EvidenceKind.metadata, text: q.scene));
  }
  return out;
}
