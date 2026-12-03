import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../../data/cloud/cloud_api.dart';
import '../../../data/cloud/cloud_api_browse.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_api_manage.dart' show CloudManage;
import '../../../data/cloud/cloud_api_search.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../features/cloud/cloud_search.dart';
import '../strings.dart';

/// Star ratings (1–5), shared by the whole team (the web's `lib/rating.ts` and
/// `lib/rating-store.ts`). The API has no rating of its own, so a rating is a project metadata
/// field called "Rating" (a whole number): it is saved, searched and shown like any other
/// field, and the Metadata tab shows it too. Without that field there is no rating UI, and
/// project managers are offered to create it.
///
/// API:
///  - `ref.watch(ratingFieldProvider)`: the project's [RatingField] (null: ratings are off);
///    `.filter` is what `planSearch(rating: …)` takes.
///  - `ref.watch(ratingStoreProvider)`: ratings seen or set in this session, asset id → 1–5
///    (null: not rated); `.notifier.put(id, rating)` / `.putMany(entries)`.
///  - [saveRating], [enableRatings], [toRating], [ratingFromPages], [ratingFromRecord].

const ratingFieldName = 'Rating';
const ratingGroupName = 'Review';
const _numeric = {MetaType.integer, MetaType.decimal, MetaType.list, MetaType.text};

class RatingField {
  const RatingField({required this.relation, required this.metadataId, required this.group, required this.metatype});

  /// `id_metadata_group_relation`.
  final int relation;

  /// `id_metadata`.
  final int metadataId;

  /// `id_metadata_group` of the page that holds it.
  final int group;
  final int metatype;

  /// The field as a search filter (`planSearch(rating: …)`).
  ({int relation, int metatype}) get filter => (relation: relation, metatype: metatype);

  @override
  bool operator ==(Object other) =>
      other is RatingField &&
      other.relation == relation &&
      other.metadataId == metadataId &&
      other.group == group &&
      other.metatype == metatype;

  @override
  int get hashCode => Object.hash(relation, metadataId, group, metatype);
}

/// The project's rating field, from the metadata schema (or an asset's metadata pages).
RatingField? findRatingField(List<MetadataPage>? pages) {
  for (final page in pages ?? const <MetadataPage>[]) {
    for (final f in page.fields) {
      if (f.name.trim().toLowerCase() == ratingFieldName.toLowerCase() && _numeric.contains(f.type)) {
        return RatingField(
          relation: f.relationId,
          metadataId: int.tryParse(f.metadataId) ?? 0,
          group: page.id,
          metatype: f.type,
        );
      }
    }
  }
  return null;
}

/// 1–5, or null for "not rated" (anything else stored in the field counts as not rated).
int? toRating(Object? value) {
  if (value == null || value == '') return null;
  final n = value is num ? value : num.tryParse('$value'.trim());
  if (n == null || !n.isFinite) return null;
  final r = n.round();
  return r >= 1 && r <= 5 ? r : null;
}

/// The rating stored in an asset's metadata pages.
int? ratingFromPages(List<MetadataPage>? pages, RatingField field) {
  final page = pages?.where((p) => p.id == field.group).firstOrNull;
  return toRating(page?.fields.where((f) => f.relationId == field.relation).firstOrNull?.value);
}

/// The rating carried by a list record ([asset] as the server sent it), where the server
/// includes metadata values with it; null when the record says nothing about it.
({int? rating})? ratingFromRecord(JsonMap asset, RatingField field) {
  final v = asJsonList(asset['metadataList'])
      .map(asJsonMap)
      .where(
        (m) =>
            asIntOr(m['id_metadata_group_relations'], -1) == field.relation ||
            asIntOr(m['id_metadata'], -1) == field.metadataId,
      )
      .firstOrNull;
  if (v == null) return null;
  bool truthy(Object? x) => x != null && x != 0 && x != '' && x != false;
  final value = truthy(v['intValue'])
      ? v['intValue']
      : truthy(v['doubleValue'])
      ? v['doubleValue']
      : v['stringValue'];
  return (rating: toRating(value));
}

