import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../../data/cloud/cloud_api.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_api_search.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../cloud_account.dart';

/// "Find by media": a search with a clip instead of words (`lib/search/media-search.ts`).
///  fingerprint  where this exact audio/video is used (SharedPath projects with fingerprinting);
///  visual       clips that look like this image or short video (vector search).
enum MediaEngine { fingerprint, visual }

enum MediaStage { idle, uploading, matching, done, failed }

/// What was searched with, shown beside each match.
sealed class MediaOrigin {
  const MediaOrigin();
}

class FileOrigin extends MediaOrigin {
  const FileOrigin(this.file);
  final File file;
  String get name => file.uri.pathSegments.last;
  bool get isImage => const {
    'jpg',
    'jpeg',
    'png',
    'heic',
    'webp',
    'gif',
    'tif',
    'tiff',
    'bmp',
  }.contains(name.split('.').last.toLowerCase());
}

class AssetOrigin extends MediaOrigin {
  const AssetOrigin(this.assetId, this.name, {this.start});
  final int assetId;
  final String name;
  final double? start;
}

/// One match of a library asset.
class MatchSegment {
  const MatchSegment({
    required this.key,
    required this.libStart,
    required this.libEnd,
    required this.srcStart,
    required this.duration,
    required this.score,
  });
  final String key;
  final double libStart;
  final double libEnd;

  /// Where it is in the searched clip; null when the engine does not say.
  final double? srcStart;
  final double duration;
  final int score;
}

class MatchedAsset {
  const MatchedAsset(this.asset, this.segments, this.best, this.matchedTime);
  final CloudAsset asset;
  final List<MatchSegment> segments;
  final int best;

  /// Seconds of the asset that matched (overlaps counted once).
  final double matchedTime;
}

double _round(double n) => (n * 1000).round() / 1000;

double _covered(List<(double, double)> ranges) {
  final sorted = [...ranges]..sort((a, b) => a.$1.compareTo(b.$1));
  var total = 0.0;
  var end = double.negativeInfinity;
  for (final (start, stop) in sorted) {
    if (stop <= end) continue;
    total += stop - (start > end ? start : end);
    end = stop;
  }
  return total;
}

MatchedAsset matchedAsset(CloudAsset asset, List<MatchSegment> segments) {
  final sorted = [...segments]
    ..sort((a, b) => a.score != b.score ? b.score.compareTo(a.score) : a.libStart.compareTo(b.libStart));
  return MatchedAsset(
    asset,
    sorted,
    sorted.isEmpty ? 0 : sorted.first.score,
    _covered([for (final s in sorted) (s.libStart, s.libEnd)]),
  );
}

/// Best first.
List<MatchedAsset> sortMatched(List<MatchedAsset> list) =>
    [...list]
      ..sort((a, b) => a.best != b.best ? b.best.compareTo(a.best) : b.segments.length.compareTo(a.segments.length));

/// Plain-language strength of a match.
enum MatchQuality { strong, good, weak }

MatchQuality quality(int score) => score >= 85
    ? MatchQuality.strong
    : score >= 70
    ? MatchQuality.good
    : MatchQuality.weak;

typedef MatchSummary = ({int assets, int segments, double matchedTime, double average, int best, int strong});

MatchSummary summarizeMatches(List<MatchedAsset> list) {
  final all = [for (final m in list) ...m.segments];
  return (
    assets: list.length,
    segments: all.length,
    matchedTime: list.fold(0.0, (n, m) => n + m.matchedTime),
    average: all.isEmpty ? 0 : all.fold(0, (n, s) => n + s.score) / all.length,
    best: all.fold(0, (n, s) => s.score > n ? s.score : n),
    strong: all.where((s) => s.score >= 85).length,
  );
}

