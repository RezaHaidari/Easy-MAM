import 'dart:async';
import 'dart:math' as math;

import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_client.dart';
import 'cloud_models.dart';

/// The rest of what the web app does with Easy MAM Cloud: copying, folder colours, the
/// recycle bin (with authenticator approval), versions, collections and captions,
/// processing jobs, the activity history and exports of trims.
extension CloudMore on CloudApi {
  // ---- copy and folders ------------------------------------------------------------------

  Future<void> copyAssets(List<int> ids, int bin) =>
      client.post('Asset/copyAsset', query: {'id_parent_bin': bin}, body: ids);

  Future<void> copyBins(List<int> ids, int parent) =>
      client.put('Bin/copyBin', query: {'id_parent_bin': parent}, body: ids);

  /// Folders by id, with their names (for paths and pickers).
  Future<List<CloudBin>> binsById(List<int> ids) async {
    if (ids.isEmpty) return const [];
    return [
      for (final b in asJsonList(await client.post('Bin/getBinListById', body: ids))) CloudBin.fromJson(asJsonMap(b)),
    ];
  }

  /// A folder's general options (its colour among them), as the server keeps them.
  Future<JsonMap> folderGeneral(int bin) async =>
      asJsonMap(await client.get('Bin/getBinGeneralOptions', query: {'id_bin': bin}));

  /// Sets a folder's colour (`#rrggbb`, or null for the default), keeping its other options.
  Future<void> setFolderColor(int bin, String? color) async {
    final general = {...await folderGeneral(bin)};
    if (color == null) {
      general.remove('color');
    } else {
      general['color'] = color;
    }
    await client.put('Bin/updateBinGeneralOptions', query: {'id_bin': bin}, body: general);
  }

  // ---- recycle bin -----------------------------------------------------------------------

  Future<List<CloudAsset>> recycleBin() async => [
    for (final a in asJsonList(await client.get('Asset/getFromRecycleBin'))) CloudAsset.fromJson(asJsonMap(a)),
  ];

  /// The recycle bin with what the list shows: the type ("Bin" for folders), when it was
  /// deleted and by whom.
  Future<List<RecycleItem>> recycleItems() async => [
    for (final a in asJsonList(await client.get('Asset/getFromRecycleBin'))) RecycleItem.fromJson(asJsonMap(a)),
  ];

  Future<void> restore(List<int> assets, {List<int> bins = const []}) =>
      client.post('Asset/restoreFromRecycleBin', body: {'asset_list': assets, 'bin_list': bins});

  /// Deletes for good. A server that wants approval answers with [CloudException.mfaRequired]
  /// and its scope; send again with the [proof] from [mfaVerify].
  Future<void> purge(List<int> assets, {List<int> bins = const [], String? proof}) => client.post(
    'Asset/deleteFromRecycleBin',
    body: {'asset_list': assets, 'bin_list': bins},
    headers: {'X-MFA-Proof': ?proof},
  );

  // ---- authenticator approval (MFA) --------------------------------------------------------

  Future<bool> mfaEnabled() async => asJsonMap(await client.get('Mfa/status'))['enabled'] == true;

  /// The signed-in user's authenticator: on (since when) or off.
  Future<({bool enabled, DateTime? since})> mfaStatus() async {
    final j = asJsonMap(await client.get('Mfa/status'));
    return (enabled: j['enabled'] == true, since: DateTime.tryParse('${j['confirmedAtUtc'] ?? ''}'));
  }

  /// Turns the authenticator off; the server asks for a current [code].
  Future<void> mfaDisable(String code) => client.post('Mfa/disable', body: {'code': code.trim()});

  /// Starts enrolling an authenticator app: the key to type and the otpauth:// link (QR).
  Future<({String key, String uri})> mfaSetup() async {
    final j = asJsonMap(await client.post('Mfa/setup'));
    return (key: '${j['manualEntryKey'] ?? ''}', uri: '${j['otpAuthUri'] ?? ''}');
  }

