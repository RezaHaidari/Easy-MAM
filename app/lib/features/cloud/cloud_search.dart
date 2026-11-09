import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_manage.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_api_search.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../settings/settings_controller.dart';
import 'cloud_account.dart';
import 'search/search_library.dart';
import 'search/search_query.dart';

export 'search/search_query.dart';

/// How the current search is answered: words over everything, pictures, or filters.
enum CloudSearchMode { text, visual, advanced }

class CloudSearchState {
  const CloudSearchState({
    this.search = SearchState.empty,
    this.plan = const NoPlan(),
    this.results = const [],
    this.moments = const {},
    this.total = 0,
    this.page = 0,
    this.more,
    this.loading = false,
    this.loadingMore = false,
    this.status,
    this.error,
  });

  /// What is searched (as the web keeps it in its URL).
  final SearchState search;

  /// How it was sent to the server.
  final SearchPlan plan;

  /// What was found, in the server's order (sorting is applied by the page).
  final List<CloudAsset> results;

  /// Visual search: the matching moments of each file (start, end in seconds).
  final Map<int, List<(double, double)>> moments;
  final int total;
  final int page;

  /// Merged searches say themselves whether there is more (a merged page can be short).
  final bool? more;
  final bool loading;
  final bool loadingMore;

  /// Visual search runs as a job: "Pending" while the server works on it.
  final String? status;
  final String? error;

  /// The free text.
  String get query => search.q;

  CloudSearchMode get mode => search.visual
      ? CloudSearchMode.visual
      : plan is TextPlan
      ? CloudSearchMode.text
      : CloudSearchMode.advanced;

  /// Something is searched (not just everything listed).
  bool get active => !search.isEmpty;

  bool get hasMore => more ?? (plan is! VectorPlan && results.length < total && total > 0);

  CloudSearchState copyWith({
    SearchState? search,
    SearchPlan? plan,
    List<CloudAsset>? results,
    Map<int, List<(double, double)>>? moments,
    int? total,
    int? page,
    bool? Function()? more,
    bool? loading,
    bool? loadingMore,
    String? Function()? status,
    String? Function()? error,
  }) => CloudSearchState(
    search: search ?? this.search,
    plan: plan ?? this.plan,
    results: results ?? this.results,
    moments: moments ?? this.moments,
    total: total ?? this.total,
    page: page ?? this.page,
    more: more != null ? more() : this.more,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    status: status != null ? status() : this.status,
    error: error != null ? error() : this.error,
  );
}

/// The project's metadata schema, for filters and chips: fields by group (in schema order),
/// their types and names by `id_metadata_group_relation`.
class SearchSchema {
  const SearchSchema(this.pages);
  final List<MetadataPage> pages;

  Map<String, int?> get types => {
    for (final p in pages)
      for (final f in p.fields) '${f.relationId}': f.type,
  };

  Map<String, String> get names => {
    for (final p in pages)
      for (final f in p.fields) '${f.relationId}': f.name,
  };
}

final searchSchemaProvider = FutureProvider<SearchSchema>((ref) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  if (!ref.read(cloudAccountProvider).signedIn) return const SearchSchema([]);
  return SearchSchema(await ref.read(cloudApiProvider).metadataSchema());
});

/// Who can be picked under Created by; empty where listing users needs admin rights.
final searchUsersProvider = FutureProvider<List<ProjectUser>>((ref) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  try {
    return await ref.read(cloudApiProvider).projectUsers();
  } on CloudException {
    return const [];
  }
});

/// A folder's name, for the "In folder" chip.
final searchFolderNameProvider = FutureProvider.family<String?, int>((ref, bin) async {
  try {
    return (await ref.read(cloudApiProvider).binsById([bin])).where((b) => b.id == bin).firstOrNull?.name;
  } on CloudException {
    return null;
  }
});

/// People recognised on screen (a preview feature).
final searchPeopleProvider = FutureProvider<List<RecognisedPerson>>((ref) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  return ref.read(cloudApiProvider).people();
});

/// Preview features of the search (people on screen, text in the picture, spoken words): on
/// with the developer mode, as the web has them behind Settings → Preview features.
final searchLabsProvider = Provider<SearchLabs>((ref) {
  final on = ref.watch(settingsProvider.select((s) => s.developerMode));
  return (faces: on, ocr: on, speech: on);
});

