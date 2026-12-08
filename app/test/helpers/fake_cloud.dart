import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// An Easy MAM Cloud server for tests: the endpoints the app uses, answered from memory as
/// the real one does (sign-in, rotation of the token pair with its cookie, bins and
/// assets, multipart uploads to "storage" with presigned part addresses, the checks).
class FakeCloud {
  FakeCloud._(this._server);

  static Future<FakeCloud> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final cloud = FakeCloud._(server);
    server.listen(cloud._handle);
    return cloud;
  }

  final HttpServer _server;
  String get url => 'http://127.0.0.1:${_server.port}';

  /// Whether Login accepts the app's own return address (local ones always are).
  bool acceptAppCallback = true;

  /// What ExchangeCode answers: login_ready, requires_project_selection …
  String exchangeStatus = 'login_ready';

  /// Seconds the access tokens live (short ones exercise the refresh).
  int accessLifetime = 3600;

  var _tokens = 0;
  String accessToken = '';
  String refreshCookie = '';
  int refreshes = 0;
  final requests = <String>[];

  /// Path → how many of its next calls answer 503.
  final unavailable = <String, int>{};

  final bins = <Map<String, Object?>>[
    {'id_bin': 10, 'name': 'Projects', 'id_parent_bin': null},
    {'id_bin': 11, 'name': 'Archive', 'id_parent_bin': null},
  ];
  final assets = <Map<String, Object?>>[
    for (var i = 1; i <= 75; i++)
      {
        'id_asset': 100 + i,
        'name': 'clip$i.mp4',
        'type': i.isEven ? 'Image' : 'Video',
        'id_parent_bin': 10,
        'file_size': 1000 * i,
        'thumbnailUrl': '/api/MediaAccess/thumb/${100 + i}',
        'security_status': 'Completed',
      },
  ];

  /// The project's people (AdminPanel).
  final members = <Map<String, Object?>>[
    {'idGlobalUser': 3, 'email': 'reza@example.com', 'role': 'Owner', 'name': 'Reza H'},
    {'idGlobalUser': 4, 'email': 'sam@example.com', 'role': 'User', 'name': 'Sam'},
  ];
  final invitations = <Map<String, Object?>>[];

  /// Manage (owners and admins): users, groups and their members, grants, the metadata
  /// schema, formats, transcode presets, the invitation mail server.
  final projectUsers = <Map<String, Object?>>[
    {
      'id_user': 1,
      'username': 'reza',
      'name': 'Reza',
      'lastname': 'H',
      'e_mail': 'reza@example.com',
      'admin': true,
      'active': true,
    },
    {
      'id_user': 2,
      'username': 'sam',
      'name': 'Sam',
      'lastname': '',
      'e_mail': 'sam@example.com',
      'admin': false,
      'active': true,
    },
  ];
  final groups = <Map<String, Object?>>[
    {'id_group': 1, 'groupName': 'Editors', 'active': true, 'ad_group': false},
  ];
  final memberships = <(int, int)>[(1, 2)];
  final grants = <Map<String, Object?>>[
    {'id_authorization': 1, 'id_user': null, 'id_group': 1, 'canRead': true, 'canWrite': true},
  ];
  final metaFields = <Map<String, Object?>>[
    {'id_metadata': 1, 'name': 'Reporter', 'metatype': 4},
    {'id_metadata': 2, 'name': 'Desk', 'metatype': 6},
  ];
  final metaItems = <int, List<String>>{
    2: ['News', 'Sport'],
  };
  final metaGroups = <Map<String, Object?>>[
    {'id_metadata_group': 1, 'name': 'Story'},
  ];
  final metaRelations = <(int, int)>[(1, 1)];
  final formats = <Map<String, Object?>>[
    {'id_format': 1, 'format': '.mp4', 'type': 'Video', 'description': 'MPEG-4'},
  ];
  final presets = <Map<String, Object?>>[
    {'id_transcode_preset': 1, 'title': 'H.264 1080p', 'preset_xml': '<preset container="mp4"/>'},
  ];
  Map<String, Object?>? mailSettings;

  /// Filtered searches (getAssetList3): their filters, and their query (paging, folder).
  final searches = <Map<String, Object?>>[];
  final searchQueries = <Map<String, String>>[];

  /// Tags of assets (Find | Work), by asset id.
  final assetTags = <int, List<Map<String, Object?>>>{};
  var _tagIds = 0;

  /// Words searched (Asset/search).
  final textSearches = <String>[];

  /// What the server offers: the visual search, fingerprint matching (SharedPath projects).
  bool visualSearch = true;
  bool fingerprinting = false;
  String storageMode = 'ObjectStorage';

  /// Find by media with fingerprints: the requests (endpoint and its query).
  final fingerprintSearches = <(String, Map<String, String>)>[];
  var _ids = 100;

  /// As the real server: the top's file list has every file of the project.
  bool topListsEverything = false;

  /// Asset id → its markers and trims (the server's trim points).
  final trimPoints = <int, List<Map<String, Object?>>>{};
  var _trimIds = 900;

  /// Asset id → its content (downloads); assets sent to the recycle bin.
  final files = <int, List<int>>{};
  final deleted = <Map<String, Object?>>[];

  /// Whether the user's authenticator is on (Mfa/status, Mfa/disable).
  bool mfaOn = true;

  /// Permanent deletion asks for an authenticator approval first (428 mfa_required).
  bool purgeNeedsApproval = true;

  /// Login/Capabilities: invitations (Members), license linking (Plan & billing), personal API
  /// tokens (Connect AI, Manage → AI & API).
  bool invitationEnabled = true;
  bool licenseLinkingEnabled = true;
  String licenseStatus = 'Active';
  bool apiTokensEnabled = true;

  /// The server has no MFA service (every Mfa/* call answers 404).
  bool mfaMissing = false;

  /// Personal API tokens (ApiToken/list|create|revoke); null: the server has no token API (404).
  List<Map<String, Object?>>? apiTokens = [];
  var _tokenIds = 0;

  /// ProjectStatistics/Get: the snapshot, or "Preparing" (202), or 404 when [statistics] is null.
  Map<String, Object?>? statistics = {
    'asset_count': 75,
    'bin_count': 2,
    'video_count': 38,
    'image_count': 37,
    'storage_size_bytes': 5000000000,
    'storage_object_count': 1234,
    'original_size_bytes': 4000000000,
    'proxy_size_bytes': 600000000,
    'video_duration_ms': 3900000,
    'calculated_at': '2026-11-24T09:00:00Z',
    'processing': [
      {'job_type': 5, 'running_job_count': 2, 'completed_job_count': 40, 'failed_job_count': 1},
    ],
  };
  bool statisticsPreparing = false;
  final purged = <int>[];
  final copies = <(int, int)>[];
  final createdJobs = <Map<String, Object?>>[];

  /// Task-list requests (completed, minCreateTime …); jobs paused or resumed; jobs retried.
  final taskQueries = <Map<String, Object?>>[];
  final jobActive = <bool, List<int>>{};
  final retried = <int>[];
  final folderColors = <int, String?>{};

  /// Transfer jobs asked for: the assets, and the target location (or `server:<id>`).
  final transfers = <(List<int>, String)>[];

  /// Folders' file processing options, by folder.
  final processing = <int, Map<String, Object?>>{};

  /// Folder permissions (`Bin/getBinAuthorizationList`).
  final folderGrants = <Map<String, Object?>>[];

  /// Find by media: the multipart bodies received.
  final mediaSearches = <String>[];

  /// Social publishing: what was posted.
  final publications = <Map<String, Object?>>[];

  /// Uploads: session -> received parts; storage -> bytes.
  final sessions = <String, Map<String, Object?>>{};
  final stored = <String, List<int>>{};
  int partSize = 1024;
  int checksUntilDone = 2;

  Future<void> close() => _server.close(force: true);

  Map<String, Object?> _token({int project = 7}) {
    accessToken = 'access-${++_tokens}';
    return {
      'accessToken': accessToken,
      'refreshToken': 'refresh-$_tokens',
      'accessTokenExpiration': DateTime.now().toUtc().add(Duration(seconds: accessLifetime)).toIso8601String(),
      'refreshTokenExpiration': DateTime.now().toUtc().add(const Duration(days: 7)).toIso8601String(),
      'user': {'username': 'reza', 'name': 'Reza', 'last_name': 'H', 'is_admin': false},
      'project': {
        'idProject': project,
        'projectName': project == 7 ? 'Newsroom' : 'Studio',
        'idUser': 3,
        'role': 'Owner',
        'storageMode': storageMode,
      },
    };
  }

  /// Serves thumbnails as pictures (the screenshots); off, they are missing.
  bool pictures = false;

  /// A rendered image sequence for "Play as sequence" (the web mock's "shot_010 comp", made
  /// small): folder 12 under Projects holds shot_010_comp.1001 … 1012 as PNG stills, 1005
  /// missing. Thumbnails are served as pictures from then on.
  void addFrameFolder() {
    bins.add({'id_bin': 12, 'name': 'shot_010 comp', 'id_parent_bin': 10});
    for (var frame = 1001; frame <= 1012; frame++) {
      if (frame == 1005) continue;
      final id = 6000 + frame - 1000;
      assets.add({
        'id_asset': id,
        'name': 'shot_010_comp.$frame',
        'type': 'Image',
        'extension': '.png',
        'id_parent_bin': 12,
        'width': 1920,
        'height': 1080,
        'file_size': 4200000,
        'thumbnailUrl': '/api/MediaAccess/thumb/$id',
        'security_status': 'Completed',
      });
    }
    pictures = true;
  }

  /// A 160×90 24-bit BMP whose colours follow [seed].
  static List<int> _picture(int seed) {
    const w = 160, h = 90;
    const row = w * 3;
    final size = 54 + row * h;
    final out = BytesBuilder();
    void u32(int v) => out.add([v & 255, v >> 8 & 255, v >> 16 & 255, v >> 24 & 255]);
    void u16(int v) => out.add([v & 255, v >> 8 & 255]);
    out.add('BM'.codeUnits);
    u32(size);
    u32(0);
    u32(54);
    u32(40);
    u32(w);
    u32(h);
    u16(1);
    u16(24);
    u32(0);
    u32(row * h);
    u32(2835);
    u32(2835);
    u32(0);
    u32(0);
    final hue = (seed * 47) % 360;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final t = x / w, v = y / h;
        final r = (128 + 100 * _wave(hue / 60 + t)).round().clamp(0, 255);
        final g = (110 + 90 * _wave(hue / 90 + v + 2)).round().clamp(0, 255);
        final b = (120 + 110 * _wave(hue / 120 + t * v + 4)).round().clamp(0, 255);
        out.add([b, g, r]);
      }
    }
    return out.takeBytes();
  }

  static double _wave(double x) => (x % 2 - 1).abs() * 2 - 1;

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    final q = request.uri.queryParameters;
    requests.add('${request.method} $path');
    final body = await utf8.decoder.bind(request).join();
    Object? json() => body.isEmpty ? null : jsonDecode(body);
    final res = request.response;
    void send(Object? data, {int status = 200}) {
      res
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(data));
    }

    bool authorized() {
      final ok = request.headers.value('authorization') == 'Bearer $accessToken' && q['id_project'] != null;
      if (!ok) send({'detail': 'Please sign in again.'}, status: 401);
      return ok;
    }

    // A service that is down for a moment: the next calls to it answer 503 (empty, as an
    // overloaded ASP.NET server does).
    final down = unavailable[path] ?? 0;
    if (down > 0) {
      unavailable[path] = down - 1;
      res.statusCode = 503;
      await res.close();
      return;
    }

    // Thumbnails (when [pictures] is on): a small gradient picture per asset.
    if (pictures &&
        request.method == 'GET' &&
        (path.startsWith('/api/MediaAccess/thumb/') || path.startsWith('/api/MediaAccess/proxy/'))) {
      final id = int.tryParse(path.split('/').last) ?? 0;
      res
        ..statusCode = 200
        ..headers.contentType = ContentType('image', 'bmp')
        ..add(_picture(id));
      await res.close();
      return;
    }

    // The bulk tools' endpoints (tags, an asset's metadata values): see [FakeCloudBulk].
    if (handleBulk(request.method, path, q, json, send, authorized)) {
      await res.close();
      return;
    }

    if (_ws6(request.method, path, q, json, send, authorized)) {
      await res.close();
      return;
    }

    // Face recognition (WS4): the People page's endpoints.
    if (path.startsWith('/api/Face/') && authorized()) {
      _face(request.method, path.substring(5), q, json, send);
      await res.close();
      return;
    }

    switch ((request.method, path)) {
      case ('GET', '/api/Login/Capabilities'):
        send({
          'deploymentMode': 'Cloud',
          'authenticationMode': 'BrowserRedirect',
          'registrationEnabled': true,
          'projectSelectionEnabled': true,
          'loginEndpoint': '/api/Login/Login',
          'forceLoginEndpoint': '/api/Login/ForceLogin',
          'registerEndpoint': '/api/Login/Register',
          'exchangeCodeEndpoint': '/api/Login/ExchangeCode',
          'searchEnabled': true,
          'vectorSearchEnabled': visualSearch,
          'fingerprintEnabled': fingerprinting,
          'invitationEnabled': invitationEnabled,
          'licenseLinkingEnabled': licenseLinkingEnabled,
          'apiTokensEnabled': apiTokensEnabled,
        });
      case ('GET', '/api/Login/Login' || '/api/Login/Register' || '/api/Login/ForceLogin'):
        final callback = q['callbackUrl'] ?? '';
        if (callback.startsWith('easymam://') && !acceptAppCallback) {
          send({
            'code': 'invalid_frontend_callback',
            'detail': 'Frontend callback URL must use an allowed origin.',
          }, status: 400);
        } else {
          res
            ..statusCode = 302
            ..headers.set('location', 'https://identity.example/authorize');
        }
      case ('POST', '/api/Login/ExchangeCode'):
        if ((json() as Map)['code'] != 'good-code') {
          send({'code': 'invalid_exchange_code', 'detail': 'This sign-in link has expired.'}, status: 400);
        } else if (exchangeStatus == 'license_inactive') {
          // The project's license is not active: a 4xx the app reads as a sign-in outcome.
          send({'status': 'license_inactive', 'return_url': '/', 'token': null}, status: 403);
        } else if (exchangeStatus == 'requires_project_selection') {
          send({
            'status': 'requires_project_selection',
            'project_selection_token': 'pick',
            'identity': {
              'projects': [_token()['project'], _token(project: 8)['project']],
            },
          });
        } else {
          refreshCookie = 'cookie-1';
          res.cookies.add(Cookie('EasyMamRefresh', refreshCookie)..path = '/api/Login');
          send({
            'status': exchangeStatus,
            'token': _token(),
            'external_user': {'provider': 'LicenseManager', 'providerUserId': 'u1', 'email': 'reza@example.com'},
            if (exchangeStatus != 'login_ready') 'registration_token': 'reg',
          });
        }
      case ('POST', '/api/Login/SelectProject'):
        send({'status': 'login_ready', 'token': _token(project: (json() as Map)['idProject'] as int)});
      case ('POST', '/api/Login/RegisterComplete'):
        send({'status': 'login_ready', 'token': _token()});
      case ('POST', '/api/Login/RefreshLogin'):
        refreshes++;
        if (request.cookies.where((c) => c.name == 'EasyMamRefresh').firstOrNull?.value != refreshCookie) {
          send({'detail': 'Invalid refresh.'}, status: 401);
        } else {
          refreshCookie = 'cookie-${refreshes + 1}';
          res.cookies.add(Cookie('EasyMamRefresh', refreshCookie)..path = '/api/Login');
          send(_token());
        }
      case ('POST', '/api/Login/Logout'):
        // Without a session it still clears the refresh cookie.
        refreshCookie = '';
        send({'status': 'ok', 'endSessionUrl': 'https://identity.example/end-session'});
      case ('GET', '/api/Login/ProjectQuota'):
        if (authorized()) {
          send({
            'storageCapacityBytes': 100 << 30,
            'storageUsedBytes': 25 << 30,
            'storageReservedBytes': 0,
            'storageRemainingBytes': 75 << 30,
            'totalUserLimit': 5,
            'activeUserCount': 2,
            'pendingInvitationCount': 0,
            'allocatedUserCount': 2,
            'canUpload': true,
            'canInviteUser': true,
            'licenseMode': 'Store',
            'licenseStatus': 'Active',
          });
        }
      case ('GET', '/api/Shared/list'):
        if (authorized()) send(<Object?>[]);
      case ('GET', '/api/AdminPanel/getCloudProjectMembers'):
        if (authorized()) send(members);
      case ('GET', '/api/AdminPanel/getUserInvitations'):
        if (authorized()) send(invitations);
      case ('POST', '/api/AdminPanel/inviteUser'):
        if (authorized()) {
          final b = json()! as Map<String, Object?>;
          final invitation = {
            'idUserInvitation': 900 + invitations.length,
            'email': b['email'],
            'role': b['role'],
            'status': 'Pending',
            'expiresAt': DateTime.now().toUtc().add(Duration(days: b['expiresInDays']! as int)).toIso8601String(),
            'mailSent': true,
          };
          invitations.add(invitation);
          send(invitation);
        }
      case ('POST', '/api/AdminPanel/updateCloudProjectMemberRole'):
        if (authorized()) {
          final b = json()! as Map<String, Object?>;
          members.singleWhere((m) => m['idGlobalUser'] == b['idGlobalUser'])['role'] = b['role'];
          send(null);
        }
      case ('GET', '/api/Login/ProjectLicense'):
        if (authorized()) {
          send({
            'idProject': 1,
            'licenseId': 'LIC-2041',
            'status': licenseStatus,
            'expiresAt': '2027-01-31T00:00:00Z',
            'lastCheckedAt': '2026-11-01T08:00:00Z',
            'lmIdentityLinked': true,
          });
        }
      case ('POST', '/api/Asset/Download'):
        if (authorized()) send({'url': '/files/${q['id_asset']}', 'fileName': 'download'});
      case ('GET', final p) when p.startsWith('/files/'):
        final id = int.parse(p.substring(7));
        res.add(files[id] ?? utf8.encode('content-$id'));
      case ('PUT', '/api/Bin/editBin'):
        if (authorized()) {
          bins.singleWhere((b) => '${b['id_bin']}' == q['id_bin'])['name'] = q['new_name'];
          send(1);
        }
      case ('PUT', '/api/Bin/moveBin'):
        if (authorized()) {
          final parent = int.parse(q['id_parent_bin']!);
          for (final id in json()! as List) {
            bins.singleWhere((b) => b['id_bin'] == id)['id_parent_bin'] = parent == 0 ? null : parent;
          }
          send(1);
        }
      case ('DELETE', '/api/Bin/deleteBin'):
        if (authorized()) {
          bins.removeWhere((b) => '${b['id_bin']}' == q['id_bin']);
          send(1);
        }
      case ('POST', '/api/Asset/editAsset'):
        if (authorized()) {
          assets.singleWhere((a) => '${a['id_asset']}' == q['id_asset'])['name'] = q['new_name'];
          send(1);
        }
      case ('POST', '/api/Asset/moveAsset'):
        if (authorized()) {
          final parent = int.parse(q['id_parent_bin']!);
          for (final id in json()! as List) {
            assets.singleWhere((a) => a['id_asset'] == id)['id_parent_bin'] = parent;
          }
          send(1);
        }
      case ('POST', '/api/Asset/deleteAsset'):
        if (authorized()) {
          final ids = (json()! as List).toSet();
          deleted.addAll(assets.where((a) => ids.contains(a['id_asset'])));
          assets.removeWhere((a) => ids.contains(a['id_asset']));
          send(ids.length);
        }
      case ('POST', '/api/Asset/vectorSearchByMedia'):
        if (authorized()) {
          if (!(request.headers.contentType?.mimeType == 'multipart/form-data')) {
            send({'detail': 'Expected a form.'}, status: 415);
          } else {
            mediaSearches.add(body);
            send({'requestId': 'media-1'});
          }
        }
      case ('GET', '/api/Asset/vectorSearchJobs/media-1'):
        if (authorized()) {
          send({
            'requestId': 'media-1',
            'status': 'Completed',
            'result': {
              'totalItem': 1,
              'items': [
                {
                  'asset': assets.first,
                  'score': 0.9,
                  'segments': [
                    {'startTime': '00:00:01', 'endTime': '00:00:03', 'score': 0.9},
                  ],
                },
              ],
            },
          });
        }
      case ('GET', '/api/Social/accounts'):
        if (authorized()) {
          send([
            {'id_social_account': 5, 'platform': 'YouTube', 'display_name': 'Newsroom channel'},
          ]);
        }
      case ('POST', '/api/Social/publications'):
        if (authorized()) {
          publications.add((json()! as Map).cast<String, Object?>());
          send({'id_social_publication': 40 + publications.length, 'status': 'waiting'});
        }
      case ('GET', '/api/Social/publications/41'):
        if (authorized()) {
          send({
            'id_social_publication': 41,
            'platform': 'youtube',
            'title': 'Goal',
            'stage': 'published',
            'external_url': 'https://youtu.be/x',
          });
        }
      case ('GET', '/api/Social/assets/101/publications'):
        if (authorized()) {
          send([
            for (final (i, p) in publications.indexed)
              {'id_social_publication': 41 + i, 'platform': 'youtube', 'title': p['title'], 'stage': 'published'},
          ]);
        }
      case ('GET', '/api/Asset/getFromRecycleBin'):
        if (authorized()) send(deleted);
      case ('POST', '/api/Asset/restoreFromRecycleBin'):
        if (authorized()) {
          final ids = ((json()! as Map)['asset_list'] as List).toSet();
          assets.addAll(deleted.where((a) => ids.contains(a['id_asset'])));
          deleted.removeWhere((a) => ids.contains(a['id_asset']));
          send(ids.length);
        }
      case ('POST', '/api/Asset/deleteFromRecycleBin'):
        if (authorized()) {
          final ids = ((json()! as Map)['asset_list'] as List).cast<int>();
          if (purgeNeedsApproval && request.headers.value('X-MFA-Proof') != 'proof-ok') {
            send({'code': 'mfa_required', 'scope': 'recycle-delete', 'detail': 'Approval required.'}, status: 428);
          } else {
            purged.addAll(ids);
            deleted.removeWhere((a) => ids.contains(a['id_asset']));
            send(ids.length);
          }
        }
      case ('GET' || 'POST', final p) when mfaMissing && p.startsWith('/api/Mfa/'):
        send({'title': 'Not Found', 'status': 404}, status: 404);
      case ('POST', '/api/Mfa/setup'):
        if (authorized()) {
          if (mfaOn) {
            send({'status': 409, 'code': 'mfa_already_enabled'}, status: 409);
          } else {
            send({
              'manualEntryKey': 'JBSWY3DPEHPK3PXPJBSWY3DP',
              'otpAuthUri': 'otpauth://totp/EasyMAM:test?secret=JBSWY3DPEHPK3PXPJBSWY3DP&issuer=EasyMAM',
              'expiresAtUtc': DateTime.now().toUtc().add(const Duration(minutes: 10)).toIso8601String(),
            });
          }
        }
      case ('POST', '/api/Mfa/setup/confirm'):
        if (authorized()) {
          if ((json()! as Map)['code'] != '123456') {
            send({'code': 'mfa_invalid_code', 'detail': 'That code is not right.'}, status: 400);
          } else {
            mfaOn = true;
            send({'enabled': true, 'confirmedAtUtc': DateTime.now().toUtc().toIso8601String()});
          }
        }
      case ('GET', '/api/ApiToken/list'):
        if (authorized()) {
          final list = apiTokens;
          if (list == null) {
            send({'detail': 'Not found'}, status: 404);
          } else {
            send([
              for (final t in list) {...t}..remove('token'),
            ]);
          }
        }
      case ('POST', '/api/ApiToken/create'):
        if (authorized()) {
          final body = json()! as Map;
          final days = body['days'] as int?;
          final t = <String, Object?>{
            'id': ++_tokenIds,
            'name': body['name'],
            'scope': body['scope'],
            'createdAt': '2026-12-01T10:00:00Z',
            'expiresAt': days == null ? null : '2027-03-01T10:00:00Z',
            'lastUsedAt': null,
            'token': 'emam_${'0123456789abcdef' * 2}',
          };
          apiTokens?.add(t);
          send(t);
        }
      case ('POST', final p) when p.startsWith('/api/ApiToken/revoke/'):
        if (authorized()) {
          final id = int.parse(p.split('/').last);
          apiTokens?.removeWhere((t) => t['id'] == id);
          send(1);
        }
      case ('GET', '/api/ProjectStatistics/Get'):
        if (authorized()) {
          if (statistics == null) {
            send({'detail': 'Not found'}, status: 404);
          } else if (statisticsPreparing) {
            send({'status': 'Preparing'}, status: 202);
          } else {
            send(statistics);
          }
        }
      case ('GET', '/api/Mfa/status'):
        if (authorized()) send({'enabled': mfaOn, 'confirmedAtUtc': mfaOn ? '2026-03-01T10:00:00Z' : null});
      case ('POST', '/api/Mfa/disable'):
        if (authorized()) {
          if ((json()! as Map)['code'] != '123456') {
            send({'code': 'mfa_invalid_code', 'detail': 'That code is not right.'}, status: 400);
          } else {
            mfaOn = false;
            send(null);
          }
        }
      case ('POST', '/api/Mfa/verify'):
        if (authorized()) {
          final body = json()! as Map;
          if (body['code'] != '123456') {
            send({'code': 'mfa_invalid_code', 'detail': 'That code is not right.'}, status: 400);
          } else {
            send({'proofToken': 'proof-ok', 'scope': body['scope'], 'expiresAtUtc': '2099-01-01T00:00:00Z'});
          }
        }
      case ('POST', '/api/Asset/copyAsset'):
        if (authorized()) {
          final parent = int.parse(q['id_parent_bin']!);
          for (final id in json()! as List) {
            copies.add((id as int, parent));
            final source = assets.singleWhere((a) => a['id_asset'] == id);
            assets.add({...source, 'id_asset': 2000 + copies.length, 'id_parent_bin': parent});
          }
          send(1);
        }
      case ('PUT', '/api/Bin/copyBin'):
        if (authorized()) send(1);
      case ('GET', '/api/Bin/getBinGeneralOptions'):
        if (authorized()) {
          send({'id_fileserver': 1, 'id_backup_fileserver': 0, 'color': folderColors[int.parse(q['id_bin']!)]});
        }
      case ('PUT', '/api/Bin/updateBinGeneralOptions'):
        if (authorized()) {
          folderColors[int.parse(q['id_bin']!)] = (json()! as Map)['color'] as String?;
          send(1);
        }
      case ('GET', '/api/Bin/getTargetLocationList'):
        if (authorized()) {
          send([
            {'id_target_location': 5, 'name': 'Playout A'},
          ]);
        }
      case ('GET', '/api/Bin/GetProjectFileServerList'):
        if (authorized()) {
          send([
            {'id_fileServer': 9, 'name': 'Archive NAS'},
          ]);
        }
      case ('POST', '/api/Asset/createFileTransferJobs'):
        if (authorized()) {
          transfers.add(((json()! as List).cast<int>(), q['id_target_location'] ?? 'server:${q['id_file_server']}'));
          send(1);
        }
      case ('GET', '/api/Bin/getBinFileProcessingOptions'):
        if (authorized()) {
          send({
            'options': 0,
            'priority': 2,
            'overwrite_action': 0,
            'qc': false,
            ...?processing[int.parse(q['id_bin']!)],
          });
        }
      case ('PUT', '/api/Bin/updateBinFileProcessingOptions'):
        if (authorized()) {
          processing[int.parse(q['id_bin']!)] = (json()! as Map).cast<String, Object?>();
          send(1);
        }
      case ('GET', '/api/Bin/getBinAuthorizationList'):
        if (authorized()) {
          send([
            for (final g in folderGrants)
              if (g['id_bin'] == int.parse(q['id_bin']!)) g,
          ]);
        }
      case ('PUT', '/api/Bin/updateBinAuthorizationSettings'):
        if (authorized()) {
          for (final g in (json()! as List).cast<Map<String, Object?>>()) {
            folderGrants.removeWhere(
              (x) => x['id_bin'] == g['id_bin'] && x['id_user'] == g['id_user'] && x['id_group'] == g['id_group'],
            );
            folderGrants.add(g);
          }
          send(1);
        }
      case ('GET', '/api/Asset/getAssetVersionList'):
        if (authorized()) {
          final id = int.parse(q['id_asset']!);
          send([
            {...assets.firstWhere((a) => a['id_asset'] == id), 'name': 'v1 of $id'},
          ]);
        }
      case ('GET', '/api/Asset/getCollectionList'):
        if (authorized()) {
          send([
            {'id_asset': 7001, 'name': 'captions.srt', 'type': 'Caption', 'id_parent_bin': 10},
          ]);
        }
      case ('GET', '/api/Asset/getAssetSubtitles'):
        if (authorized()) {
          send([
            {
              'id_asset': 7001,
              'subtitleItems': [
                {'index': 1, 'start_time_ms': 0, 'end_time_ms': 1500, 'text': 'Hello there'},
                {'index': 2, 'start_time_ms': 1500, 'end_time_ms': 3000, 'text': 'General Kenobi'},
              ],
            },
          ]);
        }
      case ('POST', '/api/ProcessServerJob/getTaskList'):
        if (authorized()) {
          final body = (json()! as Map).cast<String, Object?>();
          taskQueries.add(body);
          final finished = body['completed'] == true;
          final items = finished
              ? [
                  {
                    'id_archive_job': 2,
                    'filename': 'clip1.mp4',
                    'job_type': 2,
                    'progress': 100,
                    'result': 'Succeeded',
                    'active': true,
                    'archive_server': 'proc-1',
                    'createTime': '2026-11-01T10:00:00Z',
                    'startTime': '2026-11-01T10:00:10Z',
                    'complateTime': '2026-11-01T10:05:00Z',
                    'priority': 2,
                  },
                ]
              : [
                  {
                    'id_archive_job': 1,
                    'filename': 'clip1.mp4',
                    'job_type': 2,
                    'progress': 40,
                    'result': '',
                    'active': true,
                    'archive_server': 'proc-1',
                    'createTime': '2026-11-01T10:00:00Z',
                    'startTime': '2026-11-01T10:00:10Z',
                    'priority': 2,
                  },
                  {
                    'id_archive_job': 3,
                    'filename': 'clip3.mp4',
                    'job_type': 1,
                    'progress': 0,
                    'result': '',
                    'active': true,
                    'createTime': '2026-11-01T10:01:00Z',
                    'priority': 2,
                  },
                  {
                    'id_archive_job': 5,
                    'filename': 'clip5.mp4',
                    'job_type': 7,
                    'progress': 60,
                    'result': 'Failed: unsupported codec',
                    'active': true,
                    'archive_server': 'proc-2',
                    'createTime': '2026-11-01T10:02:00Z',
                    'priority': 1,
                  },
                ];
          send({'pageIndex': 0, 'totalItem': items.length, 'items': items});
        }
      case ('POST', '/api/ProcessServerJob/updateActiveStatus'):
        if (authorized()) {
          jobActive[q['active'] == 'true'] = (json()! as List).cast<int>();
          send(1);
        }
      case ('POST', '/api/ProcessServerJob/retryArchiveJob'):
        if (authorized()) {
          retried.add(int.parse(q['id_archiveJob']!));
          send(null);
        }
      case ('POST', '/api/ProcessServerJob/Create'):
        if (authorized()) {
          createdJobs.add((json()! as Map).cast<String, Object?>());
          send(<Object?>[]);
        }
      case ('POST', '/api/AdminPanel/getHistoryList'):
        if (authorized()) {
          send({
            'pageIndex': 0,
            'totalItem': 3,
            'items': [
              {
                'id_log': 1,
                'action': 'Rename_Asset',
                'result': true,
                'description': 'clip1.mp4',
                'object_id': 'id_asset: 101',
                'date': '2026-11-01T10:00:00Z',
                'eM_User': {'name': 'Reza', 'lastname': 'H'},
              },
              {
                'id_log': 2,
                'action': 'Create_Trimpoint',
                'result': true,
                'description': 'L*AssetL*: clip3.mp4 L*TrimPointL*: Goal',
                'object_id': 'id_asset: 103',
                'date': '2026-11-01T11:00:00Z',
                'eM_User': {'username': 'sam'},
              },
              {
                'id_log': 3,
                'action': 'Delete_Asset',
                'result': false,
                'description': 'clip9.mp4',
                'date': '2026-11-01T12:00:00Z',
                'eM_User': {'name': 'Reza', 'lastname': 'H'},
              },
            ],
          });
        }
      case ('GET', '/api/Bin/getSubBinList'):
        if (authorized()) {
          final parent = int.tryParse(q['id_parent_bin'] ?? '');
          send([
            for (final b in bins)
              if (b['id_parent_bin'] == parent) b,
          ]);
        }
      case ('POST', '/api/Bin/createBinIfNotExist'):
        if (authorized()) {
          final parent = int.tryParse(q['id_parent_bin'] ?? '');
          final existing = bins.where((b) => b['name'] == q['name'] && b['id_parent_bin'] == parent).firstOrNull;
          if (existing == null) bins.add({'id_bin': 50 + bins.length, 'name': q['name'], 'id_parent_bin': parent});
          send((existing ?? bins.last)['id_bin']);
        }
      case ('POST', '/api/Asset/search'):
        if (authorized()) {
          final words = '${(json()! as Map)['searchText']}'.toLowerCase();
          textSearches.add(words);
          final found = [
            for (final a in assets)
              if ('${a['name']}'.toLowerCase().contains(words)) a,
          ];
          send({'items': found.take(40).toList(), 'totalItem': found.length});
        }
      case ('POST', '/api/Asset/getAssetList3'):
        if (authorized()) {
          final f = (json()! as Map).cast<String, Object?>();
          searches.add(f);
          searchQueries.add(q);
          final found = [
            for (final a in assets)
              if ((f['type'] == null || a['type'] == f['type']) &&
                  // Dated assets follow the date filter (the timeline's months).
                  (a['createDate'] == null ||
                      ((f['create_date_min'] == null || '${a['createDate']}'.compareTo('${f['create_date_min']}') >= 0) &&
                          (f['create_date_max'] == null ||
                              '${a['createDate']}'.compareTo('${f['create_date_max']}') <= 0))) &&
                  (f['asset_name'] == null ||
                      '${a['name']}'.toLowerCase().contains('${f['asset_name']}'.toLowerCase())))
                a,
          ];
          send({'assetList': found.take(40).toList(), 'totalCount': found.length});
        }
      case ('POST', '/api/Asset/getAssetList'):
        if (authorized()) {
          final bin = int.parse(q['id_parent_bin']!);
          final page = int.parse(q['index']!);
          final inBin = assets.where((a) => a['id_parent_bin'] == bin || (bin == 0 && topListsEverything)).toList();
          final limit = int.parse(q['limit']!);
          if (limit < 10 || limit > 100) {
            send({
              'title': 'Request validation failed.',
              'errors': {
                'limit': ['Limit must be between 10 and 100.'],
              },
            }, status: 400);
            break;
          }
          send({
            'totalCount': inBin.length,
            'pageIndex': page,
            'assetList': inBin.skip(page * limit).take(limit).toList(),
          });
        }
      case ('POST', '/api/Asset/getAsset'):
        if (authorized()) send(assets.where((a) => '${a['id_asset']}' == q['id_asset']).firstOrNull);
      case ('GET', '/api/Asset/getAssetTrimPoints'):
        if (authorized()) send(trimPoints[int.parse(q['id_asset']!)] ?? const []);
      case ('POST', '/api/Asset/addNewTrimPoint' || '/api/Asset/editTrimPoint'):
        if (authorized()) {
          final mark = Map<String, Object?>.from(json()! as Map);
          final list = trimPoints.putIfAbsent(int.parse(q['id_asset']!), () => []);
          if (path.endsWith('addNewTrimPoint')) {
            list.add({...mark, 'id_trim_point': ++_trimIds});
          } else {
            list[list.indexWhere((m) => m['id_trim_point'] == mark['id_trim_point'])] = mark;
          }
          send(null);
        }
      case ('POST', '/api/Asset/deleteTrimPoint'):
        if (authorized()) {
          for (final list in trimPoints.values) {
            list.removeWhere((m) => '${m['id_trim_point']}' == q['id_trimpoint']);
          }
          send(null);
        }
      case ('POST', '/api/FileUpload/direct-upload'):
        if (authorized()) {
          final b = json()! as Map;
          final size = b['sizeBytes'] as int;
          final id = 's${sessions.length + 1}';
          sessions[id] = {
            'name': b['assetName'],
            'bin': b['idParentBin'],
            'size': size,
            'parts': <int, String>{},
            'checks': 0,
          };
          send({
            'sessionId': id,
            'operationId': 'op-$id',
            'partSizeBytes': partSize,
            'partCount': (size / partSize).ceil(),
            'expiresAtUtc': DateTime.now().toUtc().add(const Duration(hours: 1)).toIso8601String(),
          });
        }
      case ('GET', '/api/AdminPanel/getUserList'):
        if (authorized()) send(projectUsers);
      case ('GET', '/api/AdminPanel/getGroupList'):
        if (authorized()) send(groups);
      case ('POST', '/api/AdminPanel/createGroup' || '/api/AdminPanel/editGroup'):
        if (authorized()) {
          final b = (json()! as Map).cast<String, Object?>();
          if (path.endsWith('createGroup')) {
            groups.add({...b, 'id_group': ++_ids});
          } else {
            groups[groups.indexWhere((g) => g['id_group'] == b['id_group'])] = b;
          }
          send(1);
        }
      case ('POST', '/api/AdminPanel/deleteGroup'):
        if (authorized()) {
          groups.removeWhere((g) => '${g['id_group']}' == q['id_group']);
          send(1);
        }
      case ('GET', '/api/AdminPanel/getUserGroupList'):
        if (authorized()) {
          send([
            for (final (i, (g, u)) in memberships.indexed) {'id_user_group': i + 1, 'id_group': g, 'id_user': u},
          ]);
        }
      case ('POST', '/api/AdminPanel/addUserToGroup' || '/api/AdminPanel/removeUserFromGroup'):
        if (authorized()) {
          final pair = (int.parse(q['id_group']!), int.parse(q['id_user']!));
          path.endsWith('addUserToGroup') ? memberships.add(pair) : memberships.remove(pair);
          send(1);
        }
      case ('GET', '/api/AdminPanel/getGeneralAuthorizationList'):
        if (authorized()) send(grants);
      case ('POST', '/api/AdminPanel/updateGeneralAuthorizationSettings'):
        if (authorized()) {
          for (final g in (json()! as List).cast<Map<String, Object?>>()) {
            final at = grants.indexWhere(
              (x) => g['id_group'] != null ? x['id_group'] == g['id_group'] : x['id_user'] == g['id_user'],
            );
            if (at < 0) {
              grants.add({...g, 'id_authorization': ++_ids});
            } else {
              grants[at] = {...g, 'id_authorization': grants[at]['id_authorization']};
            }
          }
          send(1);
        }
      case ('POST', '/api/AdminPanel/setInvitationMailSettings'):
        if (authorized()) {
          mailSettings = (json()! as Map).cast<String, Object?>();
          send({'passwordConfigured': '${mailSettings!['password']}'.isNotEmpty});
        }
      case ('GET', '/api/AssetMetadata/getMetadataPageList'):
        // The schema (no asset): each group with its fields.
        if (authorized()) {
          send([
            for (final g in metaGroups)
              {
                'id_metadata_group': g['id_metadata_group'],
                'title': g['name'],
                'canEdit': true,
                'metaFieldList': [
                  for (final (i, (group, field)) in metaRelations.indexed)
                    if (group == g['id_metadata_group'])
                      for (final f in metaFields.where((f) => f['id_metadata'] == field))
                        {
                          'id_metadata_group_relation': i + 1,
                          'id_metadata': f['id_metadata'],
                          'name': f['name'],
                          'metatype': f['metatype'],
                          'value': null,
                        },
                ],
              },
          ]);
        }
      case ('POST', '/api/Bin/getBinListById'):
        if (authorized()) {
          final ids = (json()! as List).toSet();
          send([
            for (final b in bins)
              if (ids.contains(b['id_bin'])) b,
          ]);
        }
      case (
        'POST',
        '/api/Asset/fingerprintSearchByMedia' ||
            '/api/Asset/fingerprintSearchByAsset' ||
            '/api/Asset/fingerprintSearchByTrimpoint',
      ):
        if (authorized()) {
          fingerprintSearches.add((path.split('/').last, q));
          final min = int.tryParse(q['minimumMatchPercent'] ?? '') ?? 0;
          send({
            'totalCount': 2,
            'pageIndex': 0,
            'assetList': [
              for (final (i, a) in assets.take(2).indexed)
                {
                  ...a,
                  'fingerprintMatches': [
                    for (final (j, percent) in [92, 74].indexed)
                      if (percent - i * 10 >= min)
                        {
                          'fingerprintId': 'fp$i$j',
                          'startPosition': '00:00:${(10 + j * 20).toString().padLeft(2, '0')}',
                          'sourceStartsTime': '00:00:0$j',
                          'sourceDurationFormatted': '00:00:05',
                          'matchPercent': percent - i * 10,
                        },
                  ],
                },
            ],
          });
        }
      case ('GET', '/api/Metadata/getMetadataList'):
        if (authorized()) send(metaFields);
      case ('POST', '/api/Metadata/addMetadata' || '/api/Metadata/editMetadata'):
        if (authorized()) {
          final b = (json()! as Map).cast<String, Object?>();
          if (path.endsWith('addMetadata')) {
            metaFields.add({...b, 'id_metadata': ++_ids});
          } else {
            metaFields[metaFields.indexWhere((f) => f['id_metadata'] == b['id_metadata'])] = b;
          }
          send(1);
        }
      case ('POST', '/api/Metadata/deleteMetadata'):
        if (authorized()) {
          metaFields.removeWhere((f) => '${f['id_metadata']}' == q['id_metadata']);
          send(1);
        }
      case ('POST', '/api/Metadata/addMetadataListItem' || '/api/Metadata/removeMetadataListItem'):
        if (authorized()) {
          final items = metaItems.putIfAbsent(int.parse(q['id_metadata']!), () => []);
          path.endsWith('addMetadataListItem') ? items.add(q['item']!) : items.remove(q['item']);
          send(1);
        }
      case ('GET', '/api/Metadata/getMetadataItemList'):
        if (authorized()) send(metaItems[int.tryParse(q['id_metadata'] ?? '')] ?? const <String>[]);
      case ('GET', '/api/Metadata/getMetadataGroupList'):
        if (authorized()) send(metaGroups);
      case ('GET', '/api/Metadata/getMetadataGroupRelations'):
        if (authorized()) {
          send([
            for (final (i, (g, f)) in metaRelations.indexed)
              {'id_metadata_group_relation': i + 1, 'id_metadata_group': g, 'id_metadata': f},
          ]);
        }
      case ('POST', '/api/Metadata/addMetadataGroup' || '/api/Metadata/editMetadataGroup'):
        if (authorized()) {
          final b = (json()! as Map).cast<String, Object?>();
          if (path.endsWith('addMetadataGroup')) {
            metaGroups.add({...b, 'id_metadata_group': ++_ids});
          } else {
            metaGroups[metaGroups.indexWhere((g) => g['id_metadata_group'] == b['id_metadata_group'])] = b;
          }
          send(1);
        }
      case ('POST', '/api/Metadata/deleteMetadataGroup'):
        if (authorized()) {
          metaGroups.removeWhere((g) => '${g['id_metadata_group']}' == q['id_metadata_group']);
          send(1);
        }
      case ('POST', '/api/Metadata/addMetadataToGroup' || '/api/Metadata/removeMetadataFromGroup'):
        if (authorized()) {
          final pair = (int.parse(q['id_metadata_group']!), int.parse(q['id_metadata']!));
          path.endsWith('addMetadataToGroup') ? metaRelations.add(pair) : metaRelations.remove(pair);
          send(1);
        }
      case ('GET', '/api/Metadata/getSupportedFormats'):
        if (authorized()) send(formats);
      case ('POST', '/api/Metadata/addSupportedFormat'):
        if (authorized()) {
          formats.add({...(json()! as Map).cast<String, Object?>(), 'id_format': ++_ids});
          send(1);
        }
      case ('POST', '/api/Metadata/deleteSupportedFormat'):
        if (authorized()) {
          formats.removeWhere((f) => '${f['id_format']}' == q['id_format']);
          send(1);
        }
      case ('GET', '/api/Transcode/getTranscodePresetList'):
        if (authorized()) send(presets);
      case ('POST', '/api/Transcode/addTranscodePreset' || '/api/Transcode/editTranscodePreset'):
        if (authorized()) {
          final b = (json()! as Map).cast<String, Object?>();
          if (path.endsWith('addTranscodePreset')) {
            presets.add({...b, 'id_transcode_preset': ++_ids});
          } else {
            presets[presets.indexWhere((p) => p['id_transcode_preset'] == b['id_transcode_preset'])] = b;
          }
          send(1);
        }
      case ('POST', '/api/Transcode/deleteTranscodePreset'):
        if (authorized()) {
          presets.removeWhere((p) => '${p['id_transcode_preset']}' == q['id_transcode_preset']);
          send(1);
        }
      case ('PUT', final p) when p.startsWith('/storage/'):
        stored[p] = utf8.encode(body);
        res.headers.set('etag', '"${p.hashCode}"');
      // Find | Work (ws1): an asset's tags.
      case ('GET', '/api/AssetMetadata/getAssetTagList'):
        if (authorized()) send(assetTags[int.parse(q['id_asset']!)] ?? const []);
      case ('POST', '/api/AssetMetadata/addAssetTag'):
        if (authorized()) {
          final id = ++_tagIds + 1;
          assetTags.putIfAbsent(int.parse(q['id_asset']!), () => []).add({'id_tag': id, 'value': q['tag_string']});
          send(id);
        }
      case ('POST', '/api/AssetMetadata/deleteAssetTag'):
        if (authorized()) {
          for (final list in assetTags.values) {
            list.removeWhere((t) => '${t['id_tag']}' == q['id_tag']);
          }
          send(1);
        }
      default:
        final part = RegExp(r'^/api/FileUpload/direct-upload/([^/]+)/parts/(\d+)$').firstMatch(path);
        final complete = RegExp(r'^/api/FileUpload/direct-upload/([^/]+)/complete$').firstMatch(path);
        final abort = RegExp(r'^/api/FileUpload/direct-upload/([^/]+)$').firstMatch(path);
        if (part != null && request.method == 'GET' && authorized()) {
          send({
            'partNumber': int.parse(part[2]!),
            'uploadUrl': '$url/storage/${part[1]}/${part[2]}',
            'expiresAtUtc': '2099-01-01T00:00:00Z',
          });
        } else if (complete != null && authorized()) {
          final s = sessions[complete[1]]!;
          s['completed'] = ((json()! as Map)['parts'] as List).length;
          send({'status': 'accepted'});
        } else if (abort != null && request.method == 'DELETE') {
          sessions[abort[1]]?['aborted'] = true;
          send({});
        } else if (path == '/api/FileUpload/GetUploadSecurityStatus' && authorized()) {
          final s = sessions[q['operationId']!.substring(3)]!;
          final checks = (s['checks'] as int) + 1;
          s['checks'] = checks;
          final done = checks >= checksUntilDone;
          final id = 900 + sessions.keys.toList().indexOf(q['operationId']!.substring(3)) + 1;
          if (checks == checksUntilDone) {
            assets.add({
              'id_asset': id,
              'name': s['name'],
              'type': 'Video',
              'id_parent_bin': s['bin'],
              'file_size': s['size'],
            });
            final session = q['operationId']!.substring(3);
            files[id] = [
              for (var n = 1; stored.containsKey('/storage/$session/$n'); n++) ...stored['/storage/$session/$n']!,
            ];
          }
          send({
            'operationId': q['operationId'],
            'status': done ? 'Completed' : 'Scanning',
            'fileName': s['name'],
            'canRetry': false,
            'canCancel': !done,
            if (done) 'assetId': id,
          });
        } else if (!res.headers.contentType.toString().contains('json')) {
          send({'detail': 'not found'}, status: 404);
        }
    }
    await res.close();
  }

  // ---- bookmarks and shared links (WS6) ------------------------------------------------------

  /// Whether the server keeps bookmarks (`UserFavorite/*`); off, it answers 404 as older ones.
  bool favoritesApi = false;

  /// Bookmarks: `a:<id_asset>` / `b:<id_bin>` → when added.
  final favorites = <String, String>{};

  /// Shared links as the server lists them (with their token).
  final shareLinks = <Map<String, Object?>>[];

  /// People links can be shared with (`Shared/recipients`).
  final shareRecipients = <Map<String, Object?>>[
    {'idGlobalUser': 101, 'name': 'Alice', 'lastname': 'Martin', 'email': 'alice@example.com', 'username': 'alice'},
    {'idGlobalUser': 102, 'name': 'Bob', 'lastname': 'Chen', 'email': 'bob@example.com', 'username': 'bob'},
  ];

  bool _ws6(
    String method,
    String path,
    Map<String, String> q,
    Object? Function() json,
    void Function(Object? data, {int status}) send,
    bool Function() authorized,
  ) {
    if (path.startsWith('/api/UserFavorite/')) {
      if (!favoritesApi) {
        send({'detail': 'Not found'}, status: 404);
        return true;
      }
      if (!authorized()) return true;
      final b = (json() as Map?)?.cast<String, Object?>() ?? const {};
      String key() => b['id_asset'] != null ? 'a:${b['id_asset']}' : 'b:${b['id_bin']}';
      switch (path) {
        case '/api/UserFavorite/Add':
          favorites[key()] = DateTime.now().toUtc().toIso8601String();
          send({});
        case '/api/UserFavorite/Delete':
          favorites.remove(key());
          send({});
        default:
          final text = '${b['SearchText'] ?? ''}'.toLowerCase();
          final items = [
            for (final MapEntry(:key, :value) in favorites.entries)
              if (key.startsWith('a:'))
                {
                  'id_user_favorite': key.hashCode,
                  'id_asset': int.parse(key.substring(2)),
                  'name': assets.firstWhere((a) => '${a['id_asset']}' == key.substring(2), orElse: () => {})['name'] ?? '',
                  'type': 'Video',
                  'created_at': value,
                }
              else
                {
                  'id_user_favorite': key.hashCode,
                  'id_bin': int.parse(key.substring(2)),
                  'name': bins.firstWhere((x) => '${x['id_bin']}' == key.substring(2), orElse: () => {})['name'] ?? '',
                  'type': 'Bin',
                  'created_at': value,
                },
          ].where((i) => '${i['name']}'.toLowerCase().contains(text)).toList();
          send({'pageIndex': b['PageIndex'] ?? 0, 'totalItem': items.length, 'items': items});
      }
      return true;
    }
    if (path == '/api/Shared/list' && method == 'GET') {
      if (authorized()) send([for (final l in shareLinks) {...l}..remove('token')]);
      return true;
    }
    if (path == '/api/Shared/recipients' && method == 'GET') {
      if (authorized()) {
        final text = (q['search'] ?? '').toLowerCase();
        send([
          for (final r in shareRecipients)
            if (r.values.any((v) => '$v'.toLowerCase().contains(text))) r,
        ]);
      }
      return true;
    }
    if (path == '/api/Shared/create' && method == 'POST') {
      if (!authorized()) return true;
      final b = (json()! as Map).cast<String, Object?>();
      final id = shareLinks.length + 1;
      final link = <String, Object?>{
        'idSharedLink': id,
        'token': '$id.token$id',
        'accessType': b['accessType'] ?? 'Public',
        'recipientGlobalUserIds': b['recipientGlobalUserIds'] ?? const <int>[],
        'targetType': b['idBin'] != null ? 'Folder' : 'Asset',
        'idAsset': b['idAsset'],
        'idBin': b['idBin'],
        'targetName': 'clip1.mp4',
        'allowDownload': b['allowDownload'] ?? false,
        'revoked': false,
        'policyVersion': 1,
        'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
        'expiresAtUtc': b['expiresAtUtc'],
        'playbackSessionCount': 0,
        'downloadCount': 0,
        'maxPlaybackSessions': b['maxPlaybackSessions'],
        'maxDownloads': b['maxDownloads'],
        'description': b['description'],
      };
      shareLinks.add(link);
      send({...link, 'publicUrl': '/share/1/$id.token$id'}..remove('token'));
      return true;
    }
    final public = RegExp(r'^/api/Shared/public/([^/]+)(.*)$').firstMatch(path);
    if (public != null) {
      final link = shareLinks.where((l) => l['token'] == Uri.decodeComponent(public[1]!)).firstOrNull;
      if (link == null || link['revoked'] == true) {
        send({'code': 'share_unavailable'}, status: 404);
      } else if (DateTime.parse('${link['expiresAtUtc']}').isBefore(DateTime.now())) {
        send({'code': 'shared_link_expired'}, status: 410);
      } else if (link['accessType'] == 'SelectedUsers' && !authorized()) {
        // (authorized() answered 401.)
      } else {
        send({
          'targetType': link['targetType'],
          'idAsset': link['idAsset'],
          'idBin': link['idBin'],
          'accessType': link['accessType'],
          'targetName': link['targetName'],
          'assetType': 'Video',
          'duration': 65000,
          'expiresAtUtc': link['expiresAtUtc'],
          'playbackMode': 'Progressive',
          'canPlay': true,
          'canDownload': link['allowDownload'],
          'thumbnailUrl': null,
        });
      }
      return true;
    }
    return false;
  }

  // ---- face recognition (WS4) ----------------------------------------------------------------

  /// Whether `Face/capabilities` answers (the module is on).
  bool faceEnabled = true;

  /// Person cards (`id_person`, `name`).
  final persons = <Map<String, Object?>>[
    {'id_person': 1, 'name': 'Maya Torres'},
    {'id_person': 2, 'name': 'Daniel Okafor'},
    {'id_person': 50, 'name': null},
  ];

  /// Faces: who they are on ([id_person], null for nobody yet) and where.
  final faces = <Map<String, Object?>>[
    for (var i = 0; i < 8; i++)
      {
        'id_file_face': 900 + i,
        'id_file': 300 + i ~/ 2,
        'id_asset': 101 + i ~/ 2,
        'name': 'clip${1 + i ~/ 2}.mp4',
        'start_ms': 1000 * i,
        'end_ms': 1000 * i + 800,
        'quality': 100 + i,
        'id_person': i < 2 ? 1 : (i < 3 ? 2 : (i == 3 ? 50 : null)),
      },
  ];
  final faceFiles = <Map<String, Object?>>[
    {'id_file': 300, 'filename': 'clip1.mp4', 'type': 'Video', 'completed': true},
    {'id_file': 301, 'filename': 'clip2.mp4', 'type': 'Video', 'completed': false, 'state': null},
    {'id_file': 302, 'filename': 'clip3.mp4', 'type': 'Video', 'completed': false, 'state': 'Failed', 'job_id': 7},
  ];
  final faceJobs = <Map<String, Object?>>[
    {'id_archive_job': 7, 'id_file': 302, 'name': 'clip3.mp4', 'state': 'Failed', 'progress': 0},
  ];

  /// Face calls made (method and path under the API), for checks.
  final faceCalls = <String>[];

  void _face(
    String method,
    String ep,
    Map<String, String> q,
    Object? Function() json,
    void Function(Object? data, {int status}) send,
  ) {
    faceCalls.add('$method $ep');
    Map<String, Object?> view(Map<String, Object?> f) {
      final p = persons.where((x) => x['id_person'] == f['id_person']).firstOrNull;
      return {...f, 'person_name': p?['name'], 'match_status': f['id_person'] == null ? null : 'confirmed'};
    }

    Map<String, Object?> personView(Map<String, Object?> p) {
      final mine = faces.where((f) => f['id_person'] == p['id_person']).toList();
      return {
        ...p,
        'is_labelled': p['name'] != null,
        'media_count': {for (final f in mine) f['id_file']}.length,
        'video_count': {for (final f in mine) f['id_file']}.length,
        'thumbnail_face_id': mine.isEmpty ? null : mine.first['id_file_face'],
      };
    }

    Map<String, Object?> page(List<Map<String, Object?>> all) {
      final offset = int.tryParse(q['offset'] ?? '') ?? 0;
      final limit = int.tryParse(q['limit'] ?? '') ?? 30;
      return {'total': all.length, 'items': all.skip(offset).take(limit).toList()};
    }

    final m = RegExp(r'^Face/(persons|faces|jobs)/(\d+)(?:/(\w+))?$').firstMatch(ep);
    if (!faceEnabled) {
      send({'code': 'face_disabled', 'detail': 'Face recognition is off.'}, status: 409);
    } else if (ep == 'Face/capabilities') {
      send({'enabled': true});
    } else if (ep == 'Face/persons' && method == 'GET') {
      final name = (q['q'] ?? '').toLowerCase();
      send(page([
        for (final p in persons)
          if (name.isEmpty || '${p['name'] ?? ''}'.toLowerCase().contains(name)) personView(p),
      ]));
    } else if (ep == 'Face/faces' && method == 'GET') {
      final media = (q['asset_name'] ?? '').toLowerCase();
      send(page([
        for (final f in faces)
          if ((q['unassigned'] != 'true' || f['id_person'] == null) &&
              (q['person_id'] == null || '${f['id_person']}' == q['person_id']) &&
              (q['file_id'] == null || '${f['id_file']}' == q['file_id']) &&
              (media.isEmpty || '${f['name']}'.toLowerCase().contains(media)))
            view(f),
      ]));
    } else if (ep == 'Face/faces/assign') {
      final body = (json()! as Map).cast<String, Object?>();
      var pid = body['personId'] as int?;
      if (pid == null) {
        pid = 100 + persons.length;
        persons.add({'id_person': pid, 'name': body['name']});
      }
      for (final f in faces) {
        if ((body['faceIds']! as List).contains(f['id_file_face'])) f['id_person'] = pid;
      }
      send({'person_id': pid});
    } else if (ep == 'Face/files') {
      send(page(faceFiles));
    } else if (ep == 'Face/jobs' && method == 'GET') {
      send(page(faceJobs));
    } else if (ep == 'Face/jobs' && method == 'POST') {
      final ids = ((json()! as Map)['fileIds']! as List).cast<int>();
      for (final f in faceFiles) {
        if (ids.contains(f['id_file'])) f['state'] = 'Pending';
      }
      send({'job_ids': [for (final id in ids) 8000 + id]});
    } else if (m != null && m[1] == 'persons' && method == 'PATCH') {
      persons.firstWhere((p) => '${p['id_person']}' == m[2])['name'] = (json()! as Map)['name'];
      send({});
    } else if (m != null && m[1] == 'persons' && m[3] == 'merge') {
      final target = (json()! as Map)['targetPersonId'];
      for (final f in faces) {
        if ('${f['id_person']}' == m[2]) f['id_person'] = target;
      }
      persons.removeWhere((p) => '${p['id_person']}' == m[2]);
      send({});
    } else if (m != null && m[1] == 'persons' && m[3] == 'search') {
      send({'items': [for (final f in faces) if (f['id_person'] == null) view(f)], 'persons': <Object?>[]});
    } else if (m != null && m[1] == 'faces' && m[3] == 'similar') {
      send({
        'items': [for (final f in faces) if (f['id_person'] == null) view(f)],
        'persons': [
          {'id_person': 1, 'name': 'Maya Torres', 'similarity': 0.78},
        ],
      });
    } else if (m != null && m[1] == 'faces' && m[3] == 'review') {
      final action = (json()! as Map)['action'];
      final f = faces.firstWhere((x) => '${x['id_file_face']}' == m[2]);
      if (action == 'reject') f['id_person'] = null;
      send({});
    } else if (m != null && m[1] == 'jobs' && m[3] == 'retry') {
      send({});
    } else {
      send({'code': 'not_found', 'detail': 'No such face call.'}, status: 404);
    }
  }
}