  Future<void> mfaConfirm(String code) => client.post('Mfa/setup/confirm', body: {'code': code.trim()});

  /// A single-use proof that the user approved [scope] with a current [code].
  Future<String> mfaVerify(String code, String scope) async {
    final j = asJsonMap(await client.post('Mfa/verify', body: {'code': code.trim(), 'scope': scope}));
    final proof = '${j['proofToken'] ?? ''}';
    if (proof.isEmpty || j['scope'] != scope) throw const CloudException('The approval is not valid. Try again.');
    return proof;
  }

  // ---- versions, collections and captions -------------------------------------------------

  Future<List<CloudAsset>> versions(int asset) async => [
    for (final a in asJsonList(await client.get('Asset/getAssetVersionList', query: {'id_asset': asset})))
      CloudAsset.fromJson(asJsonMap(a)),
  ];

  /// The files that belong with [asset] (captions, other parts …).
  Future<List<CloudAsset>> collection(int asset) async => [
    for (final a in asJsonList(await client.get('Asset/getCollectionList', query: {'id_collection': asset})))
      if (asJsonMap(a)['type'] != 'Bin') CloudAsset.fromJson(asJsonMap(a)),
  ];

  /// Every caption track of [asset] with its lines.
  Future<List<CaptionTrack>> captions(int asset) async => [
    for (final t in asJsonList(await client.get('Asset/getAssetSubtitles', query: {'id_asset': asset})))
      CaptionTrack.fromJson(asJsonMap(t)),
  ];

  Future<void> setClosedCaption(int asset, bool closedCaption) =>
      client.post('Asset/setAssetClosedCaption', query: {'id_asset': asset, 'isClosedCaption': closedCaption});

  /// 0: related to the asset, 1: a part of it (with its [part] number); [language] of captions.
  Future<void> editCollectionProperties(int asset, {required int type, int? part, String? language}) => client.post(
    'Asset/editCollectionProperies',
    query: {'id_asset': asset, 'collection_type': type, 'partition_order': ?part, 'language': ?language},
  );

  // ---- processing jobs and history --------------------------------------------------------

  /// The project's processing jobs: waiting and running, or [finished] ones (newest window).
  /// Up to 1000 jobs, created between [from] and [to] when given.
  Future<List<CloudJob>> jobs({bool finished = false, DateTime? from, DateTime? to}) async {
    final out = <CloudJob>[];
    for (var page = 0; page < 5; page++) {
      final data = asJsonMap(
        await client.post(
          'ProcessServerJob/getTaskList',
          body: {
            'pageSize': 200,
            'pageIndex': page,
            'completed': finished,
            if (from != null) 'minCreateTime': from.toUtc().toIso8601String(),
            if (to != null) 'maxCreateTime': to.toUtc().toIso8601String(),
          },
        ),
      );
      final items = asJsonList(data['items']);
      out.addAll(items.map((j) => CloudJob.fromJson(asJsonMap(j))));
      if (items.length < 200 || out.length >= ((data['totalItem'] as num?)?.toInt() ?? 0)) break;
    }
    return out;
  }

  Future<void> setJobsActive(List<int> ids, bool active) =>
      client.post('ProcessServerJob/updateActiveStatus', query: {'active': active}, body: ids);

  Future<void> retryJob(int id, {bool force = false}) =>
      client.post('ProcessServerJob/retryArchiveJob', query: {'id_archiveJob': id, 'force': force});

  /// Queues [type] jobs (see [CloudJobType]) for [files].
  Future<void> createJobs(List<int> files, CloudJobType type, {int priority = 2}) => client.post(
    'ProcessServerJob/Create',
    body: {
      'id_file_list': files,
      'job_type': type.value,
      'priority': priority,
      'id_transcode_preset': 0,
      'transcode_target_option': 0,
      'id_bin_of_transcode_target': 0,
      'schedule_start': {'ticks': 0},
      'schedule_end': {'ticks': 0},
    },
  );

