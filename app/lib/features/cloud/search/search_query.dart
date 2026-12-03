import '../../../l10n/app_localizations.dart';
import '../../../shared/ui/color_labels.dart';

/// The cloud search a user is looking at, as the web keeps it in its URL (`lib/search/state.ts`,
/// `url.ts`, `chips.ts`, `tokens.ts`, `query.ts`): saved and recent searches are its query
/// string, so they read the same in both apps.
///
/// APIs for the search box (see also `prompt_filters.dart`, `suggest_values.dart`,
/// `refine.dart`, `chips.dart`):
///  - `applyTokens(base, input)`: typed `key:value` filters (`size:>10gb`, `label:red` …) on
///    top of a search; `tokenSuggestions(input, labs: …)` completes the token being typed.
///  - `parseSizeFilter('>10gb')` → `'10000000000-'`, `parseSizeValue('1.5tb')` → bytes,
///    `sizeRange`, `sizeBytes`, `mergeSize`, `mergeDuration`, `sizeLabel`, `bytesLabel`.
///  - `activeChips(l, s, …)`: the active filters as removable pills.
///  - `planSearch(s, rating: …)` and `withLabel(s, plan, ids)`: how a search is sent.

enum MediaTab {
  all('all', null),
  video('video', 'Video'),
  image('image', 'Image'),
  audio('audio', 'Audio'),
  document('document', 'Document'),
  graphics('graphics', 'CG_Item'),
  caption('caption', 'Closed_Caption');

  const MediaTab(this.id, this.apiType);
  final String id;

  /// The server's asset type (`type` of getAssetList3).
  final String? apiType;

  static MediaTab? byId(String? id) => values.where((t) => t.id == id).firstOrNull;

  String label(AppLocalizations l) => switch (this) {
    all => l.filterAll,
    video => l.searchTabVideo,
    image => l.searchTabImages,
    audio => l.searchTabAudio,
    document => l.searchTabDocuments,
    graphics => l.searchTabGraphics,
    caption => l.searchTabCaptions,
  };
}

enum ViewMode { grid, justified, list, filmstrip }

enum SortKey {
  relevance('relevance'),
  newest('newest'),
  oldest('oldest'),
  name('name'),
  nameDesc('name_desc'),
  longest('longest'),
  shortest('shortest'),
  largest('largest');

  const SortKey(this.id);
  final String id;
  static SortKey? byId(String? id) => values.where((s) => s.id == id).firstOrNull;
}

/// The view a tab opens in when none was chosen: photos read best in a justified grid.
ViewMode defaultView(MediaTab tab) => switch (tab) {
  MediaTab.image => ViewMode.justified,
  MediaTab.document || MediaTab.audio || MediaTab.caption => ViewMode.list,
  _ => ViewMode.grid,
};

// ---------------------------------------------------------------------------------- buckets

class DurationBucket {
  const DurationBucket(this.id, this.min, this.max);
  final String id;
  final double? min;
  final double? max;

  String label(AppLocalizations l) => switch (id) {
    'lt30s' => l.searchDurUnder30s,
    '30s-2m' => l.searchDur30sTo2m,
    '2m-10m' => l.searchDur2mTo10m,
    '10m-60m' => l.searchDur10mTo60m,
    _ => l.searchDurOver1h,
  };
}

const durationBuckets = [
  DurationBucket('lt30s', null, 30),
  DurationBucket('30s-2m', 30, 120),
  DurationBucket('2m-10m', 120, 600),
  DurationBucket('10m-60m', 600, 3600),
  DurationBucket('gt1h', 3600, null),
];

/// File size presets (decimal units, as storage is sold); a prompt ("bigger than 25 GB") sets
/// any other.
class SizeBucket {
  const SizeBucket(this.value);

  /// "min-max" in bytes.
  final String value;

  String label(AppLocalizations l) => switch (value) {
    '-100000000' => l.searchSizeUnder100MB,
    '100000000-1000000000' => l.searchSize100MBTo1GB,
    '1000000000-10000000000' => l.searchSize1To10GB,
    _ => l.searchSizeOver10GB,
  };
}

const sizeBuckets = [
  SizeBucket('-100000000'),
  SizeBucket('100000000-1000000000'),
  SizeBucket('1000000000-10000000000'),
  SizeBucket('10000000000-'),
];

/// Classes by picture height, so 1080 covers 1920×1080 and 1440×1080 alike.
class Resolution {
  const Resolution(this.id, this.label, {this.minHeight, this.maxHeight});
  final String id;
  final String label;
  final int? minHeight;
  final int? maxHeight;

  String hint(AppLocalizations l) => switch (id) {
    'sd' => l.searchResSdHint,
    'hd' => '720p',
    'fhd' => '1080p',
    _ => l.searchResUhdHint,
  };
}

const resolutions = [
  Resolution('sd', 'SD', maxHeight: 719),
  Resolution('hd', 'HD', minHeight: 720, maxHeight: 1079),
  Resolution('fhd', 'Full HD', minHeight: 1080, maxHeight: 2159),
  Resolution('uhd', 'UHD / 4K', minHeight: 2160),
];

const frameRates = ['23.976', '24', '25', '29.97', '30', '50', '59.94', '60'];
const aspects = ['16:9', '4:3', '1:1', '9:16', '21:9', '16:10'];
const audioChannels = [2, 4, 6, 8, 16];
const minWidths = [1280, 1920, 3840, 6000];

class DatePreset {
  const DatePreset(this.id, this.days);
  final String id;
  final int days;

  String label(AppLocalizations l) => switch (id) {
    'today' => l.filterToday,
    '7d' => l.filterLast7Days,
    '30d' => l.filterLast30Days,
    '90d' => l.searchLast90Days,
    _ => l.searchLast12Months,
  };
}

const datePresets = [
  DatePreset('today', 0),
  DatePreset('7d', 7),
  DatePreset('30d', 30),
  DatePreset('90d', 90),
  DatePreset('365d', 365),
];

/// Media state flags; "no-proxy" negates one. `bookmarked` is the user's own bookmarks
/// (`is_favorite`), offered only where the server keeps them.
const hasFlags = ['proxy', 'thumbnail', 'qc', 'completed', 'bookmarked'];

String hasFlagLabel(AppLocalizations l, String flag, {bool negated = false}) => switch ((flag, negated)) {
  ('proxy', false) => l.searchHasProxy,
  ('proxy', true) => l.searchNoProxy,
  ('thumbnail', false) => l.searchHasThumbnail,
  ('thumbnail', true) => l.searchNoThumbnail,
  ('qc', false) => l.searchQcPassed,
  ('qc', true) => l.searchQcNotPassed,
  ('completed', false) => l.searchCompleted,
  ('completed', true) => l.searchNotCompleted,
  ('bookmarked', false) => l.searchBookmarked,
  _ => l.searchNotBookmarked,
};

// ------------------------------------------------------------------------------------ state

const _keep = Object();