// ---- bulk tools: tags and an asset's metadata values -----------------------------------------

/// What the bulk tools change: each asset's tags and metadata values.
class FakeBulkData {
  FakeBulkData(this.tags);

  /// Asset id → its tags (`id_tag`, `id_asset`, `value`): the fake server's own [FakeCloud.assetTags].
  final Map<int, List<Map<String, Object?>>> tags;

  /// Asset id → metadata values by field (relation id).
  final values = <int, Map<int, Object?>>{};

  /// Assets whose metadata may not be changed (pages answer `canEdit: false`).
  final readOnly = <int>{};

  /// Metadata pages saved: the asset and the body.
  final saved = <(int, Map<String, Object?>)>[];
  var _nextTag = 5000;

  void tag(int asset, String value) =>
      tags.putIfAbsent(asset, () => []).add({'id_tag': ++_nextTag, 'id_asset': asset, 'value': value});

  List<String> tagsOf(int asset) => [for (final t in tags[asset] ?? const <Map<String, Object?>>[]) '${t['value']}'];
}

final _bulkData = Expando<FakeBulkData>();

extension FakeCloudBulk on FakeCloud {
  FakeBulkData get bulk => _bulkData[this] ??= FakeBulkData(assetTags);

  /// The metadata schema with [asset]'s values.
  List<Map<String, Object?>> _pagesOf(int asset) => [
    for (final g in metaGroups)
      {
        'id_metadata_group': g['id_metadata_group'],
        'title': g['name'],
        'canEdit': !bulk.readOnly.contains(asset),
        'metaFieldList': [
          for (final (i, (group, field)) in metaRelations.indexed)
            if (group == g['id_metadata_group'])
              for (final f in metaFields.where((f) => f['id_metadata'] == field))
                {
                  'id_metadata_group_relation': i + 1,
                  'id_metadata': f['id_metadata'],
                  'name': f['name'],
                  'metatype': f['metatype'],
                  'value': bulk.values[asset]?[i + 1],
                },
        ],
      },
  ];