/// How many assets a search finds (the start page's counts); null when unknown.
final searchCountProvider = FutureProvider.family<int?, String>((ref, query) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  if (!ref.read(cloudAccountProvider).signedIn) return null;
  final page = await runSearchPlan(ref.read(cloudApiProvider), planSearch(SearchState.parse(query)), 0, 10);
  return page?.total;
});

/// The newest assets of a type (or of all), for the start page's shelves.
final searchShelfProvider = FutureProvider.family<List<CloudAsset>, String?>((ref, type) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  if (!ref.read(cloudAccountProvider).signedIn) return const [];
  return (await ref.read(cloudApiProvider).searchStructured({'type': ?type}, limit: 24)).items;
});

/// Rows of results per request, as the web.
const searchPageSize = 60;

typedef PlanPage = ({List<CloudAsset> items, int total, bool? more, Map<int, List<(double, double)>> moments});

/// One page of [plan], whatever kind it is (null: nothing to ask).
Future<PlanPage?> runSearchPlan(
  CloudApi api,
  SearchPlan plan,
  int index,
  int limit, {
  void Function(String status)? onStatus,
}) async {
  switch (plan) {
    case NoPlan():
      return null;
    case TextPlan(:final text):
      final (items, total) = await api.searchText(text, page: index, pageSize: limit);
      return (items: items, total: total, more: null, moments: const <int, List<(double, double)>>{});
    case VectorPlan(:final text):
      final hits = await api.searchVisualPage(text, index: index, limit: limit, onStatus: onStatus);
      return (
        items: [for (final h in hits) h.asset],
        total: hits.length,
        more: false,
        moments: {for (final h in hits) h.asset.id: h.segments},
      );
    case StructuredPlan(:final body, :final parentBin):
      final page = await api.searchStructured(body, index: index, limit: limit, parentBin: parentBin);
      return (items: page.items, total: page.total, more: null, moments: const <int, List<(double, double)>>{});
    case UnionPlan(:final bodies, :final parentBin):
      final parts = await Future.wait([
        for (final b in bodies) api.searchStructured(b, index: index, limit: limit, parentBin: parentBin),
      ]);
      final seen = <int>{};
      final items = [
        for (final p in parts)
          for (final a in p.items)
            if (seen.add(a.id)) a,
      ]..sort((a, b) => (b.created ?? DateTime(0)).compareTo(a.created ?? DateTime(0)));
      return (
        items: items,
        total: parts.fold(0, (n, p) => n + p.total),
        more: parts.any((p) => p.items.length >= limit && (index + 1) * limit < p.total),
        moments: const <int, List<(double, double)>>{},
      );
  }
}

final cloudSearchProvider = NotifierProvider<CloudSearch, CloudSearchState>(CloudSearch.new);

