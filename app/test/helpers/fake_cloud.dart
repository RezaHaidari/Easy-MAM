import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

  /// As the real server: the top's file list has every file of the project.
  bool topListsEverything = false;

  /// Asset id → its content (downloads); assets sent to the recycle bin.
  final files = <int, List<int>>{};
  final deleted = <Map<String, Object?>>[];

  /// Permanent deletion asks for an authenticator approval first (428 mfa_required).
  bool purgeNeedsApproval = true;
  final purged = <int>[];
  final copies = <(int, int)>[];
  final createdJobs = <Map<String, Object?>>[];
  final folderColors = <int, String?>{};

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
        'storageMode': 'ObjectStorage',
      },
    };
  }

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
        if (authorized()) send({'status': 'ok', 'endSessionUrl': null});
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
        if (authorized()) send({'status': 'Active', 'expiresAt': '2027-01-31T00:00:00Z', 'lmIdentityLinked': true});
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
      case ('GET', '/api/Mfa/status'):
        if (authorized()) send({'enabled': true});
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
          final finished = (json()! as Map)['completed'] == true;
          send({
            'pageIndex': 0,
            'totalItem': 1,
            'items': [
              {
                'id_archive_job': finished ? 2 : 1,
                'filename': 'clip1.mp4',
                'job_type': 2,
                'progress': finished ? 100 : 40,
                'result': finished ? 'Succeeded' : '',
                'active': true,
                'createTime': '2026-11-01T10:00:00Z',
                if (finished) 'complateTime': '2026-11-01T10:05:00Z',
              },
            ],
          });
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
            'totalItem': 1,
            'items': [
              {
                'id_log': 1,
                'action': 'Rename_Asset',
                'result': true,
                'description': 'clip1.mp4',
                'date': '2026-11-01T10:00:00Z',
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
      case ('PUT', final p) when p.startsWith('/storage/'):
        stored[p] = utf8.encode(body);
        res.headers.set('etag', '"${p.hashCode}"');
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
}