  /// The project's activity log, a page at a time (newest first).
  Future<(List<CloudHistoryEntry>, bool more)> history({int page = 0, int size = 50, String? action}) async {
    final (items, total, more) = await historyPage(page: page, size: size, action: action);
    return (items, more);
  }

  /// A page of the activity log between [from] and [to]: the entries, how many there are in
  /// all, and whether more follow.
  Future<(List<CloudHistoryEntry>, int total, bool more)> historyPage({
    int page = 0,
    int size = 50,
    String? action,
    DateTime? from,
    DateTime? to,
  }) async {
    final data = asJsonMap(
      await client.post(
        'AdminPanel/getHistoryList',
        body: {
          'type': 1,
          'pageIndex': page,
          'pageSize': size,
          'date_min': ?from?.toUtc().toIso8601String(),
          'date_max': ?to?.toUtc().toIso8601String(),
          'action': ?action,
        },
      ),
    );
    final items = [for (final e in asJsonList(data['items'])) CloudHistoryEntry.fromJson(asJsonMap(e))];
    final total = (data['totalItem'] as num?)?.toInt() ?? 0;
    return (items, total, data['hasNextPage'] == true || (page + 1) * size < total);
  }

  // ---- exports of trims ------------------------------------------------------------------

  /// Renders [start]…[end] (seconds) of [asset] into an MP4 (an export job).
  Future<CloudExport> startExport(
    int asset,
    double start,
    double end, {
    required String fileName,
    bool proxy = false,
  }) async {
    final ms = (start * 1000).round();
    final j = asJsonMap(
      await client.post(
        'Export/jobs',
        query: {'id_asset': asset},
        body: {
          'source': proxy ? 'Proxy' : 'Original',
          'clientRequestId': '${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 30)}',
          'segments': [
            {'startMilliseconds': ms, 'durationMilliseconds': math.max(1, (end * 1000).round() - ms)},
          ],
          'output': {
            'container': 'mp4',
            'videoCodec': 'libx264',
            'audioCodec': 'aac',
            'cutMode': 'FrameAccurate',
            'fileName': fileName,
          },
        },
      ),
    );
    return CloudExport.fromJson(j);
  }

  Future<CloudExport> exportStatus(CloudExport job) async {
    final j = asJsonMap(await client.get(job.statusPath));
    return job.update(j);
  }

  /// A one-time address the rendered file downloads from.
  Future<String> exportDownloadUrl(CloudExport job) async =>
      '${asJsonMap(await client.post(job.downloadPath))['url'] ?? ''}';

  /// Saves the rendered file as a new asset next to its source.
  Future<int> exportAsAsset(CloudExport job, String name, {String description = ''}) async =>
      (asJsonMap(await client.post(job.assetPath, body: {'name': name, 'description': description}))['assetId'] as num?)
          ?.toInt() ??
      0;
}

/// One caption file of an asset and its lines.
/// A deleted asset or folder in the recycle bin.
class RecycleItem {
  const RecycleItem({required this.asset, required this.type, this.deletedAt, this.deletedBy = ''});

  factory RecycleItem.fromJson(JsonMap j) => RecycleItem(
    asset: CloudAsset.fromJson(j),
    type: '${j['type'] ?? ''}',
    deletedAt: DateTime.tryParse('${j['lastupdate'] ?? ''}'),
    deletedBy: '${j['updatedby'] ?? ''}',
  );

  final CloudAsset asset;

  /// The server's type: Video, Image, Audio, Document … or Bin (a folder).
  final String type;
  final DateTime? deletedAt;
  final String deletedBy;

  int get id => asset.id;
  bool get isFolder => type == 'Bin';
}

class CaptionTrack {
  const CaptionTrack({required this.asset, required this.cues});

