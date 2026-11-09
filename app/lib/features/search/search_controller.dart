import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/db/text_index.dart';
import '../../domain/services/analysis_engine.dart';
import '../library/library_controller.dart';
import '../settings/settings_controller.dart';
import 'search_ranking.dart';
import 'search_tokens.dart';
import '../../data/db/item_store.dart' show LibraryQuery;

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
  Timer? _typing;
  var _generation = 0;

  @override
  LibrarySearchState build() {
    ref.onDispose(() {
      _job?.cancel();
      _typing?.cancel();
    });
    return const LibrarySearchState();
  }

  /// While typing: the text matches follow each keystroke (they take milliseconds); the
  /// visual ones come once typing pauses.
  void type(String query) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 120), () => unawaited(search(query, typing: true)));
  }

  /// Searches the library. Words are found in the analyses' text index at once (never
  /// waiting for the engine, however busy it is); moments that look like the query are
  /// added from the engine's frame embeddings when it has them.
  Future<void> search(String query, {SearchScope? scope, bool typing = false}) async {
    _typing?.cancel();
    final raw = query.trim();
    final parsed = ParsedQuery.parse(raw);
    _filters = parsed;
    final text = parsed.text;
    final chosen = scope ?? state.scope;
    final effective = parsed.scope ?? chosen;
    final generation = ++_generation;
    _job?.cancel();
    _job = null;
    if (raw.isEmpty) {
      state = state.copyWith(
        query: '',
        hits: const [],
        searched: false,
        running: false,
        scope: chosen,
        error: () => null,
      );
      return;
    }
    state = state.copyWith(query: raw, scope: chosen, running: true, error: () => null);
    final store = ref.read(libraryProvider).store;
    if (text.isEmpty) {
      // Only filters (type:image res:4k …): the items that pass them.
      _publishItems(parsed);
      return;
    }
    final index = store.text;
    final wantsText = effective != SearchScope.visual;
    final wantsVisual = effective == SearchScope.everything || effective == SearchScope.visual;

    var textHits = const <TextHit>[];
    if (wantsText && index.available) {
      try {
        // (The query as typed: a last word still being typed matches as a prefix.)
        textHits = await TextIndex.searchFile(
          store.file,
          typing ? _typed(query, parsed) : text,
          kinds: effective.kinds,
        );
      } on Object catch (e) {
        debugPrint('text search: $e');
      }
      if (!_current(generation)) return;
      _publish(textHits, const [], running: wantsVisual);
      if (!wantsVisual) return;
      if (typing) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (!_current(generation)) return;
      }
    }

    final job = ref
        .read(analysisEngineProvider)
        .search(
          SearchRequest(
            query: text,
            all: true,
            // Without a text index (no FTS5 in this SQLite) the engine matches the text too.
            lexical: wantsText && !index.available,
            kinds: index.available ? null : effective.kinds,
            visual: wantsVisual,
          ),
        );
    _job = job;
    try {
      final result = await job.result;
      if (!_current(generation) || _job != job) return;
      _publish(textHits, result.hits, running: false);
    } on EmaiException catch (e) {
      if (!_current(generation) || _job != job) return;
      state = state.copyWith(
        running: false,
        searched: true,
        // The text matches stand when the visual part fails.
        error: () => e.isCancelled || textHits.isNotEmpty ? null : e.message,
      );
    }
  }

  bool _current(int generation) => ref.mounted && generation == _generation;

  /// The filters of the last search, applied to every moment found.
  ParsedQuery _filters = const ParsedQuery();

  /// The text of [query] as typed (a last word still being typed matches as a prefix).
  static String _typed(String query, ParsedQuery parsed) =>
      query.trimRight().length < query.length || parsed.filters.isNotEmpty || parsed.scope != null
      ? parsed.text
      : query;

  /// Filters only: every library item that passes them, newest first (at most 2000).
  void _publishItems(ParsedQuery parsed) {
    final store = ref.read(libraryProvider).store;
    final hits = <SearchHit>[];
    for (final id in store.ids(const LibraryQuery(), limit: 20000)) {
      final item = store.get(id);
      if (item == null || !parsed.accepts(item, isFavorite: store.isFavorite)) continue;
      hits.add(
        SearchHit(
          video: item.path,
          key: item.contentKey ?? '',
          isImage: item.isImage,
          start: 0,
          end: item.durationSec,
          score: 1,
          lexical: 0,
          visual: 0,
          title: item.name,
          sources: const [],
          matches: const [],
        ),
      );
      if (hits.length >= 2000) break;
    }
    state = state.copyWith(hits: hits, running: false, searched: true);
  }

  /// Shows the moments found so far, each on the newest library item with its content.
  void _publish(List<TextHit> text, List<SearchHit> visual, {required bool running}) {
    final store = ref.read(libraryProvider).store;
    final hits = <SearchHit>[];
    for (final m in rankMoments(text, visual)) {
      final item = store.byKey(m.key);
      if (item == null) continue; // no longer in the library
      if (!_filters.accepts(item, isFavorite: store.isFavorite)) continue;
      final sources = {for (final match in m.matches) match.kind}.toList();
      hits.add(
        SearchHit(
          video: item.path,
          key: m.key,
          isImage: item.isImage,
          start: m.start,
          end: m.end,
          score: (m.score * 1000).round() / 1000,
          lexical: m.lexical,
          visual: m.visual,
          title: m.matches.isEmpty ? '' : m.matches.first.text,
          sources: sources,
          matches: m.matches,
        ),
      );
    }
    state = state.copyWith(hits: hits, running: running, searched: true);
  }

  /// Remembers [query] among the recent searches (on Enter, not while typing).
  void remember(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    unawaited(
      ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(recentSearches: [q, ...s.recentSearches.where((r) => r != q)].take(12).toList())),
    );
  }

  /// Saves [query] (or forgets it when [save] is false).
  void setSaved(String query, {required bool save}) {
    final q = query.trim();
    if (q.isEmpty) return;
    unawaited(
      ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(savedSearches: [if (save) q, ...s.savedSearches.where((r) => r != q)])),
    );
  }

  void clearRecent() =>
      unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(recentSearches: const [])));

  void setScope(SearchScope scope) {
    if (state.query.isEmpty) {
      state = state.copyWith(scope: scope);
    } else {
      unawaited(search(state.query, scope: scope));
    }
  }
}
