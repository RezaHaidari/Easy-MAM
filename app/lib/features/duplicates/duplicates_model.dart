/// Near-duplicate review (the web's `lib/duplicates/model.ts`). The API answers "what looks like
/// this one?" for one asset at a time (fingerprints for video and audio, visual similarity for
/// photos), so a scan asks that for each asset in scope and turns the answers into groups.
library;

/// A match of an asset (not itself), 0–1.
typedef Match = ({int id, double score});

/// What the scan found for one asset: the assets that match it.
typedef Finding = ({int source, List<Match> matches});

class DuplicateGroup {
  DuplicateGroup({required this.key, required this.ids, required this.score});

  /// Stable key: the sorted ids.
  final String key;
  final List<int> ids;

  /// Best match in the group, 0–1.
  double score;
}

String pairKey(int a, int b) => a < b ? '$a-$b' : '$b-$a';

/// One group per asset with its matches (a "star", not chains: A like B and B like C does not
/// make A like C). Groups inside a bigger group are dropped, pairs marked "not duplicates" are
/// left out, and the best groups come first.
List<DuplicateGroup> groupFindings(List<Finding> findings, [Set<String> ignored = const {}]) {
  final candidates = <DuplicateGroup>[];
  for (final f in findings) {
    final matches = [
      for (final m in f.matches)
        if (m.id != f.source && !ignored.contains(pairKey(f.source, m.id))) m,
    ];
    if (matches.isEmpty) continue;
    final ids = {f.source, for (final m in matches) m.id}.toList()..sort();
    candidates.add(
      DuplicateGroup(key: ids.join('-'), ids: ids, score: matches.map((m) => m.score).reduce((a, b) => a > b ? a : b)),
    );
  }
  // Bigger groups first, so smaller ones inside them can be dropped.
  candidates.sort((a, b) {
    final c = b.ids.length.compareTo(a.ids.length);
    return c != 0 ? c : b.score.compareTo(a.score);
  });
  final kept = <DuplicateGroup>[];
  for (final g in candidates) {
    final inside = kept.where((k) => g.ids.every(k.ids.contains)).firstOrNull;
    if (inside != null) {
      if (g.score > inside.score) inside.score = g.score;
    } else {
      kept.add(DuplicateGroup(key: g.key, ids: g.ids, score: g.score));
    }
  }
  return kept..sort((a, b) {
    final c = b.score.compareTo(a.score);
    return c != 0 ? c : b.ids.length.compareTo(a.ids.length);
  });
}

/// Every pair of a group, for "not duplicates".
List<String> groupPairs(List<int> ids) => [
  for (var i = 0; i < ids.length; i++)
    for (var j = i + 1; j < ids.length; j++) pairKey(ids[i], ids[j]),
];

/// What [suggestKeep] compares.
typedef KeepFacts = ({int id, int width, int height, int size, DateTime? created, double duration});

/// Which copy to keep by default: the biggest picture, then the longest clip, then the largest
/// file, then the oldest (the first one added).
int? suggestKeep(List<KeepFacts> assets) {
  if (assets.isEmpty) return null;
  final sorted = [...assets]
    ..sort((a, b) {
      var c = (b.width * b.height).compareTo(a.width * a.height);
      if (c != 0) return c;
      c = b.duration.compareTo(a.duration);
      if (c != 0) return c;
      c = b.size.compareTo(a.size);
      if (c != 0) return c;
      final ta = a.created?.millisecondsSinceEpoch ?? 0, tb = b.created?.millisecondsSinceEpoch ?? 0;
      return ta.compareTo(tb);
    });
  return sorted.first.id;
}

/// How strict the scan is: the lowest match that counts as a near-duplicate.
enum Strictness {
  strict(95, 0.96),
  close(90, 0.92),
  loose(80, 0.85);

  const Strictness(this.fingerprint, this.visual);

  /// Fingerprint match, in percent.
  final int fingerprint;

  /// Visual similarity, 0–1.
  final double visual;
}