class SearchState {
  const SearchState({
    this.q = '',
    this.type = MediaTab.all,
    this.dur,
    this.size,
    this.res,
    this.fps,
    this.aspect,
    this.ach,
    this.minw,
    this.created,
    this.updated,
    this.by,
    this.tag,
    this.marker,
    this.name,
    this.desc,
    this.format,
    this.has = const [],
    this.rating,
    this.label,
    this.meta = const {},
    this.bin,
    this.sort = SortKey.relevance,
    this.view,
    this.visual = false,
    this.faces,
    this.ocr = false,
    this.transcript = false,
  });

  static const empty = SearchState();

  /// Free text.
  final String q;
  final MediaTab type;

  /// A duration bucket id or a custom "min-max" range in seconds (either side optional).
  final String? dur;

  /// A file size range in bytes, "min-max" (either side optional).
  final String? size;
  final String? res;
  final String? fps;
  final String? aspect;

  /// Minimum audio channels.
  final int? ach;

  /// Minimum picture width (photos).
  final int? minw;

  /// A date preset id or "YYYY-MM-DD..YYYY-MM-DD" (either side optional).
  final String? created;
  final String? updated;
  final String? by;
  final String? tag;
  final String? marker;
  final String? name;
  final String? desc;
  final String? format;
  final List<String> has;

  /// Star rating at least this (1–5), where the project has a Rating field.
  final int? rating;

  /// Colour label (kept on this device, see `shared/ui/results/labels.dart`); not a server
  /// filter.
  final ColorLabel? label;

  /// User-defined metadata filters: id_metadata_group_relation → value.
  final Map<String, String> meta;

  /// Restricted to a folder (and its sub-folders).
  final int? bin;
  final SortKey sort;
  final ViewMode? view;

  /// The text describes a scene, matched against the pictures (vector search).
  final bool visual;

  /// A person (face recognition): the clips they appear in, searched on its own. The web keeps
  /// one person (`face`); this list holds at most that one (see [face]).
  final List<int>? faces;

  /// "Include text in picture": the free text also matches text read in the picture (OCR).
  final bool ocr;

  /// "Include transcript": the free text also matches what is said in clips.
  final bool transcript;

  /// The person searched (the web's `face`).
  int? get face => faces?.firstOrNull;

  ViewMode get effectiveView => view ?? defaultView(type);

  /// [face] sets the person searched (null: none); it wins over [faces].
  SearchState copyWith({
    String? q,
    MediaTab? type,
    Object? dur = _keep,
    Object? size = _keep,
    Object? res = _keep,
    Object? fps = _keep,
    Object? aspect = _keep,
    Object? ach = _keep,
    Object? minw = _keep,
    Object? created = _keep,
    Object? updated = _keep,
    Object? by = _keep,
    Object? tag = _keep,
    Object? marker = _keep,
    Object? name = _keep,
    Object? desc = _keep,
    Object? format = _keep,
    List<String>? has,
    Object? rating = _keep,
    Object? label = _keep,
    Map<String, String>? meta,
    Object? bin = _keep,
    SortKey? sort,
    Object? view = _keep,
    bool? visual,
    Object? faces = _keep,
    Object? face = _keep,
    bool? ocr,
    bool? transcript,
  }) {
    T? pick<T>(Object? v, T? old) => identical(v, _keep) ? old : v as T?;
    return SearchState(
      q: q ?? this.q,
      type: type ?? this.type,
      dur: pick(dur, this.dur),
      size: pick(size, this.size),
      res: pick(res, this.res),
      fps: pick(fps, this.fps),
      aspect: pick(aspect, this.aspect),
      ach: pick(ach, this.ach),
      minw: pick(minw, this.minw),
      created: pick(created, this.created),
      updated: pick(updated, this.updated),
      by: pick(by, this.by),
      tag: pick(tag, this.tag),
      marker: pick(marker, this.marker),
      name: pick(name, this.name),
      desc: pick(desc, this.desc),
      format: pick(format, this.format),
      has: has ?? this.has,
      rating: pick(rating, this.rating),
      label: pick(label, this.label),
      meta: meta ?? this.meta,
      bin: pick(bin, this.bin),
      sort: sort ?? this.sort,
      view: pick(view, this.view),
      visual: visual ?? this.visual,
      faces: identical(face, _keep) ? pick(faces, this.faces) : (face == null ? null : [face as int]),
      ocr: ocr ?? this.ocr,
      transcript: transcript ?? this.transcript,
    );
  }

  /// True when anything other than free text, sort and view narrows the search. A colour
  /// label is not a server filter: text beside it is still searched everywhere.
  bool get hasFilters =>
      type != MediaTab.all ||
      [dur, size, res, fps, aspect, created, updated, by, tag, marker, name, desc, format].any((v) => v != null) ||
      ach != null ||
      minw != null ||
      has.isNotEmpty ||
      rating != null ||
      meta.isNotEmpty ||
      face != null ||
      bin != null;

  bool get isEmpty => q.trim().isEmpty && !hasFilters && label == null;

  /// The search as the server is asked for it: what features that are off would add is left
  /// out (a saved search with them still works as an ordinary one).
  SearchState withLabs(SearchLabs labs) {
    if ((labs.faces || face == null) && (labs.ocr || !ocr) && (labs.speech || !transcript)) return this;
    return copyWith(
      faces: labs.faces ? faces : null,
      ocr: labs.ocr && ocr,
      transcript: labs.speech && transcript,
    );
  }

  /// Every filter cleared; the text, media type, sort and view stay.
  SearchState clearFilters() => SearchState(q: q, type: type, sort: sort, view: view);

  // -------------------------------------------------------------------------------- the URL