/// The cloud library's search, as the web runs it (`useSearchResults`): words alone search
/// everything (`Asset/search`), a scene description the pictures (`Asset/vectorSearch`), any
/// filter the structured search (`Asset/getAssetList3`). A newer search makes an older one's
/// answer be ignored; sort and view changes are applied here, without asking again.
class CloudSearch extends Notifier<CloudSearchState> {
  var _generation = 0;
  final _back = <SearchState>[];
  final _forward = <SearchState>[];

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  CloudSearchState build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    return const CloudSearchState();
  }

  /// Searches [next]: remembered among the recent searches (when it searches something), with
  /// a step to go back to. Only a changed request asks the server again.
  Future<void> go(SearchState next, {bool replace = false}) async {
    final before = state.search;
    if (!next.isEmpty) ref.read(searchLibraryProvider.notifier).remember(next.requestKey);
    if (!replace && before != next) {
      _back.add(before);
      _forward.clear();
    }
    await _show(next, force: before.requestKey != next.requestKey || state.plan is NoPlan);
  }

  Future<void> _show(SearchState next, {required bool force}) {
    state = state.copyWith(search: next);
    return force ? _run() : Future.value();
  }

  /// The search before this one.
  bool get canGoBack => _back.isNotEmpty;
  Future<void> back() async {
    if (_back.isEmpty) return;
    final prev = _back.removeLast();
    _forward.add(state.search);
    await _show(prev, force: prev.requestKey != state.search.requestKey);
  }

  /// Changes part of the search.
  Future<void> update(SearchState Function(SearchState s) change, {bool replace = false}) =>
      go(change(state.search), replace: replace);

  /// The search box's words, typed filters included (`type:video dur:>2m`).
  String get words => state.search.q;

  /// What the search box searches on Enter: its words and typed filters on top of the
  /// current search ([visual]: a scene description).
  Future<void> run({String? text, bool? visual}) {
    final next = applyTokens(state.search, text ?? words);
    return go(next.copyWith(visual: visual ?? next.visual));
  }

  /// Back to nothing searched.
  void clear() => unawaited(go(SearchState.empty));

  /// Searches again (after an error, or new files).
  Future<void> refresh() => _run();

  Future<void> _run() async {
    final generation = ++_generation;
    final labs = ref.read(searchLabsProvider);
    Map<String, int?> types = const {};
    if (state.search.meta.isNotEmpty) {
      try {
        types = (await ref.read(searchSchemaProvider.future)).types;
      } on Object {
        // Without the schema, values are sent as typed.
      }
    }
    if (generation != _generation || !ref.mounted) return;
    final plan = planSearch(state.search, metaTypes: types, labs: labs);
    state = state.copyWith(
      plan: plan,
      loading: plan is! NoPlan,
      page: 0,
      results: const [],
      moments: const {},
      total: 0,
      more: () => null,
      error: () => null,
      status: () => null,
    );
    try {
      final page = await runSearchPlan(
        _api,
        plan,
        0,
        searchPageSize,
        onStatus: (s) {
          if (generation == _generation && ref.mounted) state = state.copyWith(status: () => s);
        },
      );
      if (generation != _generation || !ref.mounted) return;
      state = state.copyWith(
        results: page?.items ?? const [],
        total: page?.total ?? 0,
        moments: page?.moments ?? const {},
        more: () => page?.more,
        loading: false,
        status: () => null,
      );
    } on CloudException catch (e) {
      if (generation == _generation && ref.mounted) {
        state = state.copyWith(loading: false, status: () => null, error: () => e.message);
      }
    }
  }

  /// The next page.
  Future<void> loadMore() async {
    if (!state.hasMore || state.loading || state.loadingMore) return;
    final generation = _generation;
    final page = state.page + 1;
    state = state.copyWith(loadingMore: true);
    try {
      final next = await runSearchPlan(_api, state.plan, page, searchPageSize);
      if (generation != _generation || !ref.mounted || next == null) return;
      final known = {for (final a in state.results) a.id};
      state = state.copyWith(
        results: [...state.results, ...next.items.where((a) => !known.contains(a.id))],
        total: next.total,
        page: page,
        more: () => next.more,
        loadingMore: false,
      );
    } on CloudException catch (e) {
      if (generation == _generation && ref.mounted) state = state.copyWith(loadingMore: false, error: () => e.message);
    }
  }
}

/// [items] in [sort] order (the server's own for relevance), as the web's `sortAssets`.
List<CloudAsset> sortResults(List<CloudAsset> items, SortKey sort) {
  if (sort == SortKey.relevance) return items;
  int time(CloudAsset a) => a.created?.millisecondsSinceEpoch ?? 0;
  int name(CloudAsset a, CloudAsset b) => _natural(a.name, b.name);
  final compare = switch (sort) {
    SortKey.newest => (CloudAsset a, CloudAsset b) => time(b).compareTo(time(a)),
    SortKey.oldest => (CloudAsset a, CloudAsset b) => time(a).compareTo(time(b)),
    SortKey.name => name,
    SortKey.nameDesc => (CloudAsset a, CloudAsset b) => name(b, a),
    SortKey.longest => (CloudAsset a, CloudAsset b) => b.durationSec.compareTo(a.durationSec),
    SortKey.shortest => (CloudAsset a, CloudAsset b) => a.durationSec.compareTo(b.durationSec),
    _ => (CloudAsset a, CloudAsset b) => b.size.compareTo(a.size),
  };
  return [...items]..sort(compare);
}

/// Case-insensitive with numbers compared as numbers ("clip2" before "clip10").
int _natural(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final x = re.allMatches(a.toLowerCase()).toList(), y = re.allMatches(b.toLowerCase()).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final p = x[i].group(0)!, q = y[i].group(0)!;
    final n = int.tryParse(p), m = int.tryParse(q);
    final c = n != null && m != null ? n.compareTo(m) : p.compareTo(q);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}
