import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart';

import '../../data/db/text_index.dart';

/// One moment of one file with the evidence that it matches.
class RankedMoment {
  RankedMoment({
    required this.key,
    required this.start,
    required this.end,
    this.lexical = 0,
    this.visual = 0,
    List<SearchMatch>? matches,
  }) : matches = matches ?? [];

  final String key;
  final double start;
  final double end;
  double lexical;
  double visual;
  final List<SearchMatch> matches;

  /// Visual evidence alone ranks below a described match; together they reinforce.
  double get score => 1 - (1 - lexical) * (1 - _visualWeight * visual);

  bool get still => end <= start;

  static const _visualWeight = 0.8;
}

/// Folds text matches (from the [TextIndex]) and visual matches (from the engine) into
/// moments, best first, as the engine ranks its own results: evidence for the same moment
/// (same file, overlapping by half) combines, repeats count once.
List<RankedMoment> rankMoments(List<TextHit> text, List<SearchHit> visual, {int limit = 100, double minScore = 0.05}) {
  final raw = <RankedMoment>[
    for (final t in text)
      RankedMoment(
        key: t.key,
        start: t.start,
        end: t.end,
        lexical: t.score,
        matches: [
          SearchMatch(
            kind: t.kind,
            text: t.title,
            annotation: t.annotation,
            start: t.start,
            end: t.end,
            score: t.score,
          ),
        ],
      ),
    for (final v in visual)
      if (v.key.isNotEmpty)
        RankedMoment(
          key: v.key,
          start: v.start,
          end: v.end,
          lexical: v.lexical,
          visual: v.visual > 0 || v.lexical > 0 ? v.visual : v.score,
          matches: List.of(v.matches),
        ),
  ]..sort((a, b) => b.score.compareTo(a.score));

  final byKey = <String, List<RankedMoment>>{};
  final out = <RankedMoment>[];
  for (final m in raw) {
    final same = byKey[m.key] ??= [];
    final host = same.where((k) => (k.still && m.still) || _overlap(k, m) >= 0.5).firstOrNull;
    if (host == null) {
      same.add(m);
      out.add(m);
      continue;
    }
    host
      ..lexical = math.max(host.lexical, m.lexical)
      ..visual = math.max(host.visual, m.visual);
    for (final match in m.matches) {
      if (host.matches.length >= 6) break;
      host.matches.add(match);
    }
  }
  out.sort((a, b) => b.score.compareTo(a.score));
  return [
    for (final m in out.take(limit))
      if (m.score >= minScore) m,
  ];
}

double _overlap(RankedMoment a, RankedMoment b) {
  final inter = (a.end < b.end ? a.end : b.end) - (a.start > b.start ? a.start : b.start);
  final shorter = math.max(1e-6, math.min(a.end - a.start, b.end - b.start));
  return math.max(0.0, inter) / shorter;
}