  /// The canonical query string (stable key order, defaults left out), as the web's URL:
  ///   q=flood&type=video&dur=2m-10m&size=1000000000-&res=uhd&created=7d&has=no-qc%2Cproxy&m.501=Final&sort=newest
  String serialize() {
    final p = <(String, String)>[];
    void set(String key, Object? value) {
      if (value != null && '$value' != '') p.add((key, '$value'));
    }

    set('q', q.trim());
    if (type != MediaTab.all) set('type', type.id);
    set('dur', dur);
    set('size', size);
    set('res', res);
    set('fps', fps);
    set('aspect', aspect);
    set('ach', ach);
    set('minw', minw);
    set('created', created);
    set('updated', updated);
    set('by', by);
    set('tag', tag);
    set('marker', marker);
    set('name', name);
    set('desc', desc);
    set('format', format);
    if (has.isNotEmpty) set('has', ([...has]..sort()).join(','));
    for (final key in meta.keys.toList()..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0))) {
      set('m.$key', meta[key]);
    }
    set('rating', rating);
    set('label', label?.name);
    set('bin', bin);
    if (sort != SortKey.relevance) set('sort', sort.id);
    set('view', view?.name);
    if (visual) set('vs', 1);
    set('face', face);
    if (ocr) set('ocr', 1);
    if (transcript) set('tr', 1);
    return [for (final (k, v) in p) '${Uri.encodeQueryComponent(k)}=${Uri.encodeQueryComponent(v)}'].join('&');
  }

  /// The part that changes the server request (sort and view are applied here).
  String get requestKey => copyWith(sort: SortKey.relevance, view: null).serialize();

  static final _dateValue = RegExp(r'^(\d{4}-\d{2}-\d{2})?(\.\.(\d{4}-\d{2}-\d{2})?)?$');
  static final _rangeValue = RegExp(r'^(\d+(\.\d+)?)?-(\d+(\.\d+)?)?$');

  /// A query string back to a search. Unknown or malformed values are dropped, so an old or
  /// hand-edited one always opens a valid search.
  static SearchState parse(String query) {
    final params = <String, String>{};
    final meta = <String, String>{};
    for (final part in query.split('&')) {
      if (part.isEmpty) continue;
      final i = part.indexOf('=');
      final key = Uri.decodeQueryComponent(i < 0 ? part : part.substring(0, i));
      final value = i < 0 ? '' : Uri.decodeQueryComponent(part.substring(i + 1));
      final m = RegExp(r'^m\.(\d+)$').firstMatch(key);
      if (m != null && value.trim().isNotEmpty) {
        meta[m.group(1)!] = _cut(value.trim(), 200);
      } else {
        params.putIfAbsent(key, () => value);
      }
    }
    int? positive(String? v) {
      final n = num.tryParse(v?.trim() ?? '');
      return n != null && n == n.roundToDouble() && n > 0 ? n.toInt() : null;
    }

    String? text(String? v, [int max = 200]) {
      final t = v?.trim();
      return t == null || t.isEmpty ? null : _cut(t, max);
    }

    String? date(String? v) {
      if (v == null || v.isEmpty) return null;
      if (datePresets.any((p) => p.id == v)) return v;
      return _dateValue.hasMatch(v) && v != '..' ? v : null;
    }

    final dur = params['dur'];
    final size = params['size'];
    final fps = params['fps'];
    final aspect = params['aspect'];
    final hasValues = {
      for (final f in hasFlags) ...[f, 'no-$f'],
    };
    // Older links could name several people; a person search takes one.
    final faceIds = {
      for (final x in (params['face'] ?? '').split(','))
        if (int.tryParse(x) case final n? when n > 0) n,
    }.toList()..sort();
    // Older links carried the words read in the picture (`ocr=`) or spoken (`speech=`): they
    // join the search text, and `speech=` is a transcript search now.
    final speech = text(params['speech']);
    final ocrWords = params['ocr'] == '1' ? null : text(params['ocr']);
    return SearchState(
      q: _cut([params['q'] ?? '', speech ?? '', ocrWords ?? ''].join(' ').replaceAll(RegExp(r'\s+'), ' ').trim(), 500),
      type: MediaTab.byId(params['type']) ?? MediaTab.all,
      dur: dur != null && (durationBuckets.any((b) => b.id == dur) || (_rangeValue.hasMatch(dur) && dur != '-'))
          ? dur
          : null,
      size: size != null && sizeRange(size) != null && RegExp(r'^\d{0,16}-\d{0,16}$').hasMatch(size) ? size : null,
      res: resolutions.any((r) => r.id == params['res']) ? params['res'] : null,
      fps: fps != null && RegExp(r'^\d{1,3}(\.\d{1,3})?$').hasMatch(fps) ? fps : null,
      aspect: aspect != null && RegExp(r'^\d{1,2}:\d{1,2}$').hasMatch(aspect) ? aspect : null,
      ach: positive(params['ach']),
      minw: positive(params['minw']),
      created: date(params['created']),
      updated: date(params['updated']),
      by: text(params['by'], 100),
      tag: text(params['tag']),
      marker: text(params['marker']),
      name: text(params['name']),
      desc: text(params['desc']),
      format: text(params['format'], 40),
      has: {...(params['has'] ?? '').split(',').where(hasValues.contains)}.toList(),
      meta: meta,
      rating: const [1, 2, 3, 4, 5].where((n) => '$n' == params['rating']).firstOrNull,
      label: ColorLabel.tryParse(params['label']),
      bin: positive(params['bin']),
      sort: SortKey.byId(params['sort']) ?? SortKey.relevance,
      view: ViewMode.values.where((v) => v.name == params['view']).firstOrNull,
      visual: params['vs'] == '1',
      faces: faceIds.isEmpty ? null : [faceIds.first],
      ocr: (params['ocr'] ?? '').isNotEmpty,
      transcript: params['tr'] == '1' || speech != null,
    );
  }

  @override
  bool operator ==(Object other) => other is SearchState && other.serialize() == serialize();

  @override
  int get hashCode => serialize().hashCode;

  @override
  String toString() => 'SearchState(${serialize()})';
}

String _cut(String s, int max) => s.length > max ? s.substring(0, max) : s;

/// Features of the server that are switched on (face recognition, text in the picture, speech
/// to text).
typedef SearchLabs = ({bool faces, bool ocr, bool speech});

const labsOff = (faces: false, ocr: false, speech: false);

// ---------------------------------------------------------------------------------- ranges

/// A duration filter in seconds.
({double? min, double? max})? durationRange(String? dur) {
  if (dur == null || dur.isEmpty) return null;
  final bucket = durationBuckets.where((b) => b.id == dur).firstOrNull;
  if (bucket != null) return (min: bucket.min, max: bucket.max);
  final m = RegExp(r'^(\d+(?:\.\d+)?)?-(\d+(?:\.\d+)?)?$').firstMatch(dur);
  if (m == null || (m.group(1) == null && m.group(2) == null)) return null;
  return (min: double.tryParse(m.group(1) ?? ''), max: double.tryParse(m.group(2) ?? ''));
}

/// A size filter ("min-max" in bytes) as numbers.
({int? min, int? max})? sizeRange(String? size) {
  if (size == null || size.isEmpty) return null;
  final m = RegExp(r'^(\d+)?-(\d+)?$').firstMatch(size);
  if (m == null || (m.group(1) == null && m.group(2) == null)) return null;
  return (min: int.tryParse(m.group(1) ?? ''), max: int.tryParse(m.group(2) ?? ''));
}

/// 10, "gb" → bytes (decimal units, as storage is sold); null for an unknown unit.
int? sizeBytes(num amount, String unit) {
  final u = unit.trim().toLowerCase();
  final power = const ['b', 'k', 'm', 'g', 't', 'p'].indexOf(u.isEmpty ? '' : u[0]);
  if (power < 0 || !amount.isFinite || amount < 0) return null;
  var scale = 1;
  for (var i = 0; i < power; i++) {
    scale *= 1000;
  }
  return (amount * scale).round();
}

/// Joins a new bound into a size range: "bigger than 10 GB" then "smaller than 1 TB" is one
/// range. A bound that contradicts the other side replaces it.
String mergeSize(String? current, ({int? min, int? max}) bound) {
  final now = sizeRange(current);
  var min = bound.min ?? now?.min;
  var max = bound.max ?? now?.max;
  if (min != null && max != null && min > max) {
    if (bound.min != null && bound.max == null) {
      max = null;
    } else if (bound.max != null && bound.min == null) {
      min = null;
    } else {
      (min, max) = (max, min);
    }
  }
  return '${min ?? ''}-${max ?? ''}';
}

