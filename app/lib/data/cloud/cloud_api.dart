import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/json.dart';
import 'cloud_client.dart';
import 'cloud_models.dart';

/// A page of a cloud folder's files.
class CloudPage {
  const CloudPage({required this.assets, required this.total, required this.page});
  final List<CloudAsset> assets;
  final int total;
  final int page;
}

/// Easy MAM Cloud's endpoints, as the web app uses them (see docs/cloud.md).
class CloudApi {
  CloudApi(this.client);

  final CloudClient client;

  /// EMS Store (plans and licenses), unless the server's configuration says otherwise.
  static const storeApi = 'https://licence.easymediasuitecloud.com';

  /// Files per page of a folder.
  static const pageSize = 60;

  Future<CloudCapabilities> capabilities() async =>
      CloudCapabilities.fromJson(asJsonMap(await client.get('Login/Capabilities', auth: false)));

  // ---- signing in ------------------------------------------------------------------------

  Future<IdentityResult> exchangeCode(String endpoint, String code) async =>
      IdentityResult.fromJson(
        asJsonMap(await client.post(endpoint, body: {'code': code}, auth: false, signInStep: true)),
      );

  Future<IdentityResult> selectProject(String selectionToken, int projectId) async => IdentityResult.fromJson(
    asJsonMap(
      await client.post(
        'Login/SelectProject',
        body: {'projectSelectionToken': selectionToken, 'idProject': projectId},
        auth: false,
        signInStep: true,
      ),
    ),
  );

  /// Creates the person's workspace (storage managed by Easy MAM), or joins the project
  /// they were invited to.
  Future<IdentityResult> completeRegistration(String registrationToken, {String? invitationToken}) async =>
      IdentityResult.fromJson(
        asJsonMap(
          await client.send(
            'POST',
            'Login/RegisterComplete',
            body: {
              'registrationToken': registrationToken,
              if (invitationToken != null) ...{
                'registrationType': 'InvitedUser',
                'invitationToken': invitationToken,
              } else ...{
                'registrationType': 'TenantOwner',
                'storage': {'providerMode': 'Managed', 'displayName': 'Managed storage'},
              },
            },
            auth: false,
            timeout: const Duration(minutes: 2),
            signInStep: true,
          ),
        ),
      );

  /// Ends the project session on the server; returns the identity provider's sign-out
  /// address, when it gave one.
  /// Without a session it still clears the refresh cookie.
  Future<String?> logout(String callbackUrl) async {
    final data = asJsonMap(
      await client.post('Login/Logout', query: {'callbackUrl': callbackUrl}, auth: client.session != null),
    );
    final url = data['endSessionUrl'] ?? data['logtoLogoutUrl'];
    return url is String && url.startsWith('http') ? url : null;
  }

  // ---- the library -------------------------------------------------------------------------

  /// Folders in [parent] (null: the top).
  Future<List<CloudBin>> bins({int? parent}) async => [
    for (final b in asJsonList(await client.get('Bin/getSubBinList', query: {'id_parent_bin': parent})))
      CloudBin.fromJson(asJsonMap(b)),
  ];

  /// A page of the files directly in [bin].
  Future<CloudPage> assets(int bin, {String binName = '', int page = 0}) async {
    final data = asJsonMap(
      await client.post(
        'Asset/getAssetList',
        query: {
          'id_parent_bin': bin,
          'included_bins': false,
          'parent_name': binName,
          'limit': pageSize,
          'index': page,
          'pageIndex': page,
        },
      ),
    );
    return CloudPage(
      assets: [
        for (final a in asJsonList(data['assetList']))
          if (asJsonMap(a)['type'] != 'Bin') CloudAsset.fromJson(asJsonMap(a)),
      ],
      total: (data['totalCount'] as num?)?.toInt() ?? 0,
      page: (data['pageIndex'] as num?)?.toInt() ?? page,
    );
  }

  Future<CloudAsset> asset(int id) async {
    var data = await client.post('Asset/getAsset', query: {'id_asset': id});
    // Servers answer with the record, or a list holding it.
    if (data is List) data = data.isEmpty ? null : data.first;
    if (data is! Map) throw const CloudException('This file is no longer in the cloud.', status: 404);
    return CloudAsset.fromJson(asJsonMap(data));
  }

  /// The folder named [name] in [parent] (0: the top), made when missing; its id.
  Future<int> ensureBin(String name, {int parent = 0}) async {
    final data = await client.post(
      'Bin/createBinIfNotExist',
      query: {'name': name, if (parent > 0) 'id_parent_bin': parent},
    );
    final id = data is num ? data.toInt() : int.tryParse('$data');
    if (id == null || id <= 0) throw const CloudException('The folder could not be created.');
    return id;
  }

  Future<void> createBin(String name, {int parent = 0}) =>
      client.post('Bin/createBin', query: {'name': name, if (parent > 0) 'id_parent_bin': parent});

  Future<void> deleteAssets(List<int> ids) => client.post('Asset/deleteAsset', body: ids);

  /// A link to download the file (or its preview copy).
  Future<(String url, String fileName)> downloadLink(int id, {bool proxy = false}) async {
    final data = asJsonMap(await client.post('Asset/Download', query: {'id_asset': id, if (proxy) 'proxy': true}));
    final url = data['url'];
    if (url is! String || url.isEmpty) throw const CloudException('The download link is not available.');
    return (client.absolute(url), '${data['fileName'] ?? 'download'}');
  }

  // ---- uploads ----------------------------------------------------------------------------