  factory CaptionTrack.fromJson(JsonMap j) => CaptionTrack(
    asset: (j['id_asset'] as num?)?.toInt() ?? 0,
    cues: [
      for (final c in asJsonList(j['subtitleItems']))
        (
          start: ((asJsonMap(c)['start_time_ms'] as num?) ?? 0) / 1000,
          end: ((asJsonMap(c)['end_time_ms'] as num?) ?? 0) / 1000,
          text: '${asJsonMap(c)['text'] ?? ''}',
        ),
    ],
  );

  final int asset;
  final List<({double start, double end, String text})> cues;
}

/// What a processing job does (the server's numbers).
enum CloudJobType {
  thumbnail(1),
  proxy(2),
  transcode(3),
  qualityCheck(4),
  visualIndex(5),
  speechToText(6),
  fingerprint(7);

  const CloudJobType(this.value);
  final int value;

  /// The server's name of the type (the job list shows it as "Proxy Generation").
  String get serverName => const [
    'Thumbnail_Generation',
    'Proxy_Generation',
    'Transcoding',
    'Quality_Check',
    'Vector_Generation',
    'Speech_To_Text_Generation',
    'Fingerprint_Generation',
  ][value - 1];

  static CloudJobType? of(Object? v) {
    final n = v is num ? v.toInt() : int.tryParse('$v');
    if (n != null) return values.where((t) => t.value == n).firstOrNull;
    final name = '$v'.toLowerCase();
    if (name.startsWith('thumbnail')) return thumbnail;
    if (name.startsWith('proxy')) return proxy;
    if (name.startsWith('transcod')) return transcode;
    if (name.startsWith('quality')) return qualityCheck;
    if (name.startsWith('vector')) return visualIndex;
    if (name.startsWith('speech')) return speechToText;
    if (name.startsWith('fingerprint')) return fingerprint;
    return null;
  }
}

/// A job of the project's process servers.
class CloudJob {
  const CloudJob({
    required this.id,
    required this.file,
    required this.type,
    required this.typeName,
    required this.progress,
    required this.result,
    required this.active,
    this.created,
    this.finished,
    this.started,
    this.priority,
    this.server = '',
  });

  factory CloudJob.fromJson(JsonMap j) => CloudJob(
    id: (j['id_archive_job'] as num?)?.toInt() ?? 0,
    file: '${j['filename'] ?? ''}',
    type: CloudJobType.of(j['job_type']),
    typeName: '${j['job_type'] ?? ''}',
    progress: ((j['progress'] as num?) ?? 0).toDouble(),
    result: '${j['result'] ?? ''}',
    active: j['active'] != false,
    created: DateTime.tryParse('${j['createTime'] ?? ''}'),
    finished: DateTime.tryParse('${j['complateTime'] ?? ''}'),
    started: DateTime.tryParse('${j['startTime'] ?? ''}'),
    priority: (j['priority'] as num?)?.toInt(),
    server: '${j['archive_server'] ?? ''}',
  );

  final int id;
  final String file;
  final CloudJobType? type;
  final String typeName;

  /// 0–100.
  final double progress;
  final String result;
  final bool active;
  final DateTime? created;
  final DateTime? finished;
  final DateTime? started;
  final int? priority;

  /// The process server it runs on.
  final String server;

  /// The type's name as the server spells it ("Job_9" for an unknown number).
  String get typeToken => type?.serverName ?? (int.tryParse(typeName) != null ? 'Job_$typeName' : typeName);

  bool get failed => result.toLowerCase().contains('fail') || result.toLowerCase().contains('error');
  bool get done => finished != null && finished!.year > 2000;

  static DateTime? _real(DateTime? t) => t != null && t.millisecondsSinceEpoch > 86400000 ? t : null;

  /// Where it stands (the web's `jobState`).
  CloudJobState get state {
    final r = result.toLowerCase();
    if (r.contains('fail') || r.contains('cancel') || r.contains('error')) return CloudJobState.failed;
    if (r.contains('success') || r.contains('finish') || r.contains('complete')) return CloudJobState.completed;
    if (active && _real(finished) == null) return progress > 0 ? CloudJobState.active : CloudJobState.pending;
    if (_real(finished) != null) return CloudJobState.completed;
    return CloudJobState.pending;
  }