/// Joins a new bound into a duration: "longer than 10 minutes" then "shorter than 1 hour" is
/// one range. A whole range replaces.
String mergeDuration(String? current, String value) {
  final bound = durationRange(value);
  final now = durationRange(current);
  if (bound == null || now == null || (bound.min != null && bound.max != null)) return value;
  var min = bound.min ?? now.min;
  var max = bound.max ?? now.max;
  if (min != null && max != null && min > max) {
    if (bound.min != null) {
      max = null;
    } else {
      min = null;
    }
  }
  return '${min == null ? '' : _num(min)}-${max == null ? '' : _num(max)}';
}

String ymd(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// A date filter as inclusive local calendar days.
({String? from, String? to})? dateRange(String? value, [DateTime? now]) {
  if (value == null || value.isEmpty) return null;
  final today = now ?? DateTime.now();
  final preset = datePresets.where((p) => p.id == value).firstOrNull;
  if (preset != null) {
    return (from: ymd(DateTime(today.year, today.month, today.day - preset.days)), to: ymd(today));
  }
  final m = RegExp(r'^(\d{4}-\d{2}-\d{2})?\.\.(\d{4}-\d{2}-\d{2})?$').firstMatch(value);
  if (m != null && (m.group(1) != null || m.group(2) != null)) return (from: m.group(1), to: m.group(2));
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return (from: value, to: value);
  return null;
}

// ------------------------------------------------------------------------------------ chips

/// One active filter, shown as a removable pill in the search box.
class FilterChipData {
  const FilterChipData(this.id, this.label, this.value, this.remove);
  final String id;
  final String label;
  final String value;
  final SearchState Function(SearchState) remove;
}

String _num(double n) => n == n.roundToDouble() ? '${n.toInt()}' : '$n';

String _secondsLabel(AppLocalizations l, double s) => s >= 3600 && s % 3600 == 0
    ? l.searchHours(_num(s / 3600))
    : s >= 60 && s % 60 == 0
    ? l.searchMinutes(_num(s / 60))
    : l.searchSeconds(_num(s));

String durationLabel(AppLocalizations l, String dur) {
  final bucket = durationBuckets.where((b) => b.id == dur).firstOrNull;
  if (bucket != null) return bucket.label(l);
  final r = durationRange(dur);
  if (r == null) return dur;
  if (r.min != null && r.max != null) return '${_secondsLabel(l, r.min!)} – ${_secondsLabel(l, r.max!)}';
  if (r.min != null) return l.searchOverDuration(_secondsLabel(l, r.min!));
  return l.searchUnderDuration(_secondsLabel(l, r.max!));
}

/// 10 GB, 1.5 TB: decimal units, as storage is sold.
String bytesLabel(num n) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  var v = n.toDouble();
  var i = 0;
  while (v >= 1000 && i < units.length - 1) {
    v /= 1000;
    i++;
  }
  final shown = double.parse(v.toStringAsFixed(v < 10 && i > 0 ? 1 : 0));
  return '${_num(shown)} ${units[i]}';
}

String sizeLabel(AppLocalizations l, String size) {
  final r = sizeRange(size);
  if (r == null) return size;
  if (r.min != null && r.max != null) return '${bytesLabel(r.min!)} – ${bytesLabel(r.max!)}';
  if (r.min != null) return l.searchOverDuration(bytesLabel(r.min!));
  return l.searchUnderDuration(bytesLabel(r.max!));
}

String dateLabel(AppLocalizations l, String value) {
  final preset = datePresets.where((p) => p.id == value).firstOrNull;
  if (preset != null) return preset.label(l).toLowerCase();
  final parts = value.split('..');
  final from = parts.first, to = parts.length > 1 ? parts[1] : '';
  if (from.isNotEmpty && to.isNotEmpty) return from == to ? from : '$from → $to';
  return from.isNotEmpty ? l.searchFromDate(from) : l.searchUntilDate(to);
}

/// The value of a rating filter: "★★★★★", "★★★ or more".
String ratingLabel(AppLocalizations l, int rating) =>
    rating == 5 ? '★★★★★' : l.searchRatingOrMore('★' * rating);

/// A colour label's name ("Red").
String colorLabelName(AppLocalizations l, ColorLabel label) => switch (label) {
  ColorLabel.red => l.labelRed,
  ColorLabel.orange => l.labelOrange,
  ColorLabel.yellow => l.labelYellow,
  ColorLabel.green => l.labelGreen,
  ColorLabel.blue => l.labelBlue,
  ColorLabel.purple => l.labelPurple,
  ColorLabel.grey => l.labelGrey,
};

/// Chips for every active filter except the media type (the tabs show that).
List<FilterChipData> activeChips(
  AppLocalizations l,
  SearchState s, {
  Map<String, String> metaNames = const {},
  String? folderName,
  Map<int, String> personNames = const {},
}) {
  final chips = <FilterChipData>[];
  void add(String id, String label, String value, SearchState Function(SearchState) remove) =>
      chips.add(FilterChipData(id, label, value, remove));
  if (s.bin != null) add('bin', l.searchChipInFolder, folderName ?? '#${s.bin}', (x) => x.copyWith(bin: null));
  if (s.dur != null) add('dur', l.filterDuration, durationLabel(l, s.dur!), (x) => x.copyWith(dur: null));
  if (s.size != null) add('size', l.infoSize, sizeLabel(l, s.size!), (x) => x.copyWith(size: null));
  if (s.res != null) {
    add(
      'res',
      l.filterResolution,
      resolutions.where((r) => r.id == s.res).firstOrNull?.label ?? s.res!,
      (x) => x.copyWith(res: null),
    );
  }
  if (s.minw != null) add('minw', l.searchChipWidth, '≥ ${s.minw} px', (x) => x.copyWith(minw: null));
  if (s.fps != null) add('fps', l.searchFrameRate, '${s.fps} fps', (x) => x.copyWith(fps: null));
  if (s.aspect != null) add('aspect', l.searchChipAspect, s.aspect!, (x) => x.copyWith(aspect: null));
  if (s.ach != null) add('ach', l.searchChipAudio, '≥ ${s.ach} ch', (x) => x.copyWith(ach: null));
  if (s.created != null) {
    add('created', l.searchChipCreated, dateLabel(l, s.created!), (x) => x.copyWith(created: null));
  }
  if (s.updated != null) {
    add('updated', l.searchChipUpdated, dateLabel(l, s.updated!), (x) => x.copyWith(updated: null));
  }
  if (s.by != null) add('by', l.searchCreatedBy, s.by!, (x) => x.copyWith(by: null));
  if (s.name != null) add('name', l.searchChipName, s.name!, (x) => x.copyWith(name: null));
  if (s.desc != null) add('desc', l.filterDescription, s.desc!, (x) => x.copyWith(desc: null));
  if (s.tag != null) add('tag', l.filterTag, s.tag!, (x) => x.copyWith(tag: null));
  if (s.marker != null) add('marker', l.searchChipMarker, s.marker!, (x) => x.copyWith(marker: null));
  if (s.format != null) add('format', l.searchChipFormat, s.format!, (x) => x.copyWith(format: null));
  if (s.face case final face?) {
    add('face:$face', l.searchChipPerson, personNames[face] ?? l.searchUnknownPerson, (x) => x.copyWith(faces: null));
  }
  if (s.rating case final rating?) {
    add('rating', l.searchChipRating, ratingLabel(l, rating), (x) => x.copyWith(rating: null));
  }
  if (s.label case final label?) {
    add('label', l.searchChipLabel, colorLabelName(l, label), (x) => x.copyWith(label: null));
  }
  for (final flag in s.has) {
    final negated = flag.startsWith('no-');
    final id = negated ? flag.substring(3) : flag;
    if (!hasFlags.contains(id)) continue;
    add(
      'has:$flag',
      l.searchChipState,
      hasFlagLabel(l, id, negated: negated),
      (x) => x.copyWith(has: [...x.has]..remove(flag)),
    );
  }
  for (final MapEntry(key: id, :value) in s.meta.entries) {
    add('m.$id', metaNames[id] ?? l.searchMetadata, value, (x) => x.copyWith(meta: {...x.meta}..remove(id)));
  }
  return chips;
}