/// The page to save: the asset's rating group with only the rating changed.
JsonMap withRating(MetadataPage page, RatingField field, int? rating) {
  final value = rating == null
      ? null
      : field.metatype == MetaType.decimal || field.metatype == MetaType.integer
      ? rating
      : '$rating';
  return {
    'id_metadata_group': page.id,
    'metaFieldList': [
      for (final f in page.fields)
        if (f.relationId == field.relation)
          {...(f.raw.isEmpty ? f.toJson(f.value) : f.raw), 'value': value}
        else
          f.raw.isEmpty ? f.toJson(f.value) : f.raw,
    ],
  };
}

/// The asset's metadata cannot be changed by this user.
class RatingNotEditable implements Exception {
  const RatingNotEditable();

  @override
  String toString() => tr.ratingNotEditable;
}

/// Saves a rating; resolves to the previous one (for Undo). [store] learns the new one.
Future<int?> saveRating(CloudApi api, int assetId, RatingField field, int? rating, {RatingStore? store}) async {
  final pages = await api.metadata(assetId);
  final page = pages.where((p) => p.id == field.group).firstOrNull;
  if (page == null) throw Exception(tr.ratingNoField);
  if (!page.canEdit) throw const RatingNotEditable();
  final before = ratingFromPages(pages, field);
  if (before != rating) await api.saveMetadataPage(assetId, withRating(page, field, rating));
  store?.put(assetId, rating);
  return before;
}

/// Turns ratings on for the project: a whole-number "Rating" field in a "Review" group (made
/// when missing). The server's replies are not relied on for ids: the schema is read back by
/// name.
Future<void> enableRatings(CloudApi api) async {
  bool named(String name, String want) => name.trim().toLowerCase() == want.toLowerCase();
  var field = (await api.metadataFields()).where((f) => named(f.name, ratingFieldName)).firstOrNull;
  if (field == null) {
    await api.saveMetadataField(0, ratingFieldName, MetaType.integer);
    field = (await api.metadataFields()).where((f) => named(f.name, ratingFieldName)).firstOrNull;
  }
  if (field == null) throw Exception(tr.ratingFieldNotCreated);
  var group = (await api.metadataGroups()).where((g) => named(g.name, ratingGroupName)).firstOrNull;
  if (group == null) {
    await api.saveMetadataGroup(0, ratingGroupName);
    group = (await api.metadataGroups()).where((g) => named(g.name, ratingGroupName)).firstOrNull;
  }
  if (group == null) throw Exception(tr.ratingGroupNotCreated);
  if (findRatingField(await api.metadataSchema()) == null) await api.addFieldToGroup(group.id, field.id);
}

/// The project's rating field (null when ratings are off), and whether the schema is still
/// loading.
final ratingFieldProvider = Provider<({RatingField? field, bool loading})>((ref) {
  final schema = ref.watch(searchSchemaProvider);
  return (field: findRatingField(schema.value?.pages), loading: schema.isLoading);
});

final ratingStoreProvider = NotifierProvider<RatingStore, Map<int, int?>>(RatingStore.new);

/// Ratings seen or set in this session (asset id → 1–5, or null for not rated), so cards can
/// show them: list records rarely carry metadata. Filled when an asset's metadata is read,
/// when a rating is saved, and by "rated N or more" searches (each part of that search matches
/// one value).
class RatingStore extends Notifier<Map<int, int?>> {
  @override
  Map<int, int?> build() => const {};

  void put(int id, int? rating) {
    if (state.containsKey(id) && state[id] == rating) return;
    state = {...state, id: rating};
  }

  void putMany(Iterable<(int, int?)> entries) {
    if (entries.isEmpty) return;
    state = {
      ...state,
      for (final (id, rating) in entries) id: rating,
    };
  }
}
