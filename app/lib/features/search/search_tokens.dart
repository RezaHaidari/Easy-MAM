import '../../domain/entities/video_item.dart';
import 'search_controller.dart' show SearchScope;

/// The typed filters of a library search, as on the web: `type:video`, `dur:>60`,
/// `res:4k`, `aspect:portrait`, `in:speech`, `said:goal`, `tag:dog`, `name:beach`,
/// `has:script`, `no:proxy`, `is:favorite`, `added:week`. Everything else is the text to
/// find.
class ParsedQuery {
  const ParsedQuery({this.text = '', this.filters = const [], this.scope});

  /// The words to look for (filters removed).
  final String text;
  final List<SearchFilter> filters;

  /// A scope the query asks for (`in:`, `said:`, `tag:`), overriding the chosen one.
  final SearchScope? scope;

  bool get isEmpty => text.isEmpty && filters.isEmpty;

  /// Whether [item] passes every filter (favourites are told by [isFavorite]).
  bool accepts(VideoItem item, {bool Function(String id)? isFavorite, DateTime? now}) =>
      filters.every((f) => f.accepts(item, isFavorite: isFavorite, now: now ?? DateTime.now()));

  static final _token = RegExp(r'''(\w+):("[^"]*"|\S*)''');

  static ParsedQuery parse(String query) {
    final filters = <SearchFilter>[];
    SearchScope? scope;
    final words = <String>[];
    var rest = query;
    for (final m in _token.allMatches(query)) {
      final key = m.group(1)!.toLowerCase();
      var value = m.group(2)!;
      if (value.startsWith('"') && value.endsWith('"') && value.length >= 2) {
        value = value.substring(1, value.length - 1);
      }
      final filter = SearchFilter.of(key, value);
      final inScope = switch (key) {
        'in' => SearchScope.values.where((s) => s.name == value.toLowerCase()).firstOrNull,
        'said' => SearchScope.speech,
        'tag' => SearchScope.tags,
        _ => null,
      };
      if (filter == null && inScope == null) continue; // not a filter: keep it as text
      rest = rest.replaceFirst(m.group(0)!, ' ');
      if (filter != null) filters.add(filter);
      if (inScope != null) {
        scope = inScope;
        // said:/tag: search their words in that kind of evidence.
        if (key != 'in' && value.isNotEmpty) words.add(value);
      }
    }
    final text = [...rest.split(RegExp(r'\s+')).where((w) => w.isNotEmpty), ...words].join(' ');
    return ParsedQuery(text: text, filters: filters, scope: scope);
  }
}

enum FilterKind { type, duration, resolution, aspect, name, has, no, favorite, added }

/// One typed filter, kept with its token (for the chips that remove it).
class SearchFilter {
  const SearchFilter(this.kind, this.token, this.test);

  final FilterKind kind;

  /// As typed (`dur:>60`).
  final String token;
  final bool Function(VideoItem item, bool Function(String id)? isFavorite, DateTime now) test;

  bool accepts(VideoItem item, {bool Function(String id)? isFavorite, required DateTime now}) =>
      test(item, isFavorite, now);

