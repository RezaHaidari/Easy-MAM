import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/services/analysis_engine.dart';
import '../library/library_controller.dart';

/// Which evidence a library search may use.
enum SearchScope {
  everything(null),
  scenes(['scene']),
  speech(['speech']),
  tags(['tag']),
  safety(['safety']),
  visual(['visual']);

  const SearchScope(this.kinds);

  /// Annotation kinds; null = all kinds plus visual matching.
  final List<String>? kinds;
}

class LibrarySearchState {
  const LibrarySearchState({
    this.query = '',
    this.scope = SearchScope.everything,
    this.hits = const [],
    this.running = false,
    this.searched = false,
    this.error,
  });

  final String query;
  final SearchScope scope;
  final List<SearchHit> hits;
  final bool running;

  /// True once a search has completed (distinguishes "no results" from "not searched").
  final bool searched;
  final String? error;

  LibrarySearchState copyWith({
    String? query,
    SearchScope? scope,
    List<SearchHit>? hits,
    bool? running,
    bool? searched,
    String? Function()? error,
  }) => LibrarySearchState(
    query: query ?? this.query,
    scope: scope ?? this.scope,
    hits: hits ?? this.hits,
    running: running ?? this.running,
    searched: searched ?? this.searched,
    error: error != null ? error() : this.error,
  );
}

/// Kept alive so leaving and re-opening the page shows the last results.
final librarySearchProvider = NotifierProvider<LibrarySearchController, LibrarySearchState>(
  LibrarySearchController.new,
);

class LibrarySearchController extends Notifier<LibrarySearchState> {
  AnalysisJob<SearchResult>? _job;

  @override
  LibrarySearchState build() {
    ref.onDispose(() => _job?.cancel());
    return const LibrarySearchState();
  }

  Future<void> search(String query, {SearchScope? scope}) async {
    final text = query.trim();
    final chosen = scope ?? state.scope;
    if (text.isEmpty) {
      state = state.copyWith(query: '', hits: const [], searched: false, scope: chosen, error: () => null);
      return;
    }
    _job?.cancel();
    state = state.copyWith(query: text, scope: chosen, running: true, error: () => null);
    final library = ref.read(libraryProvider).videos;
    final videos = library.map((v) => v.path).toList();
    // With their keys the engine finds results without reading every file.
    final keys = {for (final v in library) v.path: ?v.contentKey};
    final job = ref
        .read(analysisEngineProvider)
        .search(
          SearchRequest(
            query: text,
            videos: videos,
            keys: keys,
            kinds: chosen.kinds,
            visual: chosen == SearchScope.everything || chosen == SearchScope.visual,
          ),
        );
    _job = job;
    try {
      final result = await job.result;
      if (!ref.mounted || _job != job) return;
      state = state.copyWith(hits: result.hits, running: false, searched: true);
    } on EmaiException catch (e) {
      if (!ref.mounted || _job != job) return;
      state = state.copyWith(
        running: false,
        searched: true,
        hits: const [],
        error: () => e.isCancelled ? null : e.message,
      );
    }
  }

  void setScope(SearchScope scope) {
    if (state.query.isEmpty) {
      state = state.copyWith(scope: scope);
    } else {
      unawaited(search(state.query, scope: scope));
    }
  }
}
