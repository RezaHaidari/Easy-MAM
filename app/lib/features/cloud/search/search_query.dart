import '../../../l10n/app_localizations.dart';

/// The cloud search a user is looking at, as the web keeps it in its URL (`lib/search/state.ts`,
/// `url.ts`, `chips.ts`, `tokens.ts`, `query.ts`): saved and recent searches are its query
/// string, so they read the same in both apps.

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

/// Media state flags; "no-proxy" negates one.
const hasFlags = ['proxy', 'thumbnail', 'qc', 'completed'];

String hasFlagLabel(AppLocalizations l, String flag, {bool negated = false}) => switch ((flag, negated)) {
  ('proxy', false) => l.searchHasProxy,
  ('proxy', true) => l.searchNoProxy,
  ('thumbnail', false) => l.searchHasThumbnail,
  ('thumbnail', true) => l.searchNoThumbnail,
  ('qc', false) => l.searchQcPassed,
  ('qc', true) => l.searchQcNotPassed,
  ('completed', false) => l.searchCompleted,
  _ => l.searchNotCompleted,
};

// ------------------------------------------------------------------------------------ state

const _keep = Object();

class SearchState {
  const SearchState({
    this.q = '',
    this.type = MediaTab.all,
    this.dur,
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
    this.meta = const {},
    this.bin,
    this.sort = SortKey.relevance,
    this.view,
    this.visual = false,
    this.faces,
    this.ocr,
    this.speech,
  });

  static const empty = SearchState();

  /// Free text.
  final String q;
  final MediaTab type;

  /// A duration bucket id or a custom "min-max" range in seconds (either side optional).
  final String? dur;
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

  /// User-defined metadata filters: id_metadata_group_relation → value.
  final Map<String, String> meta;

  /// Restricted to a folder (and its sub-folders).
  final int? bin;
  final SortKey sort;
  final ViewMode? view;

  /// The text describes a scene, matched against the pictures (vector search).
  final bool visual;

  /// People on screen (preview feature): every one of them must appear.
  final List<int>? faces;

  /// Text in the picture (preview feature).
  final String? ocr;

  /// Words spoken in the clip (preview feature).
  final String? speech;

  ViewMode get effectiveView => view ?? defaultView(type);

  SearchState copyWith({
    String? q,
    MediaTab? type,
    Object? dur = _keep,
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
    Map<String, String>? meta,
    Object? bin = _keep,
    SortKey? sort,
    Object? view = _keep,
    bool? visual,
    Object? faces = _keep,
    Object? ocr = _keep,
    Object? speech = _keep,
  }) {
    T? pick<T>(Object? v, T? old) => identical(v, _keep) ? old : v as T?;
    return SearchState(
      q: q ?? this.q,
      type: type ?? this.type,
      dur: pick(dur, this.dur),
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
      meta: meta ?? this.meta,
      bin: pick(bin, this.bin),
      sort: sort ?? this.sort,
      view: pick(view, this.view),
      visual: visual ?? this.visual,
      faces: pick(faces, this.faces),
      ocr: pick(ocr, this.ocr),
      speech: pick(speech, this.speech),
    );
  }

  /// True when anything other than free text, sort and view narrows the search.
  bool get hasFilters =>
      type != MediaTab.all ||
      [dur, res, fps, aspect, created, updated, by, tag, marker, name, desc, format].any((v) => v != null) ||
      ach != null ||
      minw != null ||
      has.isNotEmpty ||
      meta.isNotEmpty ||
      (faces?.isNotEmpty ?? false) ||
      ocr != null ||
      speech != null ||
      bin != null;

  bool get isEmpty => q.trim().isEmpty && !hasFilters;

  /// The search as the server is asked for it: filters of preview features that are off are
  /// left out (a saved search with them still works as an ordinary one).
  SearchState withLabs(SearchLabs labs) {
    if ((labs.faces || (faces?.isEmpty ?? true)) && (labs.ocr || ocr == null) && (labs.speech || speech == null)) {
      return this;
    }
    return copyWith(faces: labs.faces ? faces : null, ocr: labs.ocr ? ocr : null, speech: labs.speech ? speech : null);
  }

  /// Every filter cleared; the text, media type, sort and view stay.
  SearchState clearFilters() => SearchState(q: q, type: type, sort: sort, view: view);

  // -------------------------------------------------------------------------------- the URL

