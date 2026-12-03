import '../../core/json.dart';
import 'cloud_api.dart';

/// Endpoints of Browse (the cloud search) not covered elsewhere.
extension CloudBrowseApi on CloudApi {
  /// Saves one metadata page of [assetId] as given (`{id_metadata_group, metaFieldList}`),
  /// the web's `saveMetadataPage`: the fields keep what the server sent, so only the values
  /// changed in [page] change.
  Future<void> saveMetadataPage(int assetId, JsonMap page) =>
      client.post('AssetMetadata/updateAssetMetadata', query: {'id_asset': assetId}, body: page);
}