/// One line for recent and saved lists: "“flood” · Video · Duration Over 1 hour"; empty for
/// a search of everything.
String summarizeSearch(AppLocalizations l, SearchState s, {Map<String, String> metaNames = const {}}) {
  final parts = <String>[
    if (s.q.trim().isNotEmpty) '“${s.q.trim()}”',
    if (s.type != MediaTab.all) s.type.label(l),
    for (final chip in activeChips(l, s, metaNames: metaNames))
      chip.id.startsWith('has:') ? chip.value : '${chip.label} ${chip.value}',
  ];
  return parts.isEmpty ? l.searchEverything : parts.join(' · ');
}

// ----------------------------------------------------------------------------------- tokens

/// Typed filters in the search box, for keyboard users who know what they want:
///   flood type:video dur:>2m size:>1gb res:uhd created:7d tag:"breaking news" has:proxy no:qc
class TokenHelp {
  const TokenHelp(this.key, this.example, this.hint);
  final String key;
  final String example;
  final String hint;
}

const tokenHelp = [
  TokenHelp('type', 'type:video', 'video, image, audio, document, graphics, caption'),
  TokenHelp('dur', 'dur:>2m', 'duration: >30s, <10m, 30s-2m'),
  TokenHelp('size', 'size:>10gb', 'file size: >10gb, <500mb, 1gb-10gb'),
  TokenHelp('res', 'res:uhd', 'sd, hd, fhd, uhd'),
  TokenHelp('fps', 'fps:25', 'frame rate'),
  TokenHelp('aspect', 'aspect:16:9', 'aspect ratio'),
  TokenHelp('created', 'created:7d', 'today, 7d, 30d, 90d, 365d or 2026-10-01..2026-10-31'),
  TokenHelp('updated', 'updated:30d', 'last change date'),
  TokenHelp('tag', 'tag:"breaking news"', 'tag text'),
  TokenHelp('marker', 'marker:goal', 'marker or trim point name'),
  TokenHelp('name', 'name:interview', 'asset name'),
  TokenHelp('desc', 'desc:aerial', 'description'),
  TokenHelp('by', 'by:alex', 'created by user'),
  TokenHelp('format', 'format:mxf', 'container / file format'),
  TokenHelp('has', 'has:proxy', 'proxy, thumbnail, qc, completed'),
  TokenHelp('no', 'no:qc', 'negated has:'),
  TokenHelp('label', 'label:red', 'colour label: red, orange, yellow, green, blue, purple, grey'),
  TokenHelp('ontext', 'ontext:"breaking news"', 'text in the picture (includes OCR text)'),
  TokenHelp('said', 'said:"welcome back"', 'words spoken in the clip (includes the transcript)'),
];

const _typeAliases = {
  'video': MediaTab.video,
  'videos': MediaTab.video,
  'clip': MediaTab.video,
  'clips': MediaTab.video,
  'image': MediaTab.image,
  'images': MediaTab.image,
  'photo': MediaTab.image,
  'photos': MediaTab.image,
  'picture': MediaTab.image,
  'still': MediaTab.image,
  'audio': MediaTab.audio,
  'sound': MediaTab.audio,
  'music': MediaTab.audio,
  'document': MediaTab.document,
  'documents': MediaTab.document,
  'doc': MediaTab.document,
  'docs': MediaTab.document,
  'graphics': MediaTab.graphics,
  'cg': MediaTab.graphics,
  'graphic': MediaTab.graphics,
  'caption': MediaTab.caption,
  'captions': MediaTab.caption,
  'cc': MediaTab.caption,
  'subtitle': MediaTab.caption,
  'subtitles': MediaTab.caption,
};

/// "90", "90s", "2m", "1h", "1:30", "1h30m" → seconds.
double? parseDurationValue(String value) {
  final v = value.trim().toLowerCase();
  if (v.isEmpty) return null;
  if (RegExp(r'^\d+(\.\d+)?$').hasMatch(v)) return double.parse(v);
  final clock = RegExp(r'^(?:(\d+):)?(\d{1,2}):(\d{2})$').firstMatch(v);
  if (clock != null) {
    return int.parse(clock.group(1) ?? '0') * 3600 + int.parse(clock.group(2)!) * 60 + double.parse(clock.group(3)!);
  }
  final units = RegExp(r'^(?:(\d+(?:\.\d+)?)h)?(?:(\d+(?:\.\d+)?)m(?:in)?)?(?:(\d+(?:\.\d+)?)s)?$').firstMatch(v);
  if (units != null && (units.group(1) != null || units.group(2) != null || units.group(3) != null)) {
    double n(int i) => double.tryParse(units.group(i) ?? '') ?? 0;
    return n(1) * 3600 + n(2) * 60 + n(3);
  }
  return null;
}

/// "dur:>2m", "dur:<30s", "dur:30s-2m", "dur:2m-10m" (a bucket id) → the `dur` value.
String? parseDurationFilter(String value) {
  final v = value.trim().toLowerCase();
  if (durationBuckets.any((b) => b.id == v)) return v;
  final gt = RegExp(r'^>=?(.+)$').firstMatch(v);
  if (gt != null) {
    final s = parseDurationValue(gt.group(1)!);
    return s == null ? null : '${_num(s)}-';
  }
  final lt = RegExp(r'^<=?(.+)$').firstMatch(v);
  if (lt != null) {
    final s = parseDurationValue(lt.group(1)!);
    return s == null ? null : '-${_num(s)}';
  }
  final range = RegExp(r'^(.+?)-(.+)$').firstMatch(v);
  if (range != null) {
    final a = parseDurationValue(range.group(1)!);
    final b = parseDurationValue(range.group(2)!);
    return a == null || b == null || b < a ? null : '${_num(a)}-${_num(b)}';
  }
  return null;
}

/// "10gb", "500 mb", "1.5tb", "2048" (bytes) → bytes.
int? parseSizeValue(String value) {
  final m = RegExp(r'^(\d+(?:[.,]\d+)?)\s*([kmgtp]?b?|bytes?)$', caseSensitive: false).firstMatch(value.trim());
  if (m == null) return null;
  final unit = m.group(2)!;
  return sizeBytes(double.parse(m.group(1)!.replaceFirst(',', '.')), unit.isEmpty ? 'b' : unit);
}

