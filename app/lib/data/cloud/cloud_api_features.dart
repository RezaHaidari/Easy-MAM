import 'dart:typed_data';
import 'dart:io';
import 'dart:convert';
import 'dart:async';

import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_client.dart';
import 'cloud_models.dart';

/// The team, the license, an asset's tags, metadata and marks, shared links and search, as
/// the web app calls them.
extension CloudFeatures on CloudApi {
  // ---- team (owners and administrators) --------------------------------------------------

  Future<List<CloudMember>> members() async => [
    for (final m in asJsonList(await client.get('AdminPanel/getCloudProjectMembers')))
      CloudMember.fromJson(asJsonMap(m)),
  ];

  Future<List<CloudInvitation>> invitations() async => [
    for (final i in asJsonList(await client.get('AdminPanel/getUserInvitations')))
      CloudInvitation.fromJson(asJsonMap(i)),
  ];

  Future<CloudInvitation> invite(String email, String role, {int expiresInDays = 7}) async => CloudInvitation.fromJson(
    asJsonMap(
      await client.post(
        'AdminPanel/inviteUser',
        body: {'email': email.trim(), 'role': role, 'expiresInDays': expiresInDays},
      ),
    ),
  );

  Future<void> cancelInvitation(int id) =>
      client.post('AdminPanel/cancelUserInvitation', query: {'id_user_invitation': id});

  Future<void> setMemberRole(int memberId, String role) =>
      client.post('AdminPanel/updateCloudProjectMemberRole', body: {'idGlobalUser': memberId, 'role': role});

  Future<void> removeMember(int memberId) =>
      client.post('AdminPanel/removeCloudProjectMember', query: {'id_global_user': memberId});

  // ---- license (owners) ------------------------------------------------------------------

  Future<CloudLicense> license() async => CloudLicense.fromJson(asJsonMap(await client.get('Login/ProjectLicense')));

  /// Asks the Store for a renewed license.
  Future<void> renewLicense() => client.post('Login/RenewLicense');

  /// Brings the project's license in step with the Store.
  Future<void> syncLicense() => client.post('Login/SyncLicense', query: {'discoverCurrentLicense': true});

  // ---- tags ------------------------------------------------------------------------------

  Future<List<CloudTag>> tags(int assetId) async => [
    for (final t in asJsonList(await client.get('AssetMetadata/getAssetTagList', query: {'id_asset': assetId})))
      CloudTag.fromJson(asJsonMap(t)),
  ];

  Future<void> addTag(int assetId, String tag) =>
      client.post('AssetMetadata/addAssetTag', query: {'id_asset': assetId, 'tag_string': tag.trim()});

  Future<void> deleteTag(int tagId) => client.post('AssetMetadata/deleteAssetTag', query: {'id_tag': tagId});

  // ---- metadata --------------------------------------------------------------------------

  Future<List<MetadataPage>> metadata(int assetId) async => [
    for (final p in asJsonList(await client.get('AssetMetadata/getMetadataPageList', query: {'id_asset': assetId})))
      MetadataPage.fromJson(asJsonMap(p)),
  ];

  /// Saves one page of [assetId]'s metadata with [values] by field (metadata id).
  Future<void> saveMetadata(int assetId, MetadataPage page, Map<String, String> values) => client.post(
    'AssetMetadata/updateAssetMetadata',
    query: {'id_asset': assetId},
    body: {
      'id_metadata_group': page.id,
      'metaFieldList': [for (final f in page.fields) f.toJson(values[f.metadataId] ?? f.value)],
    },
  );

  /// The choices of a list field (when the page did not carry them).
  Future<List<String>> metadataOptions(String metadataId) async => [
    for (final v in asJsonList(await client.get('Metadata/getMetadataItemList', query: {'id_metadata': metadataId})))
      '$v',
  ];

  // ---- markers and trims -----------------------------------------------------------------

  Future<List<CloudMark>> marks(int assetId) async {
    final data = await client.get('Asset/getAssetTrimPoints', query: {'id_asset': assetId});
    final marks = [for (final m in asJsonList(data)) ?CloudMark.fromJson(asJsonMap(m))];
    return marks..sort((a, b) => a.start.compareTo(b.start));
  }

  JsonMap _mark(int assetId, CloudMark mark) => {
    'name': mark.name.trim(),
    'description': mark.description.trim(),
    'type': mark.marker ? 1 : 0,
    'mark_in': (mark.start * 1000).round(),
    'mark_out': mark.marker ? 0 : (mark.end * 1000).round(),
    'action': 0,
    'id_parent_asset': assetId,
    'assetId': assetId,
  };

