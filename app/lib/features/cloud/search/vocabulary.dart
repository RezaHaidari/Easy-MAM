import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../../data/cloud/cloud_api_manage.dart';
import '../../../data/cloud/cloud_api_search.dart';
import '../../../data/cloud/cloud_models.dart';
import '../cloud_search.dart';
import 'prompt_filters.dart';
import 'search_library.dart';
import 'suggest_values.dart';

/// What the search box may suggest (the web's `lib/search/vocabulary.ts`), from data already
/// loaded: results on screen and assets opened lately (their uploaders, formats and matched
/// tags), named people, users and the filters of recent searches. Nothing is fetched per
/// keystroke.
///
/// API: `ref.watch(promptVocabularyProvider(active))` → [Vocabulary] for
/// `valueSuggestions(…)` and `PromptContext(people: vocabulary.people)`. [active]: the box has
/// been used, so people and users are worth loading.
Vocabulary collectVocabulary({
  Iterable<CloudAsset> assets = const [],
  List<AskPerson> people = const [],
  List<ProjectUser> users = const [],
  List<String> searches = const [],
  List<String> tags = const [],
}) {
  final tagTable = <String, ({String value, int n})>{};
  final uploaders = <String, ({String value, int n})>{};
  final formats = <String, ({String value, int n})>{};
  for (final a in assets) {
    if (a.raw['type'] == 'Bin') continue;
    countValue(uploaders, asStringOrNull(a.raw['createdby']));
    countValue(formats, formatOf(a.extension));
    for (final t in asJsonList(a.raw['matchedTags'])) {
      countValue(tagTable, asStringOrNull(asJsonMap(t)['value']));
    }
  }
  for (final u in users) {
    countValue(uploaders, u.username);
  }
  for (final t in tags) {
    countValue(tagTable, t);
  }
  // Recent searches: the tags, uploaders and formats people filter by.
  for (final query in searches) {
    final s = SearchState.parse(query);
    countValue(tagTable, s.tag);
    countValue(uploaders, s.by);
    countValue(formats, formatOf(s.format));
  }
  return Vocabulary(
    tags: byUse(tagTable),
    people: [
      for (final p in people)
        if (p.name != null && p.name!.isNotEmpty) p,
    ],
    uploaders: byUse(uploaders),
    formats: byUse(formats),
  );
}

/// The search box's vocabulary; [active]: the box has been used, so people (where the server
/// recognises faces) and users are loaded.
final promptVocabularyProvider = Provider.family<Vocabulary, bool>((ref, active) {
  final results = ref.watch(cloudSearchProvider.select((s) => s.results));
  final library = ref.watch(searchLibraryProvider);
  final faces = ref.watch(searchLabsProvider).faces;
  final people = active && faces
      ? ref.watch(searchPeopleProvider).value ?? const <RecognisedPerson>[]
      : const <RecognisedPerson>[];
  final users = active ? ref.watch(searchUsersProvider).value ?? const <ProjectUser>[] : const <ProjectUser>[];
  return collectVocabulary(
    assets: [...results, for (final a in library.recentAssets) a.asset],
    people: [for (final p in people) AskPerson(id: p.id, name: p.name, media: p.assets)],
    users: users,
    searches: library.recent,
  );
});