  /// The canonical query string (stable key order, defaults left out), as the web's URL.
  String serialize() {
    final p = <(String, String)>[];
    void set(String key, Object? value) {
      if (value != null && '$value' != '') p.add((key, '$value'));
    }

    set('q', q.trim());
    if (type != MediaTab.all) set('type', type.id);
    set('dur', dur);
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
    set('bin', bin);
    if (sort != SortKey.relevance) set('sort', sort.id);
    set('view', view?.name);
    if (visual) set('vs', 1);
    if (faces?.isNotEmpty ?? false) set('face', ([...faces!]..sort()).join(','));
    set('ocr', ocr);
    set('speech', speech);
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
      final n = int.tryParse(v ?? '');
      return n != null && n > 0 ? n : null;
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
    final fps = params['fps'];
    final aspect = params['aspect'];
    final hasValues = {
      for (final f in hasFlags) ...[f, 'no-$f'],
    };
    final faceIds = {
      for (final x in (params['face'] ?? '').split(','))
        if (int.tryParse(x) case final n? when n > 0) n,
    }.toList()..sort();
    return SearchState(
      q: _cut(params['q'] ?? '', 500),
      type: MediaTab.byId(params['type']) ?? MediaTab.all,
      dur: dur != null && (durationBuckets.any((b) => b.id == dur) || (_rangeValue.hasMatch(dur) && dur != '-'))
          ? dur
          : null,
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
      bin: positive(params['bin']),
      sort: SortKey.byId(params['sort']) ?? SortKey.relevance,
      view: ViewMode.values.where((v) => v.name == params['view']).firstOrNull,
      visual: params['vs'] == '1',
      faces: faceIds.isEmpty ? null : faceIds.take(20).toList(),
      ocr: text(params['ocr']),
      speech: text(params['speech']),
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

/// Preview features switched on (face recognition, picture text, speech).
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

/// One active filter, shown as a removable chip under the media tabs.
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

String dateLabel(AppLocalizations l, String value) {
  final preset = datePresets.where((p) => p.id == value).firstOrNull;
  if (preset != null) return preset.label(l).toLowerCase();
  final parts = value.split('..');
  final from = parts.first, to = parts.length > 1 ? parts[1] : '';
  if (from.isNotEmpty && to.isNotEmpty) return from == to ? from : '$from → $to';
  return from.isNotEmpty ? l.searchFromDate(from) : l.searchUntilDate(to);
}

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
  for (final id in s.faces ?? const <int>[]) {
    add('face:$id', l.searchChipPerson, personNames[id] ?? l.searchUnknownPerson, (x) {
      final rest = [...?x.faces]..remove(id);
      return x.copyWith(faces: rest.isEmpty ? null : rest);
    });
  }
  if (s.ocr != null) add('ocr', l.searchTextInPicture, '“${s.ocr}”', (x) => x.copyWith(ocr: null));
  if (s.speech != null) add('speech', l.searchSpokenWords, '“${s.speech}”', (x) => x.copyWith(speech: null));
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
///   flood type:video dur:>2m res:uhd created:7d tag:"breaking news" has:proxy no:qc
class TokenHelp {
  const TokenHelp(this.key, this.example, this.hint);
  final String key;
  final String example;
  final String hint;
}

const tokenHelp = [
  TokenHelp('type', 'type:video', 'video, image, audio, document, graphics, caption'),
  TokenHelp('dur', 'dur:>2m', 'duration: >30s, <10m, 30s-2m'),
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
  TokenHelp('ontext', 'ontext:"breaking news"', 'text in the picture (preview feature)'),
  TokenHelp('said', 'said:"welcome back"', 'words spoken in the clip (preview feature)'),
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

String? _parseDateFilter(String value) {
  final v = value.trim().toLowerCase();
  if (datePresets.any((p) => p.id == v)) return v;
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) return '$v..$v';
  if (RegExp(r'^(\d{4}-\d{2}-\d{2})?\.\.(\d{4}-\d{2}-\d{2})?$').hasMatch(v) && v != '..') return v;
  return null;
}

final _token = RegExp(r'(?:^|\s)([a-z]+):(?:"([^"]*)"|(\S+))', caseSensitive: false);

/// Applies search-box input to [base]: recognised `key:value` filters override the ones
/// already set (`has:`/`no:` flags are added), the rest is the free text.
SearchState applyTokens(SearchState base, String input) {
  var s = base;
  final flags = [...base.has];
  final consumed = <(int, int)>[];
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
      case 'ontext':
        s = s.copyWith(ocr: value);
      case 'said':
        s = s.copyWith(speech: value);
      case 'has' || 'no':
        final flag = value.toLowerCase().replaceFirst(RegExp(r'^qc-passed$'), 'qc');
        if (hasFlags.contains(flag)) {
          final full = key == 'no' ? 'no-$flag' : flag;
          // A flag and its negation cannot both apply.
          flags
            ..remove(full.startsWith('no-') ? full.substring(3) : 'no-$full')
            ..remove(full)
            ..add(full);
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
  return s.copyWith(q: text.toString().replaceAll(RegExp(r'\s+'), ' ').trim(), has: flags);
}

/// Completions for the token typed at the end of [input].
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
    'created': [for (final p in datePresets) p.id],
    'updated': [for (final p in datePresets) p.id],
    'has': hasFlags,
    'no': hasFlags,
    'aspect': aspects,
  };
  return [
    for (final x in values[key] ?? const <String>[])
      if (x.startsWith(v) && x != v) (insert: '$key:$x ', label: '$key:$x', hint: ''),
  ];
}

// ------------------------------------------------------------------------------ the request

/// How a search is sent to the API:
///  - free text alone: the broad text search (`Asset/search`), names, metadata, tags, markers;
///  - visual: the text as a scene description for the vector search (`Asset/vectorSearch`);
///  - any filter: the structured search (`Asset/getAssetList3`), where the text matches names;
///  - Graphics: several structured searches merged (the API takes one type at a time).
sealed class SearchPlan {
  const SearchPlan();
}

class NoPlan extends SearchPlan {
  const NoPlan();
}

class TextPlan extends SearchPlan {
  const TextPlan(this.text);
  final String text;
}

class VectorPlan extends SearchPlan {
  const VectorPlan(this.text);
  final String text;
}

class StructuredPlan extends SearchPlan {
  const StructuredPlan(this.body, {this.parentBin});
  final Map<String, Object?> body;
  final int? parentBin;
}

class UnionPlan extends SearchPlan {
  const UnionPlan(this.bodies, {this.parentBin});
  final List<Map<String, Object?>> bodies;
  final int? parentBin;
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

/// Numbers go as strings, as the API's filter contract (and the web) has them.
String _numberText(num n) => n == n.roundToDouble() ? '${n.toInt()}' : _trim3(n.toDouble());

String _trim3(double n) {
  var s = n.toStringAsFixed(3);
  while (s.contains('.') && (s.endsWith('0') || s.endsWith('.'))) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

/// The body of `Asset/getAssetList3` for [s]; [metaTypes] are the metadata fields' types.
Map<String, Object?> structuredBody(SearchState s, {Map<String, int?> metaTypes = const {}, DateTime? now}) {
  final body = <String, Object?>{};
  final name = [?s.name, if (s.q.trim().isNotEmpty) s.q.trim()].join(' ');
  if (name.isNotEmpty) body['asset_name'] = name;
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
    final field = _hasFields[negated ? flag.substring(3) : flag];
    if (field != null) body[negated ? field.$2 : field.$1] = true;
  }

  // Preview features: proposed API fields (the web's VISION-API.md, SPEECH-API.md).
  if (s.faces?.isNotEmpty ?? false) body['faces'] = s.faces;
  if (s.ocr != null) body['ocr_text'] = s.ocr;
  if (s.speech != null) body['speech_text'] = s.speech;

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

SearchPlan planSearch(
  SearchState search, {
  Map<String, int?> metaTypes = const {},
  DateTime? now,
  SearchLabs labs = labsOff,
}) {
  final s = search.withLabs(labs);
  final text = s.q.trim();
  // Filters do not apply to a visual search (the page hides them while it is on).
  if (s.visual) return text.isEmpty ? const NoPlan() : VectorPlan(text);
  if (s.type == MediaTab.graphics) {
    final base = structuredBody(
      s.copyWith(type: MediaTab.all),
      metaTypes: metaTypes,
      now: now,
    );
    // A format chosen narrows every variant, so the "format: vmy" one is then redundant.
    return UnionPlan([
      for (final v in graphicsVariants)
        if (!(v.containsKey('format') && base.containsKey('format'))) {...base, ...v},
    ], parentBin: s.bin);
  }
  // Nothing typed and no filter: everything, newest first from the server.
  if (!s.hasFilters) return text.isEmpty ? const StructuredPlan({}) : TextPlan(text);
  return StructuredPlan(
    structuredBody(s, metaTypes: metaTypes, now: now),
    parentBin: s.bin,
  );
}