  Future<void> addMark(int assetId, CloudMark mark) =>
      client.post('Asset/addNewTrimPoint', query: {'id_asset': assetId}, body: _mark(assetId, mark));

  Future<void> editMark(int assetId, CloudMark mark) => client.post(
    'Asset/editTrimPoint',
    query: {'id_asset': assetId},
    body: {..._mark(assetId, mark), 'id_trim_point': mark.id},
  );

  Future<void> deleteMark(int markId) => client.post('Asset/deleteTrimPoint', query: {'id_trimpoint': markId});

  /// A new asset of the trim's range (the server makes it).
  Future<void> assetFromTrim(int markId) =>
      client.post('Asset/createAssetFromTrimpoint', query: {'id_trimpoint': markId});

  // ---- shared links ----------------------------------------------------------------------

  Future<List<SharedLink>> sharedLinks() async => [
    for (final l in asJsonList(await client.get('Shared/list'))) _withUrl(SharedLink.fromJson(asJsonMap(l))),
  ];

  /// A new public link to an asset or a folder ([folder]).
  Future<SharedLink> share({required int id, required bool folder, required SharePolicy policy}) async => _withUrl(
    SharedLink.fromJson(
      asJsonMap(
        await client.post('Shared/create', body: {...policy.toJson(), if (folder) 'idBin': id else 'idAsset': id}),
      ),
    ),
  );

  Future<void> updateShare(int linkId, SharePolicy policy) =>
      client.post('Shared/update/$linkId', body: policy.toJson());

  Future<void> revokeShare(int linkId) => client.post('Shared/revoke/$linkId');

  /// The link with a new address (the old one stops working).
  Future<SharedLink> rotateShare(int linkId) async =>
      _withUrl(SharedLink.fromJson(asJsonMap(await client.post('Shared/rotate/$linkId'))));

  SharedLink _withUrl(SharedLink link) => link.url == null ? link : link.withUrl(client.absolute(link.url!));

  // ---- search ----------------------------------------------------------------------------

  /// Files whose name, description, tags or metadata match [text].
  Future<(List<CloudAsset>, int)> searchText(String text, {int page = 0, int pageSize = 40}) async {
    final data = asJsonMap(
      await client.send(
        'POST',
        'Asset/search',
        body: {'searchText': text.trim(), 'pageIndex': page, 'pageSize': pageSize, 'fromNewToOld': true},
        timeout: const Duration(seconds: 60),
      ),
    );
    return (
      [for (final a in asJsonList(data['items'])) CloudAsset.fromJson(asJsonMap(a))],
      (data['totalItem'] as num?)?.toInt() ?? 0,
    );
  }

  /// Files whose pictures look like [text] (the server's vector index), best first. The
  /// search runs as a job that is polled until it finishes.
  Future<List<VisualHit>> searchVisual(
    String text, {
    int limit = 40,
    double maxDistance = 0.75,
    void Function(String status)? onStatus,
  }) async {
    final accepted = asJsonMap(
      await client.send(
        'POST',
        'Asset/vectorSearch',
        query: {
          'limit': limit,
          'index': 0,
          'maxDistance': maxDistance,
          'segmentsPerAsset': 10,
          'minMatchesPerAsset': 1,
          'mergeGapSeconds': 5,
        },
        body: text.trim(),
        timeout: const Duration(minutes: 2),
      ),
    );
    return awaitVisualJob(accepted, onStatus: onStatus);
  }