  /// Inactive without having finished.
  bool get paused => !active && _real(finished) == null && result.isEmpty;

  /// hh:mm:ss from start to completion (or [now] while running).
  String elapsed(DateTime now) {
    final start = _real(started);
    if (start == null) return '—';
    final s = ((_real(finished) ?? now).difference(start).inSeconds).clamp(0, 1 << 31);
    return [s ~/ 3600, (s % 3600) ~/ 60, s % 60].map((n) => n.toString().padLeft(2, '0')).join(':');
  }
}

enum CloudJobState { active, pending, failed, completed }

/// "Proxy_Genaration" → "Proxy Generation" (the web's `formatToken`).
String formatToken(String? value) => (value == null || value.isEmpty ? 'Unknown' : value)
    .replaceAll('Genaration', 'Generation')
    .split('_')
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(' ');

/// One line of the project's activity log.
class CloudHistoryEntry {
  const CloudHistoryEntry({
    required this.id,
    required this.action,
    required this.ok,
    required this.description,
    required this.user,
    this.date,
    this.objectId,
  });

  factory CloudHistoryEntry.fromJson(JsonMap j) {
    final u = j['eM_User'] is Map ? asJsonMap(j['eM_User']) : const <String, dynamic>{};
    final name = [u['name'], u['lastname']].where((p) => p != null && '$p'.isNotEmpty).join(' ');
    return CloudHistoryEntry(
      id: (j['id_log'] as num?)?.toInt() ?? 0,
      action: '${j['action'] ?? ''}',
      ok: j['result'] != false,
      description: '${j['description'] ?? ''}',
      user: name.isNotEmpty
          ? name
          : (u['username'] != null ? '${u['username']}' : (j['id_user'] != null ? '#${j['id_user']}' : '—')),
      date: DateTime.tryParse('${j['date'] ?? ''}'),
      objectId: j['object_id'] == null ? null : '${j['object_id']}',
    );
  }

  final int id;
  final String action;
  final bool ok;
  final String description;
  final String user;
  final DateTime? date;

  /// What it was done to ("id_asset: 101").
  final String? objectId;

  static String _clean(String v) =>
      v.replaceAllMapped(RegExp(r'L\*([^*]+)L\*'), (m) => m[1]!).replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The description as the web shows it: the object's kind, its name, and a detail.
  ({String? kind, String subject, String? detail}) get parsed {
    final markers = RegExp(r'L\*([^*]+)L\*\s*:?\s*').allMatches(description).toList();
    if (markers.isEmpty) {
      final subject = _clean(description.replaceFirst(RegExp(r'^Asset\s*:\s*', caseSensitive: false), ''));
      return (kind: null, subject: subject.isEmpty ? '—' : subject, detail: null);
    }
    final first = markers.first;
    final kind = formatToken(first[1]);
    if (markers.length > 1) {
      final second = markers[1];
      final subject = _clean(description.substring(first.end, second.start));
      return (
        kind: kind,
        subject: subject.isEmpty ? kind : subject,
        detail: '${formatToken(second[1])}: ${_clean(description.substring(second.end))}',
      );
    }
    final subject = _clean(description.substring(first.end));
    return (kind: kind, subject: subject.isEmpty ? kind : subject, detail: null);
  }

  /// The object as "Asset 101" (null when there is none).
  ({String label, String value})? get reference {
    final cleaned = _clean(objectId ?? '');
    if (cleaned.isEmpty) return null;
    final m = RegExp(r'^(.+?)\s*:\s*(.+)$').firstMatch(cleaned);
    return m == null
        ? (label: 'Object', value: cleaned)
        : (label: formatToken(m[1]!.replaceFirst(RegExp(r'^id_?', caseSensitive: false), '')), value: m[2]!.trim());
  }