/// "size:>10gb", "size:<1tb", "size:1gb-10gb" → the `size` value ("min-max" in bytes).
String? parseSizeFilter(String value) {
  final v = value.trim().toLowerCase();
  final gt = RegExp(r'^>=?(.+)$').firstMatch(v);
  if (gt != null) {
    final b = parseSizeValue(gt.group(1)!);
    return b == null ? null : '$b-';
  }
  final lt = RegExp(r'^<=?(.+)$').firstMatch(v);
  if (lt != null) {
    final b = parseSizeValue(lt.group(1)!);
    return b == null ? null : '-$b';
  }
  final range = RegExp(r'^(.+?)-(.+)$').firstMatch(v);
  if (range != null) {
    final a = parseSizeValue(range.group(1)!);
    final b = parseSizeValue(range.group(2)!);
    return a == null || b == null || b < a ? null : '$a-$b';
  }
  return null;
}

String? _parseDateFilter(String value) {
  final v = value.trim().toLowerCase();
  if (datePresets.any((p) => p.id == v)) return v;
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) return '$v..$v';
  if (RegExp(r'^(\d{4}-\d{2}-\d{2})?\.\.(\d{4}-\d{2}-\d{2})?$').hasMatch(v) && v != '..') return v;
  return null;
}

final _token = RegExp(r'(?:^|\s)([a-z]+):(?:"([^"]*)"|(\S+))', caseSensitive: false);

/// Applies search-box input to [base]: recognised `key:value` filters override the ones
/// already set (`has:`/`no:` flags are added), the rest is the free text. The words of
/// `ontext:` and `said:` join the text, with "Include text in picture" / "Include transcript"
/// on.
SearchState applyTokens(SearchState base, String input) {
  var s = base;
  final flags = [...base.has];
  final consumed = <(int, int)>[];
  final words = <String>[];
  for (final m in _token.allMatches(input)) {
    final key = m.group(1)!.toLowerCase();
    final value = (m.group(2) ?? m.group(3) ?? '').trim();
    if (value.isEmpty) continue;
    var ok = true;
    switch (key) {
      case 'type':
        final tab = _typeAliases[value.toLowerCase()];
        if (tab != null) {
          s = s.copyWith(type: tab);
        } else {
          ok = false;
        }
      case 'dur':
        final dur = parseDurationFilter(value);
        if (dur != null) {
          s = s.copyWith(dur: dur);
        } else {
          ok = false;
        }
      case 'size':
        final size = parseSizeFilter(value);
        if (size != null) {
          s = s.copyWith(size: size);
        } else {
          ok = false;
        }
      case 'res':
        final v = value
            .toLowerCase()
            .replaceFirst(RegExp(r'^4k$'), 'uhd')
            .replaceFirst(RegExp(r'^1080p?$'), 'fhd')
            .replaceFirst(RegExp(r'^720p?$'), 'hd');
        if (resolutions.any((r) => r.id == v)) {
          s = s.copyWith(res: v);
        } else {
          ok = false;
        }
      case 'fps':
        if (RegExp(r'^\d{1,3}(\.\d{1,3})?$').hasMatch(value)) {
          s = s.copyWith(fps: value);
        } else {
          ok = false;
        }
      case 'aspect':
        if (aspects.contains(value) || RegExp(r'^\d{1,2}:\d{1,2}$').hasMatch(value)) {
          s = s.copyWith(aspect: value);
        } else {
          ok = false;
        }
      case 'ach':
        if (RegExp(r'^\d{1,2}$').hasMatch(value)) {
          s = s.copyWith(ach: int.parse(value));
        } else {
          ok = false;
        }
      case 'created' || 'updated':
        final d = _parseDateFilter(value);
        if (d == null) {
          ok = false;
        } else {
          s = key == 'created' ? s.copyWith(created: d) : s.copyWith(updated: d);
        }
      case 'by':
        s = s.copyWith(by: value);
      case 'tag':
        s = s.copyWith(tag: value);
      case 'marker':
        s = s.copyWith(marker: value);
      case 'name':
        s = s.copyWith(name: value);
      case 'desc':
        s = s.copyWith(desc: value);
      case 'format':
        s = s.copyWith(format: value);
      case 'label':
        final colour = ColorLabel.tryParse(value.toLowerCase().replaceFirst('gray', 'grey'));
        if (colour != null) {
          s = s.copyWith(label: colour);
        } else {
          ok = false;
        }
      case 'ontext':
        // Words on screen: the text is searched with "Include text in picture" on.
        s = s.copyWith(ocr: true);
        words.add(value);
      case 'said':
        // Spoken words: the text is searched with "Include transcript" on.
        s = s.copyWith(transcript: true);
        words.add(value);
      case 'has' || 'no':
        final flag = value.toLowerCase().replaceFirst(RegExp(r'^qc-passed$'), 'qc');
        if (hasFlags.contains(flag)) {
          final full = key == 'no' ? 'no-$flag' : flag;
          // A flag and its negation cannot both apply.
          flags.remove(full.startsWith('no-') ? full.substring(3) : 'no-$full');
          if (!flags.contains(full)) flags.add(full);
        } else {
          ok = false;
        }
      default:
        ok = false;
    }
    if (ok) {
      final start = m.start + (m.group(0)!.startsWith(RegExp(r'\s')) ? 1 : 0);
      consumed.add((start, m.end));
    }
  }
  final text = StringBuffer();
  var at = 0;
  for (final (start, end) in consumed) {
    text.write(input.substring(at, start));
    at = end;
  }
  text.write(input.substring(at));
  return s.copyWith(
    q: [text.toString(), ...words].join(' ').replaceAll(RegExp(r'\s+'), ' ').trim(),
    has: flags,
  );
}

/// Completions for the token typed at the end of [input]; `ontext:` and `said:` only where
/// the server reads text in the picture / speech ([labs]).
List<({String insert, String label, String hint})> tokenSuggestions(String input, {SearchLabs labs = labsOff}) {
  final last = RegExp(r'(?:^|\s)([a-z]*)(?::(\S*))?$', caseSensitive: false).firstMatch(input);
  if (last == null) return const [];
  final key = last.group(1)!.toLowerCase();
  final value = last.group(2);
  if (value == null) {
    if (key.isEmpty) return const [];
    return [
      for (final t in tokenHelp)
        if (t.key.startsWith(key) &&
            t.key != key &&
            (t.key != 'ontext' || labs.ocr) &&
            (t.key != 'said' || labs.speech))
          (insert: '${t.key}:', label: t.example, hint: t.hint),
    ];
  }
  final v = value.toLowerCase();
  final values = <String, List<String>>{
    'type': [for (final t in MediaTab.values.skip(1)) t.id],
    'res': [for (final r in resolutions) r.id],
    'dur': const ['<30s', '30s-2m', '2m-10m', '>10m', '>1h'],
    'size': const ['<100mb', '100mb-1gb', '1gb-10gb', '>10gb'],
    'created': [for (final p in datePresets) p.id],
    'updated': [for (final p in datePresets) p.id],
    'has': hasFlags,
    'no': hasFlags,
    'aspect': aspects,
    'label': [for (final l in ColorLabel.values) l.name],
  };
  return [
    for (final x in values[key] ?? const <String>[])
      if (x.startsWith(v) && x != v) (insert: '$key:$x ', label: '$key:$x', hint: ''),
  ];
}