  /// Files whose pictures look like [file] (an image or a short clip of 20 MB at most).
  Future<List<VisualHit>> searchVisualByMedia(
    File file, {
    int limit = 60,
    double maxDistance = 0.75,
    void Function(String status)? onStatus,
  }) async {
    final size = await file.length();
    if (size > 20 * 1024 * 1024) throw const CloudException('Choose an image or video of 20 MB or less.');
    final boundary = 'easymam${DateTime.now().microsecondsSinceEpoch}';
    final name = file.uri.pathSegments.last.replaceAll('"', '');
    final head = utf8.encode(
      '--$boundary\r\nContent-Disposition: form-data; name="inputFile"; filename="$name"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    );
    final tail = utf8.encode('\r\n--$boundary--\r\n');
    final bytes = Uint8List.fromList([...head, ...await file.readAsBytes(), ...tail]);
    onStatus?.call('Uploading');
    final accepted = asJsonMap(
      await client.send(
        'POST',
        'Asset/vectorSearchByMedia',
        query: {
          'limit': limit,
          'index': 0,
          'maxDistance': maxDistance,
          'segmentsPerAsset': 10,
          'minMatchesPerAsset': 1,
          'mergeGapSeconds': 5,
        },
        body: RawBody(bytes, 'multipart/form-data; boundary=$boundary'),
        timeout: const Duration(minutes: 2),
      ),
    );
    return awaitVisualJob(accepted, onStatus: onStatus);
  }

  /// Polls a visual search job (as [searchVisual] and [searchVisualByMedia] start one).
  Future<List<VisualHit>> awaitVisualJob(JsonMap accepted, {void Function(String status)? onStatus}) async {
    final requestId = accepted['requestId'];
    if (requestId is! String || requestId.isEmpty) throw const CloudException('Visual search could not start.');
    onStatus?.call('Pending');
    final deadline = DateTime.now().add(const Duration(minutes: 10));
    while (true) {
      final JsonMap job;
      try {
        job = asJsonMap(await client.get('Asset/vectorSearchJobs/${Uri.encodeComponent(requestId)}'));
      } on CloudException catch (e) {
        if (e.status == 404 || e.status == 410) {
          throw const CloudException('This search is no longer available. Search again.');
        }
        rethrow;
      }
      final status = '${job['status']}'.toLowerCase();
      if (status == 'completed') return _visualHits(asJsonMap(job['result']));
      if (status == 'failed') {
        throw CloudException('${job['error'] ?? 'Visual search failed. Please try again.'}');
      }
      if (DateTime.now().isAfter(deadline)) {
        throw const CloudException('Visual search is taking too long. Please try again later.');
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
  }

  static List<VisualHit> _visualHits(JsonMap result) => [
    for (final raw in asJsonList(result['items']))
      if (asJsonMap(raw)['asset'] is Map)
        VisualHit(
          asset: CloudAsset.fromJson(asJsonMap(asJsonMap(raw)['asset'])),
          score: (asJsonMap(raw)['score'] as num?)?.toDouble() ?? 0,
          segments: [
            for (final s in asJsonList(asJsonMap(raw)['segments']))
              (_seconds(asJsonMap(s)['startTime']), _seconds(asJsonMap(s)['endTime'])),
          ],
          scores: [
            for (final s in asJsonList(asJsonMap(raw)['segments']))
              (asJsonMap(s)['score'] as num?)?.toDouble() ?? (asJsonMap(raw)['score'] as num?)?.toDouble() ?? 0,
          ],
        ),
  ];

  /// "HH:MM:SS(.mmm)" or seconds.
  static double _seconds(Object? value) {
    final text = '$value'.trim();
    if (!text.contains(':')) return double.tryParse(text) ?? 0;
    final parts = text.split(':').map((p) => double.tryParse(p) ?? 0).toList();
    return parts.fold(0.0, (sum, p) => sum * 60 + p);
  }

  /// Files matching the advanced filters (name, type, dates, length, size of frame, tags,
  /// status …), a page at a time.
  Future<(List<CloudAsset>, int)> searchAdvanced(Map<String, Object?> filters, {int page = 0, int limit = 40}) async {
    final data = asJsonMap(
      await client.send(
        'POST',
        'Asset/getAssetList3',
        query: {'index': page, 'limit': limit, 'included_bins': false},
        body: {
          for (final e in filters.entries)
            if (e.value != null && '${e.value}'.isNotEmpty) e.key: e.value is num ? '${e.value}' : e.value,
        },
        timeout: const Duration(seconds: 60),
      ),
    );
    return (
      [
        for (final a in asJsonList(data['assetList']))
          if (asJsonMap(a)['type'] != 'Bin') CloudAsset.fromJson(asJsonMap(a)),
      ],
      (data['totalCount'] as num?)?.toInt() ?? 0,
    );
  }

  // ---- folders and files kept in step with a folder on disk ----------------------------------

  Future<void> renameBin(int id, String name) =>
      client.send('PUT', 'Bin/editBin', query: {'id_bin': id, 'new_name': name});

  Future<void> moveBins(List<int> ids, int parent) =>
      client.send('PUT', 'Bin/moveBin', query: {'id_parent_bin': parent}, body: ids);

  Future<void> deleteBin(int id) => client.delete('Bin/deleteBin', query: {'id_bin': id});

  Future<void> renameAsset(int id, String name, {String description = ''}) =>
      client.post('Asset/editAsset', query: {'id_asset': id, 'new_name': name, 'description': description});

  Future<void> moveAssets(List<int> ids, int bin) =>
      client.post('Asset/moveAsset', query: {'id_parent_bin': bin}, body: ids);
}