  /// The asset this entry points at (not a deletion), to open it.
  int? get assetId {
    final ref = reference;
    if (ref == null || !ref.label.toLowerCase().contains('asset') || action.toLowerCase().contains('delete')) {
      return null;
    }
    return int.tryParse(ref.value);
  }

  /// "Rename_Asset" → "Rename asset".
  String get actionLabel {
    final words = action.split('_').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return action;
    return [words.first, ...words.skip(1).map((w) => w.toLowerCase())].join(' ');
  }
}

/// A trim being rendered into a file (an export job).
class CloudExport {
  const CloudExport({
    required this.id,
    required this.status,
    this.progress,
    this.error,
    this.downloadAvailable = false,
    this.assetAvailable = false,
    this.fileName,
    this.statusPath = '',
    this.downloadPath = '',
    this.assetPath = '',
  });

  /// The API path of a URL the server gave (`/api/Export/jobs/7?id_project=3` →
  /// `Export/jobs/7`; the client adds the project).
  static String _path(Object? url, String fallback) {
    final uri = Uri.tryParse('${url ?? ''}');
    final path = uri?.path ?? '';
    final i = path.indexOf('/api/');
    return i < 0 || path.isEmpty ? fallback : path.substring(i + 5);
  }

  factory CloudExport.fromJson(JsonMap j) {
    final id = (j['jobId'] as num?)?.toInt() ?? 0;
    return CloudExport(
      id: id,
      status: '${j['status'] ?? 'Queued'}',
      progress: (j['progress'] as num?)?.toDouble(),
      error: j['errorMessage'] as String?,
      downloadAvailable: j['downloadAvailable'] == true,
      assetAvailable: j['useAsAssetAvailable'] == true,
      fileName: j['outputFileName'] as String?,
      statusPath: _path(j['statusUrl'], 'Export/jobs/$id'),
      downloadPath: _path(j['downloadUrl'], 'Export/jobs/$id/download'),
      assetPath: _path(j['useAsAssetUrl'], 'Export/jobs/$id/use-as-asset'),
    );
  }

  /// This job with the status the server gave now (its addresses kept).
  CloudExport update(JsonMap j) => CloudExport(
    id: id,
    status: '${j['status'] ?? 'Queued'}',
    progress: (j['progress'] as num?)?.toDouble(),
    error: j['errorMessage'] as String?,
    downloadAvailable: j['downloadAvailable'] == true,
    assetAvailable: j['useAsAssetAvailable'] == true,
    fileName: j['outputFileName'] as String? ?? fileName,
    statusPath: statusPath,
    downloadPath: downloadPath,
    assetPath: assetPath,
  );

  final String statusPath;
  final String downloadPath;
  final String assetPath;

  final int id;
  final String status;
  final double? progress;
  final String? error;
  final bool downloadAvailable;
  final bool assetAvailable;
  final String? fileName;

  bool get finished => const {'Completed', 'Failed', 'Expired', 'Cleaned'}.contains(status);
  bool get completed => status == 'Completed';
}

/// Publishing to social networks (YouTube, Instagram, Facebook, LinkedIn, TikTok), as the
/// web app does through the server.
extension CloudSocial on CloudApi {
  /// The project's connected accounts. A server without social publishing answers 403/503.
  Future<List<SocialAccount>> socialAccounts() async => [
    for (final a in asJsonList(await client.get('Social/accounts'))) SocialAccount.fromJson(asJsonMap(a)),
  ];

  /// Starts connecting an account on [platform]: the provider's sign-in page to open.
  Future<String> connectSocial(String platform) async =>
      '${asJsonMap(await client.post('Social/accounts/connect/$platform'))['url'] ?? ''}';

  /// Reads the connected accounts again from the providers.
  Future<void> syncSocial() => client.post('Social/accounts/sync');

