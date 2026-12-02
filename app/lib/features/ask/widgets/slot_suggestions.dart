import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/cloud/cloud_api_ask.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../data/db/item_store.dart';
import '../../cloud/cloud_account.dart';
import '../../library/library_controller.dart';
import '../ask_state.dart';
import '../logic/command.dart';
import '../logic/query.dart';
import '../logic/session.dart';
import '../logic/slots.dart';
import 'name_suggestions.dart';

/// A slot as a provider key (equal when it reads the same).
class SlotKey {
  SlotKey(this.slot) : _id = slot.toString();
  final Slot slot;
  final String _id;

  @override
  bool operator ==(Object other) => other is SlotKey && other._id == _id;

  @override
  int get hashCode => _id.hashCode;
}

/// Tags used lately, first in the box next time (`recentTags` / `rememberTags`, kept on this device).
final recentTagsProvider = Provider<RecentTags>((ref) {
  ItemStore? store;
  try {
    store = ref.read(libraryProvider).store;
  } catch (_) {
    store = null;
  }
  return RecentTags(
    load: () => jsonEncode(store?.readPref(recentTagsKey) ?? const <String>[]),
    save: (json) => store?.writePref(recentTagsKey, jsonDecode(json)),
  );
});

/// Library tags that contain a fragment, with how many results carry them (the full-text search
/// reports the tags it matched).
final _libraryTagsProvider = FutureProvider.autoDispose.family<List<({String value, int count})>, String>((
  ref,
  fragment,
) async {
  // The library is asked once typing pauses.
  var live = true;
  ref.onDispose(() => live = false);
  await Future<void>.delayed(const Duration(milliseconds: 250));
  if (!live) return const [];
  final items = await ref.read(cloudApiProvider).askTextSearch(fragment, limit: 60);
  final f = fold(fragment);
  final counts = <String, ({String value, int count})>{};
  for (final a in items) {
    for (final t in (a.raw['matchedTags'] as List?) ?? const []) {
      final value = t is Map ? '${t['value'] ?? ''}' : '$t';
      final k = fold(value);
      if (value.isEmpty || !k.contains(f)) continue;
      final seen = counts[k];
      counts[k] = (value: seen?.value ?? value, count: (seen?.count ?? 0) + 1);
    }
  }
  return counts.values.toList();
});

final _tagsOfProvider = FutureProvider.autoDispose.family<List<String>, int>(
  (ref, id) async => [for (final t in await ref.read(cloudApiProvider).tags(id)) t.value],
);

/// What to offer in the message box while a tag or a name is typed (`useSlotSuggestions`):
///  - a name: what happens at that moment of the open (or picked) clip, and the search words;
///  - a tag: tags already in the library that contain what is typed, recent tags, tags on the
///    clips it is for, and people and words from the open clip.
final slotSuggestionsProvider = Provider.autoDispose.family<List<Suggestion>, SlotKey?>((ref, key) {
  final slot = key?.slot;
  if (slot == null) return const [];
  final session = ref.watch(findSessionProvider);
  final open = session.open;
  final query = open?.query;
  final picked = [for (final h in pickedHits(session.picked)) h.asset];
  final target = slot.command.target;
  // The clip it is for: the open one ("this", or nothing said), else the only picked one.
  final CloudAsset? asset = target is ThisTarget || target is AutoTarget
      ? (open?.hit.asset ?? (picked.length == 1 ? picked.first : null))
      : target is SelectedTarget && picked.length == 1
      ? picked.first
      : null;

  // Names: at the moment the command names.
  ({double start, double? end})? moment;
  final a = slot.kind == SlotKind.name ? slot.command.action : null;
  if (a != null && asset != null) {
    final here = open?.time;
    final fps = asset.fps > 0 ? asset.fps : 25.0;
    if (a is MarkerAction) {
      final at = a.at != null ? secondsOf(a.at!, fps, here) : here;
      if (at != null) moment = (start: at, end: null);
    } else if (a is TrimAction || a is CutAction) {
      final span = a is TrimAction ? a.span : (a as CutAction).span;
      final r = span == null ? null : rangeOf(span, asset.durationSec, fps, here);
      if (r != null) moment = (start: r.start, end: r.end);
    }
  }
  final forTags = slot.kind == SlotKind.tag && asset != null;
  final names = ref.watch(
    nameSuggestionsProvider((
      asset: slot.kind == SlotKind.name || forTags ? asset : null,
      start: moment?.start ?? (forTags ? 0 : null),
      end: moment?.end ?? (forTags ? 1e9 : null),
      query: query,
      clip: false,
    )),
  );
  if (slot.kind == SlotKind.name) {
    return [for (final v in rankNames(slot.fragment, names)) Suggestion(v, SuggestionSource.clip)];
  }

  // Tags in the library that contain what is typed.
  final fragment = slot.fragment.trim().replaceFirst(RegExp('^#'), '');
  final library = fragment.length >= 2
      ? (ref.watch(_libraryTagsProvider(fold(fragment))).value ?? const <({String value, int count})>[])
      : const <({String value, int count})>[];
  // Tags on the clips it is for (also: what they have already).
  final tagged = <int, CloudAsset>{
    for (final x in [?asset, ...picked])
      if (x.id > 0) x.id: x,
  }.values.take(6).toList();
  final lists = [for (final x in tagged) ref.watch(_tagsOfProvider(x.id)).value ?? const <String>[]];
  final typed = switch (slot.command.action) {
    TagAction(:final tags) || UntagAction(:final tags) => tags,
    _ => const <String>[],
  };
  // Removing: only tags the clips have. Adding: not the ones every clip has already.
  if (slot.command.action is UntagAction) {
    return rankTags(slot.fragment, [
      for (final l in lists)
        for (final v in l) Suggestion(v, SuggestionSource.nearby),
    ], typed);
  }
  final everywhere = lists.isEmpty
      ? const <String>[]
      : [
          for (final v in lists.first)
            if (lists.every((l) => l.any((x) => fold(x) == fold(v)))) v,
        ];
  final sources = [
    for (final x in library) Suggestion(x.value, SuggestionSource.library, count: x.count),
    for (final v in ref.read(recentTagsProvider).tags) Suggestion(v, SuggestionSource.recent),
    for (final l in lists)
      for (final v in l) Suggestion(v, SuggestionSource.nearby),
    // From the clip: people, short on-screen words, the search (whole quotes are not tags).
    for (final n in names)
      if (!n.contains(':') && n.split(RegExp(r'\s+')).length <= 3 && !n.endsWith('…'))
        Suggestion(n, SuggestionSource.clip),
    for (final v in [query?.person?.name, query?.scene, query?.said, query?.onScreen])
      if (v != null && v.isNotEmpty && v.split(RegExp(r'\s+')).length <= 3) Suggestion(v, SuggestionSource.search),
  ];
  return rankTags(slot.fragment, sources, [...typed, ...everywhere]);
});