// ------------------------------------------------------------------------------ the request

/// How a search is sent to the API:
///  - free text alone: the broad text search (`Asset/search`), names, metadata, tags,
///    markers; with "Include transcript" / "Include text in picture" also what is said and
///    written on screen ([TextPlan.transcript], [TextPlan.ocr]);
///  - visual: the text as a scene description for the vector search (`Asset/vectorSearch`);
///  - a person: the clips they appear in ([FacePlan], `Asset/faceSearch`), on its own;
///  - any filter: the structured search (`Asset/getAssetList3`), where the text matches
///    names: every word (or "quoted phrase") and the Name filter must each be in the name; the
///    API takes one, the rest ([StructuredPlan.nameTerms]) are matched on what it returns;
///  - Graphics, or "rated N or more": several structured searches merged ([UnionPlan]);
///  - a colour label: [LabelledPlan] (see [withLabel]).
///
/// [FacePlan] is a [StructuredPlan] and [LabelledPlan] a [NoPlan], so a runner that does not
/// know them yet still compiles: match them before their parents.
sealed class SearchPlan {
  const SearchPlan();
}

class NoPlan extends SearchPlan {
  const NoPlan();
}

class TextPlan extends SearchPlan {
  const TextPlan(this.text, {this.transcript = false, this.ocr = false});
  final String text;

  /// Also match what is said in clips (speech to text).
  final bool transcript;

  /// Also match text read in the picture (OCR).
  final bool ocr;
}

class VectorPlan extends SearchPlan {
  const VectorPlan(this.text);
  final String text;
}

class StructuredPlan extends SearchPlan {
  const StructuredPlan(this.body, {this.parentBin, this.nameTerms = const []});
  final Map<String, Object?> body;
  final int? parentBin;

  /// Name terms the server cannot also match: kept only where `nameHasTerms` (see [nameMatch]).
  final List<String> nameTerms;
}

class UnionPlan extends SearchPlan {
  const UnionPlan(this.bodies, {this.parentBin, this.ratings, this.nameTerms = const []});
  final List<Map<String, Object?>> bodies;
  final int? parentBin;

  /// The star rating each body matches (rating searches), so results can show it.
  final List<int>? ratings;
  final List<String> nameTerms;
}

/// The clips a person appears in (`Asset/faceSearch`); other filters do not apply. Its body
/// is the person as the structured search's proposed `faces` field, for runners without a
/// face search.
class FacePlan extends StructuredPlan {
  FacePlan(this.personId)
    : super({
        'faces': [personId],
      });
  final int personId;
}

/// Assets with a colour label. Labels are kept on this device, so the search starts from their
/// IDs: alone (or with a media type, [type]) the assets are loaded by ID; beside words or other
/// filters the search runs as usual ([within]) and only its labelled results are kept. A
/// [NoPlan] for runners that do not know it (nothing is shown rather than unlabelled assets).
class LabelledPlan extends NoPlan {
  const LabelledPlan(this.ids, {this.type, this.within});
  final List<int> ids;
  final MediaTab? type;
  final SearchPlan? within;
}

/// "Graphics" covers CG items, Vizrt VGX / VMY scenes and graphics files ingested as files.
const graphicsVariants = <Map<String, Object?>>[
  {'type': 'CG_Item'},
  {'type': 'VGX'},
  {'type': 'VMY'},
  {'format': 'vmy'},
];

const _hasFields = {
  'proxy': ('has_proxy', 'doesnt_has_proxy'),
  'thumbnail': ('has_thumbnail', 'doesnt_has_thumbnail'),
  'qc': ('has_qc', 'doesnt_has_qc'),
  'completed': ('complated', 'not_complated'),
};

/// How many labelled assets one label search loads at most.
const labelSearchLimit = 500;

/// Numbers go as strings, as the API's filter contract (and the web) has them.
String _numberText(num n) => n == n.roundToDouble() ? '${n.toInt()}' : _trim3(n.toDouble());