String _csvCell(Object? v) {
  // Numbers as a spreadsheet (and the web) writes them: 15, not 15.0.
  final s = v is double && v == v.roundToDouble() ? '${v.toInt()}' : '${v ?? ''}';
  return RegExp(r'[",\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
}

/// One row per match, for a spreadsheet or another system.
List<JsonMap> matchRows(List<MatchedAsset> list) => [
  for (final m in list)
    for (final s in m.segments)
      {
        'id_asset': m.asset.id,
        'name': m.asset.name,
        'score': s.score,
        'library_in': s.libStart,
        'library_out': s.libEnd,
        'source_in': s.srcStart,
        'duration': s.duration,
      },
];

String matchesCsv(List<MatchedAsset> list) {
  const head = ['id_asset', 'media_id', 'name', 'score', 'library_in', 'library_out', 'source_in', 'duration'];
  return [
    head.join(','),
    for (final r in matchRows(list)) head.map((h) => _csvCell(h == 'media_id' ? r['id_asset'] : r[h])).join(','),
  ].join('\n');
}

class MediaSearchState {
  const MediaSearchState({
    this.stage = MediaStage.idle,
    this.origin,
    this.minimumMatch = 70,
    this.source = '',
    this.items = const [],
    this.error,
    this.engine = MediaEngine.fingerprint,
  });

  final MediaStage stage;
  final MediaOrigin? origin;

  /// The threshold of the last search (0–100).
  final int minimumMatch;

  /// What was searched with: a file name or an asset / marker label.
  final String source;
  final List<MatchedAsset> items;
  final String? error;
  final MediaEngine engine;

  bool get busy => stage == MediaStage.uploading || stage == MediaStage.matching;

  MediaSearchState copyWith({
    MediaStage? stage,
    MediaOrigin? origin,
    int? minimumMatch,
    String? source,
    List<MatchedAsset>? items,
    String? Function()? error,
    MediaEngine? engine,
  }) => MediaSearchState(
    stage: stage ?? this.stage,
    origin: origin ?? this.origin,
    minimumMatch: minimumMatch ?? this.minimumMatch,
    source: source ?? this.source,
    items: items ?? this.items,
    error: error != null ? error() : this.error,
    engine: engine ?? this.engine,
  );
}

/// What the server offers (search, visual search, fingerprinting), asked once per server.
final cloudCapabilitiesProvider = FutureProvider<CloudCapabilities?>((ref) async {
  ref.watch(cloudClientProvider);
  try {
    return await ref.read(cloudApiProvider).capabilities();
  } on CloudException {
    return null;
  }
});

/// The engine find by media uses on this server, or none (as the web's `mediaSearchEngine`).
final mediaEngineProvider = Provider<MediaEngine?>((ref) {
  final caps = ref.watch(cloudCapabilitiesProvider).value;
  final project = ref.watch(cloudAccountProvider.select((s) => s.project));
  if (caps == null || project == null) return null;
  final fingerprint =
      caps.searchEnabled == true && project.storageMode == 'SharedPath' && caps.fingerprintEnabled != false;
  if (fingerprint) return MediaEngine.fingerprint;
  return caps.visualSearch ? MediaEngine.visual : null;
});

/// Visual search (a scene described in words) is offered.
final visualSearchProvider = Provider<bool>((ref) => ref.watch(cloudCapabilitiesProvider).value?.visualSearch ?? false);

final mediaSearchProvider = NotifierProvider<MediaSearch, MediaSearchState>(MediaSearch.new);

class MediaSearch extends Notifier<MediaSearchState> {
  var _generation = 0;
  Future<void> Function(int minimumMatch)? _again;

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  MediaSearchState build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    return const MediaSearchState();
  }

  Future<void> _run(
    String source,
    MediaOrigin? origin,
    int minimumMatch,
    MediaEngine engine,
    MediaStage stage,
    Future<List<MatchedAsset>> Function() job,
  ) async {
    final generation = ++_generation;
    state = MediaSearchState(stage: stage, origin: origin, minimumMatch: minimumMatch, source: source, engine: engine);
    try {
      final items = await job();
      if (generation == _generation && ref.mounted) {
        state = state.copyWith(stage: MediaStage.done, items: sortMatched(items));
      }
    } on CloudException catch (e) {
      if (generation == _generation && ref.mounted) {
        state = state.copyWith(stage: MediaStage.failed, error: () => e.message);
      }
    }
  }

  static List<MatchedAsset> _fingerprinted(AssetPage page) {
    final raw = asJsonList(page.raw['assetList']);
    return [
      for (final (i, a) in page.items.indexed)
        matchedAsset(a, [
          for (final (j, m) in fingerprintMatchesOf(asJsonMap(raw[i])).indexed)
            MatchSegment(
              key: 'fp:$i:$j:${m.libStart}',
              libStart: m.libStart,
              libEnd: m.libEnd,
              srcStart: m.srcStart,
              duration: _round(m.libEnd - m.libStart),
              score: m.score,
            ),
        ]),
    ];
  }

  /// Assets containing [file] (fingerprint), or clips that look like it (visual).
  Future<void> byFile(File file, {int? minimumMatch, MediaEngine? engine}) {
    final min = minimumMatch ?? state.minimumMatch;
    final use = engine ?? ref.read(mediaEngineProvider) ?? MediaEngine.visual;
    _again = (m) => byFile(file, minimumMatch: m, engine: use);
    final origin = FileOrigin(file);
    if (use == MediaEngine.visual) {
      return _run(origin.name, origin, min, use, MediaStage.uploading, () async {
        // A similarity is 1 − distance: a 70 % minimum asks for a distance of 0.30 at most.
        final hits = await _api.searchVisualByMedia(
          file,
          maxDistance: (1 - min / 100).clamp(0.01, 1),
          onStatus: (s) {
            if (s == 'Pending' && state.stage == MediaStage.uploading) {
              state = state.copyWith(stage: MediaStage.matching);
            }
          },
        );
        return [
          for (final h in hits)
            matchedAsset(h.asset, [
              for (final (i, (start, end)) in (h.segments.isEmpty ? [(0.0, 0.0)] : h.segments).indexed)
                MatchSegment(
                  key: 'vs:$i:$start',
                  libStart: start,
                  libEnd: end > start ? end : start,
                  srcStart: null,
                  duration: _round(end > start ? end - start : 0),
                  score: ((i < h.scores.length ? h.scores[i] : h.score) * 100).round(),
                ),
            ]),
        ];
      });
    }
    return _run(origin.name, origin, min, use, MediaStage.uploading, () async {
      final page = await _api.fingerprintByMedia(file, min);
      return _fingerprinted(page);
    });
  }

  Future<void> byAsset(CloudAsset asset, {int? minimumMatch}) {
    final min = minimumMatch ?? state.minimumMatch;
    _again = (m) => byAsset(asset, minimumMatch: m);
    return _run(
      asset.name,
      AssetOrigin(asset.id, asset.name),
      min,
      MediaEngine.fingerprint,
      MediaStage.matching,
      () async {
        return _fingerprinted(await _api.fingerprintByAsset(asset.id, min));
      },
    );
  }

  /// A marker's range; [from] is its asset and in point, to show the source beside the matches.
  Future<void> byMarker(int markId, String label, {int? minimumMatch, ({int assetId, double start})? from}) {
    final min = minimumMatch ?? state.minimumMatch;
    _again = (m) => byMarker(markId, label, minimumMatch: m, from: from);
    final origin = from == null ? null : AssetOrigin(from.assetId, label, start: from.start);
    return _run(label, origin, min, MediaEngine.fingerprint, MediaStage.matching, () async {
      return _fingerprinted(await _api.fingerprintByTrimpoint(markId, min));
    });
  }

  /// The same search again with another threshold.
  Future<void> rerun(int minimumMatch) => _again?.call(minimumMatch) ?? Future.value();

  void cancel() {
    _generation++;
    state = state.copyWith(stage: MediaStage.idle);
  }
}
