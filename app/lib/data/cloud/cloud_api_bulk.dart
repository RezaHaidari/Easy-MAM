import 'cloud_api.dart';
import 'cloud_models.dart';

/// The calls of the bulk tools (batch edit, tag tool, CSV export) that the other extensions
/// do not make as the web does: a tag added with its new id (for Undo), and a metadata page
/// saved with raw values (null clears a field, a rating stays a number).
extension CloudBulkApi on CloudApi {
  /// Adds [tag] to [assetId]; the new tag's id when the server answers one (the web's `addTag`).
  Future<int?> addTagWithId(int assetId, String tag) async {
    final answer = await client.post(
      'AssetMetadata/addAssetTag',
      query: {'id_asset': assetId, 'tag_string': tag.trim()},
    );
    return switch (answer) {
      final num n => n.toInt(),
      _ => int.tryParse('$answer'),
    };
  }

  /// Saves [page] of [assetId]'s metadata with [values] by field (relation id); the other
  /// fields are sent as the server gave them (the web's `saveMetadataPage`).
  Future<void> saveMetadataValues(int assetId, MetadataPage page, Map<int, Object?> values) => client.post(
    'AssetMetadata/updateAssetMetadata',
    query: {'id_asset': assetId},
    body: {
      'id_metadata_group': page.id,
      'metaFieldList': [
        for (final f in page.fields)
          values.containsKey(f.relationId)
              ? {...f.raw, 'value': values[f.relationId]}
              : f.raw.isEmpty
              ? f.toJson(f.value)
              : f.raw,
      ],
    },
  );
}