  /// Answers the bulk tools' calls; false for any other.
  bool handleBulk(
    String method,
    String path,
    Map<String, String> q,
    Object? Function() json,
    void Function(Object? data, {int status}) send,
    bool Function() authorized,
  ) {
    final asset = int.tryParse(q['id_asset'] ?? '');
    switch ((method, path)) {
      case ('GET', '/api/AssetMetadata/getAssetTagList'):
        if (authorized()) send(bulk.tags[asset] ?? const []);
      case ('POST', '/api/AssetMetadata/addAssetTag'):
        if (authorized()) {
          bulk.tag(asset!, q['tag_string']!);
          send(bulk.tags[asset]!.last['id_tag']);
        }
      case ('POST', '/api/AssetMetadata/deleteAssetTag'):
        if (authorized()) {
          for (final list in bulk.tags.values) {
            list.removeWhere((t) => '${t['id_tag']}' == q['id_tag']);
          }
          send(1);
        }
      case ('GET', '/api/AssetMetadata/getMetadataPageList') when asset != null:
        if (authorized()) send(_pagesOf(asset));
      case ('POST', '/api/AssetMetadata/updateAssetMetadata'):
        if (authorized()) {
          final b = (json()! as Map).cast<String, Object?>();
          bulk.saved.add((asset!, b));
          final values = bulk.values.putIfAbsent(asset, () => {});
          for (final f in (b['metaFieldList']! as List).cast<Map<String, Object?>>()) {
            values[f['id_metadata_group_relation']! as int] = f['value'];
          }
          send(1);
        }
      case ('POST', '/api/Asset/getAssetList3') when (json() as Map?)?['tag'] != null:
        // As the server: the tag filter matches parts of tags ("news" finds "breaking news").
        if (authorized()) {
          final f = (json()! as Map).cast<String, Object?>();
          searches.add(f);
          searchQueries.add(q);
          final words = '${f['tag']}'.toLowerCase();
          final found = [
            for (final a in assets)
              if (bulk.tagsOf(a['id_asset']! as int).any((t) => t.toLowerCase().contains(words))) a,
          ];
          final limit = int.parse(q['limit'] ?? '40');
          final index = int.parse(q['index'] ?? '0');
          send({'assetList': found.skip(index * limit).take(limit).toList(), 'totalCount': found.length});
        }
      default:
        return false;
    }
    return true;
  }
}