  static SearchFilter? of(String key, String value) {
    final v = value.toLowerCase();
    final token = '$key:$value';
    switch (key) {
      case 'type' || 'kind':
        if (v.startsWith('vid')) return SearchFilter(FilterKind.type, token, (i, _, _) => !i.isImage);
        if (v.startsWith('im') || v.startsWith('photo')) {
          return SearchFilter(FilterKind.type, token, (i, _, _) => i.isImage);
        }
        return null;
      case 'dur' || 'duration' || 'length':
        final range = _seconds(v);
        if (range == null) return null;
        return SearchFilter(
          FilterKind.duration,
          token,
          (i, _, _) => !i.isImage && i.durationSec >= range.$1 && i.durationSec <= range.$2,
        );
      case 'res' || 'resolution':
        final min = switch (v) {
          '8k' => 4320,
          '4k' || 'uhd' || '2160' || '2160p' => 2160,
          '1440' || '1440p' || '2k' => 1440,
          '1080' || '1080p' || 'fhd' || 'hd' => 1080,
          '720' || '720p' => 720,
          'sd' => 0,
          _ => int.tryParse(v.replaceAll('p', '')),
        };
        if (min == null) return null;
        if (v == 'sd') return SearchFilter(FilterKind.resolution, token, (i, _, _) => i.height > 0 && _short(i) < 720);
        return SearchFilter(FilterKind.resolution, token, (i, _, _) => _short(i) >= min);
      case 'aspect':
        final bool Function(double r)? test = switch (v) {
          'portrait' || 'vertical' || '9:16' => (r) => r < 0.9,
          'square' || '1:1' => (r) => r >= 0.9 && r <= 1.1,
          'landscape' || 'horizontal' => (r) => r > 1.1,
          '16:9' => (r) => (r - 16 / 9).abs() < 0.05,
          '4:3' => (r) => (r - 4 / 3).abs() < 0.05,
          _ => null,
        };
        if (test == null) return null;
        return SearchFilter(FilterKind.aspect, token, (i, _, _) => i.height > 0 && test(i.width / i.height));
      case 'name':
        if (v.isEmpty) return null;
        return SearchFilter(FilterKind.name, token, (i, _, _) => i.name.toLowerCase().contains(v));
      case 'has' || 'no':
        final has = key == 'has';
        final bool Function(VideoItem i)? test = switch (v) {
          'script' || 'description' => (i) => i.analyzedDepth != null,
          'proxy' => (i) => i.hasProxy,
          'poster' || 'thumbnail' => (i) => i.posterPath != null,
          _ => null,
        };
        if (test == null) return null;
        return SearchFilter(has ? FilterKind.has : FilterKind.no, token, (i, _, _) => test(i) == has);
      case 'is':
        if (v != 'favorite' && v != 'favourite' && v != 'fav') return null;
        return SearchFilter(FilterKind.favorite, token, (i, fav, _) => fav?.call(i.id) ?? false);
      case 'added' || 'created':
        final days = switch (v) {
          'today' => 1,
          'week' => 7,
          'month' => 31,
          'year' => 366,
          _ => null,
        };
        if (days == null) return null;
        return SearchFilter(FilterKind.added, token, (i, _, now) => now.difference(i.addedAt) <= Duration(days: days));
    }
    return null;
  }

  static int _short(VideoItem i) => i.width < i.height ? i.width : i.height;

  /// `>60`, `<30`, `10-60`, `1:30-2:00`, `5m`, `>1h` → seconds (low, high).
  static (double, double)? _seconds(String v) {
    double? parse(String s) {
      s = s.trim();
      if (s.isEmpty) return null;
      if (s.contains(':')) {
        final parts = s.split(':').map(double.tryParse).toList();
        if (parts.any((p) => p == null)) return null;
        return parts.fold<double>(0, (acc, p) => acc * 60 + p!);
      }
      final unit = s[s.length - 1];
      final n = double.tryParse(RegExp('[hms]').hasMatch(unit) ? s.substring(0, s.length - 1) : s);
      if (n == null) return null;
      return switch (unit) {
        'h' => n * 3600,
        'm' => n * 60,
        _ => n,
      };
    }

    if (v.startsWith('>')) {
      final n = parse(v.substring(1));
      return n == null ? null : (n, double.infinity);
    }
    if (v.startsWith('<')) {
      final n = parse(v.substring(1));
      return n == null ? null : (0, n);
    }
    if (v.contains('-')) {
      final [a, b] = v.split('-').take(2).toList();
      final lo = parse(a), hi = parse(b);
      return lo == null || hi == null ? null : (lo, hi);
    }
    final n = parse(v);
    return n == null ? null : (n * 0.9, n * 1.1);
  }
}

/// A completion offered while typing in the search field.
class TokenSuggestion {
  const TokenSuggestion(this.insert, this.hint);

  /// What replaces the word being typed.
  final String insert;
  final String hint;
}