  /// Starts a multipart upload of [file] into [bin] (a new asset next to any with the same
  /// name).
  Future<UploadPlan> startUpload(File file, {required int bin, String? name, String? contentType}) async {
    final size = await file.length();
    final data = asJsonMap(
      await client.post(
        'FileUpload/direct-upload',
        body: {
          'fileName': file.uri.pathSegments.last,
          'sizeBytes': size,
          'contentType': contentType ?? 'application/octet-stream',
          'idParentBin': bin,
          'assetName': name ?? file.uri.pathSegments.last,
          'existingFileAction': 0,
          'maxThumbnailCount': 40,
          'minTimeDiffBetweenThumbnails': 10,
        },
      ),
    );
    final partSize = (data['partSizeBytes'] as num?)?.toInt() ?? 0;
    final partCount = (data['partCount'] as num?)?.toInt() ?? 0;
    final sessionId = '${data['sessionId'] ?? ''}';
    final mode = data['uploadMode'] as String? ?? 'Presigned';
    final template = data['partContentEndpointTemplate'] as String?;
    if (sessionId.isEmpty ||
        partSize <= 0 ||
        partCount != (size / partSize).ceil().clamp(1, 1 << 30) ||
        (mode == 'MeteredProxy' && (template == null || !template.contains('{partNumber}'))) ||
        !const {'Presigned', 'MeteredProxy'}.contains(mode)) {
      if (sessionId.isNotEmpty) await abortUpload(sessionId).catchError((Object _) {});
      throw const CloudException('The server returned an upload plan this app cannot use.');
    }
    return UploadPlan(
      sessionId: sessionId,
      operationId: '${data['operationId'] ?? ''}',
      partSize: partSize,
      partCount: partCount,
      expiresAt: DateTime.tryParse('${data['expiresAtUtc']}') ?? DateTime.now().add(const Duration(hours: 1)),
      mode: mode,
      partTemplate: template,
    );
  }

  /// Sends part [number] (from 1) of [plan]; returns its ETag.
  Future<String> uploadPart(UploadPlan plan, int number, Uint8List bytes, {void Function(int sent)? onProgress}) async {
    if (plan.mode == 'MeteredProxy') {
      final data = asJsonMap(
        await client.send(
          'PUT',
          plan.partTemplate!.replaceFirst('{partNumber}', '$number'),
          body: bytes,
          onProgress: onProgress,
        ),
      );
      final eTag = data['eTag'];
      if (eTag is! String || eTag.isEmpty) throw const CloudException('The server did not confirm this part.');
      return eTag;
    }
    final part = asJsonMap(
      await client.get('FileUpload/direct-upload/${Uri.encodeComponent(plan.sessionId)}/parts/$number'),
    );
    final url = Uri.tryParse('${part['uploadUrl']}');
    if (url == null || !(url.isScheme('https') || url.isScheme('http'))) {
      throw const CloudException('The server returned an invalid upload address.');
    }
    return client.putToStorage(url, bytes, onProgress: onProgress);
  }

  Future<void> completeUpload(String sessionId, List<String> eTags) => client.post(
    'FileUpload/direct-upload/${Uri.encodeComponent(sessionId)}/complete',
    body: {
      'parts': [
        for (final (i, e) in eTags.indexed) {'partNumber': i + 1, 'eTag': e},
      ],
    },
  );

  Future<void> abortUpload(String sessionId) =>
      client.delete('FileUpload/direct-upload/${Uri.encodeComponent(sessionId)}');

  /// Where the server's checks of an upload stand (file type, malware scan, finishing).
  Future<UploadCheck> uploadCheck(String operationId) async => UploadCheck.fromJson(
    asJsonMap(await client.get('FileUpload/GetUploadSecurityStatus', query: {'operationId': operationId})),
  );

  Future<void> retryUploadCheck(String operationId) =>
      client.post('FileUpload/RetryUploadSecurityScan', query: {'operationId': operationId});

  // ---- the account -------------------------------------------------------------------------

  Future<ProjectQuota> quota() async => ProjectQuota.fromJson(asJsonMap(await client.get('Login/ProjectQuota')));

  /// The person's current EMS Store plan (null when the Store has none for them).
  Future<CloudPlan?> plan({String? productId}) => CloudClient.io(() => _plan(productId));

  Future<CloudPlan?> _plan(String? productId) async {
    final store = client.session?.storeAuth;
    if (store == null || store.expiresAt.isBefore(DateTime.now())) return null;
    final http = CloudClient.newHttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await http.getUrl(Uri.parse('$storeApi/api/licenses/me'));
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${store.accessToken}');
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) return null;
      final licenses = [
        for (final l in asJsonList(_decode(text)))
          if (productId == null || asJsonMap(l)['product_id'] == null || asJsonMap(l)['product_id'] == productId)
            asJsonMap(l),
      ];
      if (licenses.isEmpty) return null;
      licenses.sort((a, b) => (a['expired'] == true ? 1 : 0).compareTo(b['expired'] == true ? 1 : 0));
      final best = licenses.first;
      final plan = asJsonMap(best['plan']);
      return CloudPlan(
        name: '${plan['name'] ?? (best['kind'] == 'trial' ? 'Free trial' : 'Easy MAM Cloud')}',
        trial: best['kind'] == 'trial',
        expiresAt: DateTime.tryParse('${best['expires_at']}'),
        active: best['expired'] != true && best['enabled'] != false,
      );
    } on Object {
      return null;
    } finally {
      http.close(force: true);
    }
  }
}

Object? _decode(String text) {
  try {
    return const JsonDecoder().convert(text);
  } on FormatException {
    return null;
  }
}
