// Folders by name, for "move these to Archive 2026" (the web's lib/ask/folders.ts, pure part):
// matched without case or accents, by whole name, then start, then words, then a one-letter slip.
// Turkish endings ("Arşive", "Spora") are tried too. Reading the folder tree (`findFolders`) is
// the app's.

import '../../ai/logic/unicode.dart';
import 'query.dart';

/// A folder of the project, with its path ("News / 2026 / Archive").
class FolderEntry {
  const FolderEntry({required this.id, required this.name, required this.path});

  final int id;
  final String name;
  final String path;
}

class FolderMatch {
  const FolderMatch({required this.id, required this.name, required this.path, required this.score});

  final int id;
  final String name;

  /// "News / 2026 / Archive"
  final String path;

  /// 3 exact, 2 starts with, 1 contains the words, 0.5 one letter off.
  final double score;

  @override
  String toString() => 'FolderMatch($id, $path, $score)';
}

/// One edit apart (a swapped, missing, extra or replaced letter), for names of 5 letters or more.
bool _oneOff(String a, String b) {
  if ((a.length - b.length).abs() > 1 || (a.length < b.length ? a.length : b.length) < 5) return false;
  String from(String s, int i) => i >= s.length ? '' : s.substring(i);
  String at(String s, int i) => i < s.length ? s[i] : '';
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  if (i >= a.length && i >= b.length) return true;
  if (from(a, i + 1) == from(b, i + 1) || from(a, i + 1) == from(b, i) || from(a, i) == from(b, i + 1)) return true;
  return at(a, i) == at(b, i + 1) && at(a, i + 1) == at(b, i) && from(a, i + 2) == from(b, i + 2);
}

final _quotes = RegExp('[’\'"]');
final _ws = RegExp(r'\s+');
final _turkishEnding = RegExp(r'(?:y?[ae]|n[ae]|[iıuü]n[ae]|s[iıuü]n[ae])$', unicode: true);

/// Ways the name may have been typed: as is, and without a Turkish ending ("Arşive" → "Arşiv").
List<String> _variants(String name) {
  final n = fold(name).replaceAll(_quotes, '').replaceAll(_ws, ' ').trim();
  final out = {n};
  final bare = n.replaceFirst(_turkishEnding, '');
  if (bare.length >= 3) out.add(bare);
  return out.toList();
}

/// The folders [name] may mean, best first (at most six).
List<FolderMatch> matchFolders(String name, List<FolderEntry> list) {
  final wanted = _variants(name);
  if (wanted.first.isEmpty) return [];
  final scored = <FolderMatch>[];
  for (final f in list) {
    final n = fold(f.name).trim();
    final p = fold(f.path);
    var score = 0.0;
    for (final w in wanted) {
      final s = n == w || p == w
          ? 3.0
          : n.startsWith(w)
          ? 2.0
          : w.split(' ').every((part) => n.contains(part) || p.contains(part))
          ? 1.0
          : _oneOff(n, w)
          ? 0.5
          : 0.0;
      if (s > score) score = s;
    }
    if (score > 0) scored.add(FolderMatch(id: f.id, name: f.name, path: f.path, score: score));
  }
  // Best first; between equals the shallower folder, then the shorter name.
  return stableSorted(scored, (a, b) {
    if (a.score != b.score) return b.score.compareTo(a.score);
    final depth = a.path.split(' / ').length - b.path.split(' / ').length;
    return depth != 0 ? depth : a.name.length - b.name.length;
  }).take(6).toList();
}
