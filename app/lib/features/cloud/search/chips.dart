import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../cloud_search.dart';

/// The active filters of a search as pills (the web's `lib/search/use-chips.ts`), with the
/// names (folder, person, metadata field) resolved.
///
/// API: `ref.watchSearchChips(l10n, search)` → [FilterChipData]s (label, value, `remove`), in
/// a widget's build. Filters of server features that are off are not applied, so not shown.
extension SearchChipsRef on WidgetRef {
  List<FilterChipData> watchSearchChips(AppLocalizations l, SearchState state) {
    final s = state.withLabs(watch(searchLabsProvider));
    final schema = watch(searchSchemaProvider).value;
    final folder = s.bin == null ? null : watch(searchFolderNameProvider(s.bin!)).value;
    final people = s.face == null ? null : watch(searchPeopleProvider).value;
    final person = people?.where((p) => p.id == s.face).firstOrNull;
    return activeChips(
      l,
      s,
      metaNames: schema?.names ?? const {},
      folderName: folder,
      personNames: person == null ? const {} : {person.id: person.name ?? l.searchUnknownPerson},
    );
  }
}