String _trim3(double n) {
  var s = n.toStringAsFixed(3);
  while (s.contains('.') && (s.endsWith('0') || s.endsWith('.'))) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

final _quoteMarks = RegExp('["“”]');
final _nameTerm = RegExp('["“”]([^"“”]*)["“”]?|([^\\s"“”]+)');

/// What an asset name must contain: the Name filter as typed, and each word or "quoted
/// phrase" of the search text. Quote marks are search syntax, never part of a name.
/// Duplicates (ignoring case) and terms another term already contains are dropped.
List<String> nameTerms(SearchState s) {
  final terms = <String>[];
  final name = s.name?.replaceAll(_quoteMarks, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (name != null && name.isNotEmpty) terms.add(name);
  for (final m in _nameTerm.allMatches(s.q)) {
    final term = (m.group(1) ?? m.group(2) ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (term.isNotEmpty) terms.add(term);
  }
  final lower = [for (final t in terms) t.toLowerCase()];
  return [
    for (final (i, t) in terms.indexed)
      if (!lower.indexed.any((o) => o.$1 != i && (o.$2 == lower[i] ? o.$1 < i : o.$2.contains(lower[i])))) t,
  ];
}

/// The name sent to the server (the longest term, which narrows the most) and the terms
/// matched on the names it returns.
({String? name, List<String> rest}) nameMatch(SearchState s) {
  final terms = nameTerms(s);
  if (terms.isEmpty) return (name: null, rest: const []);
  final name = terms.reduce((a, b) => b.length > a.length ? b : a);
  return (name: name, rest: [for (final t in terms) if (t != name) t]);
}

/// Whether an asset name contains every term (ignoring case).
bool nameHasTerms(String assetName, List<String> terms) {
  final lower = assetName.toLowerCase();
  return terms.every((t) => lower.contains(t.toLowerCase()));
}

/// The body of `Asset/getAssetList3` for [s]; [metaTypes] are the metadata fields' types.
Map<String, Object?> structuredBody(SearchState s, {Map<String, int?> metaTypes = const {}, DateTime? now}) {
  final body = <String, Object?>{};
  if (nameMatch(s).name case final name?) body['asset_name'] = name;
  if (s.desc != null) body['description'] = s.desc;
  if (s.tag != null) body['tag'] = s.tag;
  if (s.marker != null) body['trimpoint'] = s.marker;
  if (s.by != null) body['created_by'] = s.by;
  if (s.format != null) body['format'] = s.format;
  if (s.aspect != null) body['aspect'] = s.aspect;
  if (s.type.apiType case final type?) body['type'] = type;

  final dur = durationRange(s.dur);
  if (dur?.min case final min?) body['duration_min'] = _numberText(min);
  if (dur?.max case final max?) body['duration_max'] = _numberText(max);

  // Proposed fields (the web's FEATURE-API-REQUESTS.md §6): a server without them ignores
  // them, see [sizeCheck].
  final size = sizeRange(s.size);
  if (size?.min case final min?) body['file_size_min'] = _numberText(min);
  if (size?.max case final max?) body['file_size_max'] = _numberText(max);

  final res = resolutions.where((r) => r.id == s.res).firstOrNull;
  if (res?.minHeight case final h?) body['height_min'] = _numberText(h);
  if (res?.maxHeight case final h?) body['height_max'] = _numberText(h);
  if (s.minw case final w?) body['width_min'] = _numberText(w);

  if (s.fps case final rate?) {
    // Rates such as 29.97 are stored with varying precision: a narrow window around them.
    final fps = double.parse(rate);
    body['fps_min'] = _numberText(fps - 0.01 < 0 ? 0 : fps - 0.01);
    body['fps_max'] = _numberText(fps + 0.01);
  }
  if (s.ach case final ach?) body['audio_channels_min'] = _numberText(ach);

  final created = dateRange(s.created, now);
  if (created?.from case final from?) body['create_date_min'] = '${from}T00:00';
  if (created?.to case final to?) body['create_date_max'] = '${to}T23:59:59';
  final updated = dateRange(s.updated, now);
  if (updated?.from case final from?) body['update_date_min'] = '${from}T00:00';
  if (updated?.to case final to?) body['update_date_max'] = '${to}T23:59:59';

  for (final flag in s.has) {
    final negated = flag.startsWith('no-');
    final id = negated ? flag.substring(3) : flag;
    // Bookmarks are one nullable flag: true, false, or left out.
    if (id == 'bookmarked') body['is_favorite'] = !negated;
    final field = _hasFields[id];
    if (field != null) body[negated ? field.$2 : field.$1] = true;
  }

  if (s.meta.isNotEmpty) {
    body['userdefined_filter_list'] = [
      for (final MapEntry(key: id, :value) in s.meta.entries)
        () {
          final metatype = metaTypes[id];
          // List values match as text; numeric fields as numbers.
          final number = num.tryParse(value.trim());
          final numeric = metatype != 6 && value.trim().isNotEmpty && number != null;
          return {
            'id_metadata_group_relation': int.parse(id),
            'metatype': metatype,
            'value1': numeric ? number : value,
          };
        }(),
    ];
  }
  return body;
}

/// The file-size filter of a request, as a check on its results: a server that does not know
/// the fields returns every size, so results are checked here too (harmless where the server
/// applied it). Null when the request has no size filter.
bool Function(int? fileSize)? sizeCheck(Map<String, Object?> body) {
  int? bound(Object? v) => v == null ? null : num.tryParse('$v')?.toInt();
  final min = bound(body['file_size_min']);
  final max = bound(body['file_size_max']);
  if (min == null && max == null) return null;
  return (size) => (min == null || (size ?? 0) >= min) && (max == null || (size ?? 0) <= max);
}

/// The project's star-rating field, so "★ 3 or more" can be searched (see
/// `shared/ui/results/rating.dart`).
typedef RatingFilterField = ({int relation, int metatype});

/// "Rated N or more": the metadata filter matches one value, so each rating from N to 5 is its
/// own search and the results are merged.
({List<Map<String, Object?>> bodies, List<int> ratings}) _withRating(
  List<Map<String, Object?>> bodies,
  int min,
  RatingFilterField field,
) {
  final values = [for (final n in const [5, 4, 3, 2, 1]) if (n >= min) n];
  return (
    bodies: [
      for (final body in bodies)
        for (final n in values)
          {
            ...body,
            'userdefined_filter_list': [
              ...?(body['userdefined_filter_list'] as List?),
              {'id_metadata_group_relation': field.relation, 'metatype': field.metatype, 'value1': n},
            ],
          },
    ],
    ratings: [for (final _ in bodies) ...values],
  );
}

/// How [search] is sent. [labs]: the server features that are on; [rating]: the project's
/// Rating field (a rating filter is left out without it).
SearchPlan planSearch(
  SearchState search, {
  Map<String, int?> metaTypes = const {},
  DateTime? now,
  SearchLabs labs = labsOff,
  RatingFilterField? rating,
}) {
  final s = search.withLabs(labs);
  final plan = _planFor(s, metaTypes, now, rating);
  final rest = plan is FacePlan || (plan is! StructuredPlan && plan is! UnionPlan) ? const <String>[] : nameMatch(s).rest;
  if (rest.isEmpty) return plan;
  return switch (plan) {
    UnionPlan(:final bodies, :final parentBin, :final ratings) =>
      UnionPlan(bodies, parentBin: parentBin, ratings: ratings, nameTerms: rest),
    StructuredPlan(:final body, :final parentBin) => StructuredPlan(body, parentBin: parentBin, nameTerms: rest),
    _ => plan,
  };
}

/// The plan of a search with a colour label: [plan] is the search without it, [ids] the
/// assets carrying the label (at most [labelSearchLimit]). Without a label, [plan] itself.
SearchPlan withLabel(SearchState s, SearchPlan plan, List<int> ids) {
  if (s.label == null) return plan;
  final capped = ids.take(labelSearchLimit).toList();
  final alone = s.q.trim().isEmpty && !s.copyWith(type: MediaTab.all).hasFilters;
  return alone || capped.isEmpty
      ? LabelledPlan(capped, type: s.type == MediaTab.all ? null : s.type)
      : LabelledPlan(capped, within: plan);
}

SearchPlan _planFor(SearchState s, Map<String, int?> metaTypes, DateTime? now, RatingFilterField? rating) {
  final text = s.q.trim();
  if (s.face case final face?) return FacePlan(face);
  // Filters do not apply to a visual search (the page hides them while it is on).
  if (s.visual) return text.isEmpty ? const NoPlan() : VectorPlan(text);
  if (s.type == MediaTab.graphics) {
    final base = structuredBody(s.copyWith(type: MediaTab.all), metaTypes: metaTypes, now: now);
    // A format chosen narrows every variant, so the "format: vmy" one is then redundant.
    final bodies = [
      for (final v in graphicsVariants)
        if (!(v.containsKey('format') && base.containsKey('format'))) {...base, ...v},
    ];
    if (s.rating != null && rating != null) {
      final r = _withRating(bodies, s.rating!, rating);
      return UnionPlan(r.bodies, ratings: r.ratings, parentBin: s.bin);
    }
    return UnionPlan(bodies, parentBin: s.bin);
  }
  if (s.rating != null && rating != null) {
    final r = _withRating([structuredBody(s, metaTypes: metaTypes, now: now)], s.rating!, rating);
    return UnionPlan(r.bodies, ratings: r.ratings, parentBin: s.bin);
  }
  // Nothing typed and no filter: everything, newest first from the server.
  if (!s.hasFilters) {
    return text.isEmpty ? const StructuredPlan({}) : TextPlan(text, transcript: s.transcript, ocr: s.ocr);
  }
  return StructuredPlan(structuredBody(s, metaTypes: metaTypes, now: now), parentBin: s.bin);
}