  /// Posts [asset] (or the part [start]…[end], seconds) to an account, now or at [scheduledAt].
  Future<int> publish({
    required int asset,
    required int account,
    required String platform,
    required String type,
    required String title,
    required String description,
    required String privacy,
    double? start,
    double? end,
    DateTime? scheduledAt,
    bool musicConfirmed = false,
  }) async {
    final body = <String, Object?>{
      'idAsset': asset,
      'idSocialAccount': account,
      'publicationType': type,
      'title': title.trim(),
      'description': description.trim(),
      'privacy': privacy,
      'segments': [
        if (start != null && end != null)
          {'startMilliseconds': (start * 1000).round(), 'durationMilliseconds': ((end - start) * 1000).round()},
      ],
      'scheduledAtUtc': ?scheduledAt?.toUtc().toIso8601String(),
      if (platform == 'tiktok') 'providerConsents': {'music_usage_confirmed': musicConfirmed},
      'clientRequestId': '${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 30)}',
    };
    final j = asJsonMap(await client.post('Social/publications', body: body));
    return (j['id_social_publication'] as num?)?.toInt() ?? 0;
  }

  Future<SocialPublication> publication(int id) async =>
      SocialPublication.fromJson(asJsonMap(await client.get('Social/publications/$id')));

  /// Where [asset] has been posted.
  Future<List<SocialPublication>> publicationsOf(int asset) async => [
    for (final p in asJsonList(await client.get('Social/assets/$asset/publications')))
      SocialPublication.fromJson(asJsonMap(p)),
  ];
}

/// A connected social account.
class SocialAccount {
  const SocialAccount({required this.id, required this.platform, required this.name});

  factory SocialAccount.fromJson(JsonMap j) => SocialAccount(
    id: (j['id_social_account'] as num?)?.toInt() ?? 0,
    platform: '${j['platform'] ?? ''}'.toLowerCase(),
    name: '${j['display_name'] ?? j['platform'] ?? ''}',
  );

  final int id;

  /// youtube, instagram, facebook, linkedin, tiktok.
  final String platform;
  final String name;
}

/// A post (being) made to a social network.
class SocialPublication {
  const SocialPublication({
    required this.id,
    required this.platform,
    required this.title,
    required this.stage,
    this.url,
    this.error,
    this.at,
  });

  factory SocialPublication.fromJson(JsonMap j) => SocialPublication(
    id: (j['id_social_publication'] as num?)?.toInt() ?? 0,
    platform: '${j['platform'] ?? ''}'.toLowerCase(),
    title: '${j['title'] ?? ''}',
    stage: '${j['stage'] ?? j['status'] ?? 'waiting'}'.toLowerCase(),
    url: j['external_url'] as String?,
    error: j['error_message'] as String?,
    at: DateTime.tryParse('${j['published_at_utc'] ?? j['created_at_utc'] ?? ''}'),
  );

  final int id;
  final String platform;
  final String title;

  /// waiting, exporting, transcoding, uploading…, scheduled, published, failed.
  final String stage;
  final String? url;
  final String? error;
  final DateTime? at;

  bool get finished => stage == 'published' || stage == 'failed' || stage == 'scheduled';
  bool get failed => stage == 'failed';
}

/// What each network takes: post types and visibility.
const socialPlatforms = <String, ({String label, List<String> types, List<String> privacy, int textLimit})>{
  'youtube': (label: 'YouTube', types: ['video', 'short'], privacy: ['public', 'unlisted', 'private'], textLimit: 5000),
  'instagram': (label: 'Instagram', types: ['reel'], privacy: ['public'], textLimit: 2200),
  'facebook': (label: 'Facebook', types: ['video', 'reel'], privacy: ['public'], textLimit: 5000),
  'linkedin': (label: 'LinkedIn', types: ['video'], privacy: ['public'], textLimit: 3000),
  'tiktok': (
    label: 'TikTok',
    types: ['video'],
    privacy: ['public', 'friends', 'followers', 'private'],
    textLimit: 2200,
  ),
};