/// Completions for the last word of [query]: filter names, then their values.
List<TokenSuggestion> tokenSuggestions(String query) {
  final word = query.split(RegExp(r'\s')).last.toLowerCase();
  if (word.isEmpty) return const [];
  const keys = {
    'type:': 'video or image',
    'dur:': 'length in seconds: >60, <30, 10-60',
    'res:': 'resolution: 4k, 1080, 720, sd',
    'aspect:': 'portrait, landscape, square',
    'in:': 'scenes, speech, tags, safety, visual',
    'said:': 'words spoken',
    'tag:': 'a keyword',
    'name:': 'part of the file name',
    'has:': 'script, proxy, poster',
    'no:': 'script, proxy, poster',
    'is:': 'favorite',
    'added:': 'today, week, month, year',
  };
  const values = {
    'type:': ['video', 'image'],
    'res:': ['4k', '1080', '720', 'sd'],
    'aspect:': ['landscape', 'portrait', 'square', '16:9'],
    'in:': ['scenes', 'speech', 'tags', 'safety', 'visual'],
    'has:': ['script', 'proxy', 'poster'],
    'no:': ['script', 'proxy', 'poster'],
    'is:': ['favorite'],
    'added:': ['today', 'week', 'month', 'year'],
    'dur:': ['>60', '<30', '10-60', '>10m'],
  };
  final colon = word.indexOf(':');
  if (colon < 0) {
    return [
      for (final MapEntry(:key, :value) in keys.entries)
        if (key.startsWith(word)) TokenSuggestion(key, value),
    ];
  }
  final key = word.substring(0, colon + 1);
  final typed = word.substring(colon + 1);
  return [
    for (final v in values[key] ?? const <String>[])
      if (v.startsWith(typed) && v != typed) TokenSuggestion('$key$v', keys[key] ?? ''),
  ];
}

/// [query] with its last word replaced by [insert] (and a space to go on typing).
String applySuggestion(String query, String insert) {
  final i = query.lastIndexOf(RegExp(r'\s'));
  final head = i < 0 ? '' : query.substring(0, i + 1);
  return '$head$insert${insert.endsWith(':') ? '' : ' '}';
}

// ---- editing a query's filters (the filter panel) ----------------------------------------

final _tokenAt = RegExp(r'''(\w+):("[^"]*"|\S*)''');

String _unquote(String v) => v.length >= 2 && v.startsWith('"') && v.endsWith('"') ? v.substring(1, v.length - 1) : v;

String _tidy(String q) => q.replaceAll(RegExp(r'\s+'), ' ').trim();

/// The value of the first token of [query] whose key is one of [keys] (quotes removed).
String? tokenValue(String query, Set<String> keys) {
  for (final m in _tokenAt.allMatches(query)) {
    if (keys.contains(m.group(1)!.toLowerCase())) return _unquote(m.group(2)!);
  }
  return null;
}

/// [query] without its tokens of [keys] (all of them, or only those with a value in
/// [values]), then with `key:value` added when [value] is given (quoted when it has spaces).
String withToken(String query, Set<String> keys, String key, String? value, {Set<String>? values}) {
  final rest = query.replaceAllMapped(_tokenAt, (m) {
    final k = m.group(1)!.toLowerCase();
    if (!keys.contains(k)) return m.group(0)!;
    if (values != null && !values.contains(_unquote(m.group(2)!).toLowerCase())) return m.group(0)!;
    return ' ';
  });
  final v = value?.trim() ?? '';
  if (v.isEmpty) return _tidy(rest);
  return _tidy('$rest $key:${v.contains(' ') ? '"$v"' : v}');
}

/// Whether [query] asks for items with [flag] (`has:`), without it (`no:`), or either (null).
bool? hasFlag(String query, String flag) {
  for (final m in _tokenAt.allMatches(query)) {
    if (_unquote(m.group(2)!).toLowerCase() != flag) continue;
    switch (m.group(1)!.toLowerCase()) {
      case 'has':
        return true;
      case 'no':
        return false;
    }
  }
  return null;
}

/// [query] asking for items with [flag] ([on] true), without it (false), or either (null).
String withHasFlag(String query, String flag, bool? on) {
  final rest = withToken(query, const {'has', 'no'}, '', null, values: {flag});
  return on == null ? rest : _tidy('$rest ${on ? 'has' : 'no'}:$flag');
}
