import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../data/db/item_store.dart';
import '../../library/library_controller.dart';
import '../cloud_account.dart';
import '../cloud_favorites.dart';

/// A named search (its query string, as the web's saved searches).
class SavedSearch {
  const SavedSearch({required this.id, required this.name, required this.query, required this.createdAt});

  factory SavedSearch.fromJson(JsonMap j) => SavedSearch(
    id: '${j['id']}',
    name: '${j['name'] ?? ''}',
    query: '${j['query'] ?? ''}',
    createdAt: '${j['createdAt'] ?? ''}',
  );

  final String id;
  final String name;
  final String query;
  final String createdAt;

  JsonMap toJson() => {'id': id, 'name': name, 'query': query, 'createdAt': createdAt};
}

/// An asset opened lately, with when.
class RecentAsset {
  const RecentAsset(this.asset, this.openedAt);
  final CloudAsset asset;
  final DateTime openedAt;
}

class SearchLibraryState {
  const SearchLibraryState({this.saved = const [], this.recent = const [], this.recentAssets = const []});
  final List<SavedSearch> saved;

  /// Query strings of the last searches, newest first.
  final List<String> recent;
  final List<RecentAsset> recentAssets;

  SearchLibraryState copyWith({List<SavedSearch>? saved, List<String>? recent, List<RecentAsset>? recentAssets}) =>
      SearchLibraryState(
        saved: saved ?? this.saved,
        recent: recent ?? this.recent,
        recentAssets: recentAssets ?? this.recentAssets,
      );
}

final searchLibraryProvider = NotifierProvider<SearchLibrary, SearchLibraryState>(SearchLibrary.new);

/// Saved searches, recent searches and recently opened assets of the signed-in project, kept
/// on this device (as the web keeps them with the project's preferences).
class SearchLibrary extends Notifier<SearchLibraryState> {
  static const maxRecent = 12;
  static const maxRecentAssets = 16;

  ItemStore get _store => ref.read(libraryProvider).store;

  String? get _scope {
    final project = ref.read(cloudAccountProvider).project;
    return project == null ? null : '${ref.read(cloudClientProvider).server}#${project.id}';
  }

  @override
  SearchLibraryState build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    final scope = _scope;
    if (scope == null) return const SearchLibraryState();
    List<Object?> list(String key) => asJsonList(_store.readPref('$key@$scope'));
    return SearchLibraryState(
      saved: [for (final s in list('search.saved')) SavedSearch.fromJson(asJsonMap(s))],
      recent: [for (final q in list('search.recent')) '$q'],
      recentAssets: [
        for (final a in list('assets.recent'))
          RecentAsset(
            CloudAsset.fromJson(asJsonMap(asJsonMap(a)['asset'])),
            DateTime.tryParse('${asJsonMap(a)['openedAt']}') ?? DateTime.now(),
          ),
      ],
    );
  }

  void _write(String key, Object value) {
    final scope = _scope;
    if (scope != null) _store.writePref('$key@$scope', value);
  }

  SavedSearch save(String name, String query) {
    final entry = SavedSearch(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Untitled search' : name.trim(),
      query: query,
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    final saved = [entry, ...state.saved.where((s) => s.query != query)];
    _write('search.saved', [for (final s in saved) s.toJson()]);
    state = state.copyWith(saved: saved);
    return entry;
  }

  void rename(String id, String name) {
    final saved = [
      for (final s in state.saved)
        s.id == id && name.trim().isNotEmpty
            ? SavedSearch(id: s.id, name: name.trim(), query: s.query, createdAt: s.createdAt)
            : s,
    ];
    _write('search.saved', [for (final s in saved) s.toJson()]);
    state = state.copyWith(saved: saved);
  }

  void remove(String id) {
    final saved = state.saved.where((s) => s.id != id).toList();
    _write('search.saved', [for (final s in saved) s.toJson()]);
    state = state.copyWith(saved: saved);
  }

  /// Remembers a search (its request key) as the newest recent one.
  void remember(String query) {
    if (query.isEmpty) return;
    final recent = [query, ...state.recent.where((q) => q != query)].take(maxRecent).toList();
    _write('search.recent', recent);
    state = state.copyWith(recent: recent);
  }

  void forget(String query) {
    final recent = state.recent.where((q) => q != query).toList();
    _write('search.recent', recent);
    state = state.copyWith(recent: recent);
  }

  void clearRecent() {
    _write('search.recent', const <String>[]);
    state = state.copyWith(recent: const []);
  }

  /// [asset] was opened now.
  void opened(CloudAsset asset) {
    final now = DateTime.now();
    final list = [
      RecentAsset(asset, now),
      ...state.recentAssets.where((a) => a.asset.id != asset.id),
    ].take(maxRecentAssets).toList();
    _write('assets.recent', [
      for (final a in list) {'asset': CloudFavorites.snapshot(a.asset), 'openedAt': a.openedAt.toIso8601String()},
    ]);
    state = state.copyWith(recentAssets: list);
  }

  void clearRecentAssets() {
    _write('assets.recent', const <Object>[]);
    state = state.copyWith(recentAssets: const []);
  }
}
