import 'dart:io';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import 'cloud_account.dart';

/// How the cloud library is searched: by words (names, descriptions, tags, metadata), by
/// what the pictures show (the server's visual index), or by filters.
enum CloudSearchMode { text, visual, advanced }

class CloudSearchState {
  const CloudSearchState({
    this.mode = CloudSearchMode.text,
    this.query = '',
    this.filters = const {},
    this.results = const [],
    this.moments = const {},
    this.total = 0,
    this.page = 0,
    this.loading = false,
    this.loadingMore = false,
    this.status,
    this.error,
  });

  final CloudSearchMode mode;
  final String query;

  /// Advanced filters by the server's names (asset_name, type, create_date_min …).
  final Map<String, String> filters;
  final List<CloudAsset> results;

  /// Visual search: the matching moments of each file (start, end in seconds).
  final Map<int, List<(double, double)>> moments;
  final int total;
  final int page;
  final bool loading;
  final bool loadingMore;

  /// Visual search runs as a job: "Pending" while the server works on it.
  final String? status;
  final String? error;

  bool get active => query.trim().isNotEmpty || (mode == CloudSearchMode.advanced && filters.isNotEmpty);
  bool get hasMore => mode != CloudSearchMode.visual && results.length < total;

  CloudSearchState copyWith({
    CloudSearchMode? mode,
    String? query,
    Map<String, String>? filters,
    List<CloudAsset>? results,
    Map<int, List<(double, double)>>? moments,
    int? total,
    int? page,
    bool? loading,
    bool? loadingMore,
    String? Function()? status,
    String? Function()? error,
  }) => CloudSearchState(
    mode: mode ?? this.mode,
    query: query ?? this.query,
    filters: filters ?? this.filters,
    results: results ?? this.results,
    moments: moments ?? this.moments,
    total: total ?? this.total,
    page: page ?? this.page,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    status: status != null ? status() : this.status,
    error: error != null ? error() : this.error,
  );
}

final cloudSearchProvider = NotifierProvider<CloudSearch, CloudSearchState>(CloudSearch.new);

/// The cloud library's search, as the web app runs it: `Asset/search` for words,
/// `Asset/vectorSearch` (a job, followed until done) for pictures, `Asset/getAssetList3` for
/// filters. A newer search makes an older one's answer be ignored.
class CloudSearch extends Notifier<CloudSearchState> {
  var _generation = 0;

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  CloudSearchState build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    return const CloudSearchState();
  }

  void clear() {
    _generation++;
    state = CloudSearchState(mode: state.mode == CloudSearchMode.advanced ? CloudSearchMode.text : state.mode);
  }

  void setMode(CloudSearchMode mode) {
    if (mode == state.mode) return;
    state = state.copyWith(mode: mode, results: const [], moments: const {}, total: 0, error: () => null);
    if (state.active) unawaited(_run());
  }

  /// The picture or clip searched with ("find by media"), while one is.
  File? _media;

  /// Files that look like [file] (an image or a short clip), as the web's find by media.
  Future<void> searchByMedia(File file) async {
    _media = file;
    state = state.copyWith(mode: CloudSearchMode.visual, query: file.uri.pathSegments.last);
    await _run();
  }

  Future<void> search(String query, {CloudSearchMode? mode}) async {
    _media = null;
    state = state.copyWith(
      query: query,
      mode: mode ?? (state.mode == CloudSearchMode.advanced ? CloudSearchMode.text : state.mode),
    );
    await _run();
  }

  /// The words searched: the text, or (with filters) the name filter they became.
  String get words => state.mode == CloudSearchMode.advanced ? state.filters['asset_name'] ?? '' : state.query;

  /// The filters chosen besides the words.
  Map<String, String> get chosenFilters =>
      state.mode == CloudSearchMode.advanced ? ({...state.filters}..remove('asset_name')) : const {};

  /// Words and filters together, as the web searches: without filters the words search
  /// everything (names, tags, descriptions, what is seen); with filters, they are matched
  /// against names. [text] or [filters] left out keep their current value.
  Future<void> run({String? text, Map<String, String>? filters}) {
    final w = (text ?? words).trim();
    final f = {...(filters ?? chosenFilters)}..remove('asset_name');
    if (f.isEmpty) {
      if (w.isEmpty) {
        clear();
        return Future.value();
      }
      return search(w, mode: state.mode == CloudSearchMode.visual ? CloudSearchMode.visual : CloudSearchMode.text);
    }
    return filter({...f, if (w.isNotEmpty) 'asset_name': w});
  }

  /// Searches with [filters] (empty: back to browsing).
  Future<void> filter(Map<String, String> filters) async {
    state = state.copyWith(mode: CloudSearchMode.advanced, filters: filters, query: '');
    await _run();
  }

  Future<void> _run() async {
    final generation = ++_generation;
    if (!state.active) {
      state = state.copyWith(results: const [], moments: const {}, total: 0, loading: false, error: () => null);
      return;
    }
    state = state.copyWith(loading: true, page: 0, error: () => null, status: () => null);
    try {
      switch (state.mode) {
        case CloudSearchMode.text:
          final (items, total) = await _api.searchText(state.query);
          if (generation != _generation || !ref.mounted) return;
          state = state.copyWith(results: items, total: total, moments: const {}, loading: false);
        case CloudSearchMode.visual:
          void status(String s) {
            if (generation == _generation && ref.mounted) state = state.copyWith(status: () => s);
          }

          final media = _media;
          final hits = media != null
              ? await _api.searchVisualByMedia(media, onStatus: status)
              : await _api.searchVisual(state.query, onStatus: status);
          if (generation != _generation || !ref.mounted) return;
          state = state.copyWith(
            results: [for (final h in hits) h.asset],
            moments: {for (final h in hits) h.asset.id: h.segments},
            total: hits.length,
            loading: false,
            status: () => null,
          );
        case CloudSearchMode.advanced:
          final (items, total) = await _api.searchAdvanced(state.filters);
          if (generation != _generation || !ref.mounted) return;
          state = state.copyWith(results: items, total: total, moments: const {}, loading: false);
      }
    } on CloudException catch (e) {
      if (generation == _generation && ref.mounted) {
        state = state.copyWith(loading: false, status: () => null, error: () => e.message);
      }
    }
  }

  /// The next page (words and filters).
  Future<void> loadMore() async {
    if (!state.hasMore || state.loading || state.loadingMore) return;
    final generation = _generation;
    final page = state.page + 1;
    state = state.copyWith(loadingMore: true);
    try {
      final (items, total) = state.mode == CloudSearchMode.text
          ? await _api.searchText(state.query, page: page)
          : await _api.searchAdvanced(state.filters, page: page);
      if (generation != _generation || !ref.mounted) return;
      final known = {for (final a in state.results) a.id};
      state = state.copyWith(
        results: [...state.results, ...items.where((a) => !known.contains(a.id))],
        total: total,
        page: page,
        loadingMore: false,
      );
    } on CloudException catch (e) {
      if (generation == _generation && ref.mounted) state = state.copyWith(loadingMore: false, error: () => e.message);
    }
  }
}
