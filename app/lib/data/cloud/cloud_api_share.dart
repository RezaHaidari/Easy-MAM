import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_client.dart';

/// Shared links (`Shared/list|create|update|revoke|rotate|recipients`, the web's
/// `lib/share/api.ts` and `contracts.ts`): time-limited links to an asset or a folder, with
/// optional download rights and usage limits. A link is for anyone who has it (`Public`) or only
/// for chosen people (`SelectedUsers`), who sign in to open it.
extension CloudShareApi on CloudApi {
  /// Every link of the project. The list does not carry a link's address (only creation and
  /// rotation do): `features/cloud/widgets/cloud_share.dart` keeps the ones made here.
  Future<List<ShareLink>> shareLinks() async => [
    for (final l in asJsonList(await client.get('Shared/list'))) ShareLink.fromJson(asJsonMap(l)),
  ];

  Future<ShareLink> createShareLink(ShareTarget target, ShareLinkPolicy policy) async => _withUrl(
    ShareLink.fromJson(
      asJsonMap(
        await client.post(
          'Shared/create',
          body: {...policy.toJson(), if (target.folder) 'idBin': target.id else 'idAsset': target.id},
        ),
      ),
    ),
  );

  /// The audience is always sent explicitly, so the server never keeps an old one by omission.
  Future<void> updateShareLink(int linkId, ShareLinkPolicy policy) =>
      client.post('Shared/update/$linkId', body: policy.toJson());

  Future<void> revokeShareLink(int linkId) => client.post('Shared/revoke/$linkId');

  /// A new address for the same link; the old one stops working.
  Future<ShareLink> rotateShareLink(int linkId) async =>
      _withUrl(ShareLink.fromJson(asJsonMap(await client.post('Shared/rotate/$linkId'))));

  /// People a link can be shared with: active accounts in any project, matched by name, user
  /// name or email.
  Future<List<ShareRecipient>> shareRecipients(String search, {int pageIndex = 0}) async => [
    for (final r in asJsonList(
      await client.get(
        'Shared/recipients',
        query: {'pageIndex': pageIndex, 'pageSize': 20, if (search.trim().isNotEmpty) 'search': search.trim()},
      ),
    ))
      ShareRecipient.fromJson(asJsonMap(r)),
  ];

  /// Whether the server can share with chosen people; older servers have no recipient list.
  Future<bool> shareRecipientsSupported() async {
    try {
      await client.get('Shared/recipients', query: const {'pageIndex': 0, 'pageSize': 1});
      return true;
    } on CloudException catch (e) {
      if (e.status == 404 || e.status == 405) return false;
      rethrow;
    }
  }

  ShareLink _withUrl(ShareLink link) => link.url == null ? link : link.withUrl(client.absolute(link.url!));
}

/// What is shared: an asset or a folder.
class ShareTarget {
  const ShareTarget({required this.id, required this.folder, required this.name, this.canDownload = true});

  final int id;
  final bool folder;
  final String name;
  final bool canDownload;
}

/// Who may open a link.
enum ShareAccess {
  public('Public'),
  selectedUsers('SelectedUsers');

  const ShareAccess(this.wire);
  final String wire;

  /// Records and servers from before audiences mean a link for anyone.
  static ShareAccess parse(Object? v) => v == 'SelectedUsers' ? selectedUsers : public;
}

/// A person a link can be shared with: an active Easy MAM account in any project.
class ShareRecipient {
  const ShareRecipient({required this.id, this.name, this.lastname, this.email, this.username});

  factory ShareRecipient.fromJson(JsonMap j) => ShareRecipient(
    id: (j['idGlobalUser'] as num?)?.toInt() ?? 0,
    name: j['name'] as String?,
    lastname: j['lastname'] as String?,
    email: j['email'] as String?,
    username: j['username'] as String?,
  );

  final int id;
  final String? name;
  final String? lastname;
  final String? email;
  final String? username;

  /// Name, else user name, else email, else the id (a removed account keeps only its id).
  String get label {
    final full = [name, lastname].where((v) => v != null && v.trim().isNotEmpty).join(' ').trim();
    if (full.isNotEmpty) return full;
    if (username != null && username!.trim().isNotEmpty) return username!.trim();
    if (email != null && email!.trim().isNotEmpty) return email!.trim();
    return 'User $id';
  }

  @override
  bool operator ==(Object other) => other is ShareRecipient && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Whether a link still works.
enum LinkState { active, expired, revoked }

/// One shared link.
class ShareLink {
  const ShareLink({
    required this.id,
    required this.folder,
    required this.targetId,
    required this.targetName,
    required this.allowDownload,
    required this.revoked,
    required this.createdAtRaw,
    required this.expiresAt,
    this.access = ShareAccess.public,
    this.recipientIds = const [],
    this.recipients = const [],
    this.policyVersion = 0,
    this.plays = 0,
    this.downloads = 0,
    this.maxPlays,
    this.maxDownloads,
    this.description,
    this.url,
  });

  factory ShareLink.fromJson(JsonMap j) {
    final folder = j['targetType'] == 'Folder';
    final targetId = ((folder ? j['idBin'] : j['idAsset']) as num?)?.toInt() ?? 0;
    String? str(Object? v) => v is String && v.isNotEmpty ? v : null;
    return ShareLink(
      id: (j['idSharedLink'] as num?)?.toInt() ?? 0,
      folder: folder,
      targetId: targetId,
      // Some servers leave the name out (a deleted or renamed target): the first one given.
      targetName:
          str(j['targetName']) ??
          str(j['assetName']) ??
          str(j['folderName']) ??
          '${folder ? 'Folder' : 'Asset'} $targetId',
      access: ShareAccess.parse(j['accessType']),
      recipientIds: [for (final v in asJsonList(j['recipientGlobalUserIds'])) (v as num).toInt()],
      recipients: [for (final r in asJsonList(j['recipients'])) ShareRecipient.fromJson(asJsonMap(r))],
      allowDownload: j['allowDownload'] == true,
      revoked: j['revoked'] == true,
      policyVersion: (j['policyVersion'] as num?)?.toInt() ?? 0,
      createdAtRaw: str(j['createdAtUtc']) ?? '',
      expiresAt: DateTime.tryParse(str(j['expiresAtUtc']) ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
      plays: (j['playbackSessionCount'] as num?)?.toInt() ?? 0,
      downloads: (j['downloadCount'] as num?)?.toInt() ?? 0,
      maxPlays: (j['maxPlaybackSessions'] as num?)?.toInt(),
      maxDownloads: (j['maxDownloads'] as num?)?.toInt(),
      description: str(j['description']),
      url: str(j['publicUrl']),
    );
  }

  final int id;
  final bool folder;
  final int targetId;
  final String targetName;
  final ShareAccess access;
  final List<int> recipientIds;
  final List<ShareRecipient> recipients;
  final bool allowDownload;
  final bool revoked;
  final int policyVersion;

  /// As the server wrote it (the address cache matches on it).
  final String createdAtRaw;
  final DateTime expiresAt;
  final int plays;
  final int downloads;
  final int? maxPlays;
  final int? maxDownloads;
  final String? description;

  /// The public address (null when the server did not return it and it was not kept here).
  final String? url;

  DateTime get createdAt => DateTime.tryParse(createdAtRaw) ?? DateTime.fromMillisecondsSinceEpoch(0);

  LinkState stateAt(DateTime now) =>
      revoked ? LinkState.revoked : (!expiresAt.isAfter(now) ? LinkState.expired : LinkState.active);
  LinkState get state => stateAt(DateTime.now());

  /// The people of a link, by name where the server gave one.
  List<ShareRecipient> get people => [
    for (final id in recipientIds) recipients.firstWhere((r) => r.id == id, orElse: () => ShareRecipient(id: id)),
  ];

  ShareTarget get target => ShareTarget(id: targetId, folder: folder, name: targetName, canDownload: allowDownload);

  ShareLink withUrl(String? url) => ShareLink(
    id: id,
    folder: folder,
    targetId: targetId,
    targetName: targetName,
    access: access,
    recipientIds: recipientIds,
    recipients: recipients,
    allowDownload: allowDownload,
    revoked: revoked,
    policyVersion: policyVersion,
    createdAtRaw: createdAtRaw,
    expiresAt: expiresAt,
    plays: plays,
    downloads: downloads,
    maxPlays: maxPlays,
    maxDownloads: maxDownloads,
    description: description,
    url: url,
  );
}

/// The most people a link can be shared with.
const maxShareRecipients = 100;

/// Links expire at most this many days from now.
const maxShareDays = 30;

/// Expiry, downloads, limits and who may open the link.
class ShareLinkPolicy {
  const ShareLinkPolicy({
    required this.expiresAt,
    this.allowDownload = false,
    this.maxPlays,
    this.maxDownloads,
    this.description = '',
    this.access = ShareAccess.public,
    this.recipientIds = const [],
  });

  final DateTime expiresAt;
  final bool allowDownload;
  final int? maxPlays;
  final int? maxDownloads;
  final String description;
  final ShareAccess access;
  final List<int> recipientIds;

  /// The audience as the server takes it: explicit, deduplicated, and no people on a link for
  /// anyone.
  JsonMap toJson() => {
    'allowDownload': allowDownload,
    'expiresAtUtc': expiresAt.toUtc().toIso8601String(),
    'maxPlaybackSessions': maxPlays,
    'maxDownloads': maxDownloads,
    'description': description.trim(),
    'accessType': access.wire,
    'recipientGlobalUserIds': access == ShareAccess.selectedUsers ? recipientIds.toSet().toList() : const <int>[],
  };

  /// Why it cannot be saved (an English message, translated where shown), or null.
  String? validate([DateTime? now]) {
    final at = now ?? DateTime.now();
    if (!expiresAt.isAfter(at)) return 'Choose an expiry in the future.';
    if (expiresAt.isAfter(at.add(const Duration(days: maxShareDays)))) {
      return 'Links can expire up to $maxShareDays days from now.';
    }
    for (final limit in [maxPlays, maxDownloads]) {
      if (limit != null && limit < 1) return 'Usage limits must be whole numbers greater than zero, or left blank.';
    }
    if (access == ShareAccess.selectedUsers) {
      final people = recipientIds.toSet();
      if (people.isEmpty) return 'Pick at least one person.';
      if (people.length > maxShareRecipients) return 'A link can be shared with up to $maxShareRecipients people.';
    }
    return null;
  }
}

/// Errors about the chosen people (by the server's code), shown next to the picker.
const shareRecipientErrors = {
  'shared_recipient_required': 'Pick at least one person.',
  'shared_recipients_invalid':
      "Some of these people can't receive links (their account is inactive or has no project). Remove them and try again.",
};

// ---------------------------------------------------------------- the shared page

/// `p=<idProject>&t=<token>`: the token is two dot-separated parts.
bool validShareParams(String? idProject, String? token) {
  if (idProject == null || token == null) return false;
  final id = int.tryParse(idProject);
  return RegExp(r'^\d+$').hasMatch(idProject) &&
      id != null &&
      id > 0 &&
      token.length <= 2048 &&
      RegExp(r'^[^./\s?#]+\.[^./\s?#]+$').hasMatch(token);
}

/// What a shared link opens (`Shared/public/<token>`).
class PublicLink {
  const PublicLink({
    required this.folder,
    required this.name,
    required this.expiresAt,
    this.assetId,
    this.binId,
    this.access = ShareAccess.public,
    this.assetType,
    this.durationMs = 0,
    this.hls,
    this.canPlay = false,
    this.canDownload = false,
    this.thumbnailUrl,
  });

  factory PublicLink.fromJson(JsonMap j) {
    final folder = j['targetType'] == 'Folder';
    final asset = (j['idAsset'] as num?)?.toInt();
    final bin = (j['idBin'] as num?)?.toInt();
    if (folder ? (bin == null || asset != null) : (asset == null || bin != null)) {
      throw const SharedContentError(404);
    }
    final expires = DateTime.tryParse(j['expiresAtUtc'] as String? ?? '');
    if (expires == null) throw const SharedContentError(404);
    return PublicLink(
      folder: folder,
      assetId: asset,
      binId: bin,
      access: ShareAccess.parse(j['accessType']),
      name: (j['targetName'] as String?)?.isNotEmpty == true ? j['targetName']! as String : 'Shared item',
      assetType: j['assetType'] as String?,
      durationMs: (j['duration'] as num?)?.toInt() ?? 0,
      expiresAt: expires,
      hls: _playbackMode(j['playbackMode']),
      canPlay: j['canPlay'] == true,
      canDownload: j['canDownload'] == true,
      thumbnailUrl: j['thumbnailUrl'] as String?,
    );
  }

  final bool folder;
  final int? assetId;
  final int? binId;
  final ShareAccess access;
  final String name;
  final String? assetType;
  final int durationMs;
  final DateTime expiresAt;

  /// HLS (true), a progressive file (false), or not said (null).
  final bool? hls;
  final bool canPlay;
  final bool canDownload;
  final String? thumbnailUrl;
}

bool? _playbackMode(Object? v) => switch (v) {
  'Hls' => true,
  'Progressive' => false,
  _ => null,
};

/// One item of a shared folder.
class SharedFolderItem {
  const SharedFolderItem({
    required this.folder,
    required this.name,
    this.assetId,
    this.binId,
    this.assetType,
    this.durationMs,
    this.hls,
    this.canPlay = false,
    this.canDownload = false,
    this.thumbnailUrl,
  });

  factory SharedFolderItem.fromJson(JsonMap j) => SharedFolderItem(
    folder: j['itemType'] == 'Folder',
    assetId: (j['idAsset'] as num?)?.toInt(),
    binId: (j['idBin'] as num?)?.toInt(),
    name: j['name'] as String? ?? '',
    assetType: j['assetType'] as String?,
    durationMs: (j['duration'] as num?)?.toInt(),
    hls: _playbackMode(j['playbackMode']),
    canPlay: j['canPlay'] == true,
    canDownload: j['canDownload'] == true,
    thumbnailUrl: j['thumbnailUrl'] as String?,
  );

  final bool folder;
  final int? assetId;
  final int? binId;
  final String name;
  final String? assetType;
  final int? durationMs;
  final bool? hls;
  final bool canPlay;
  final bool canDownload;
  final String? thumbnailUrl;
}

class SharedFolderContents {
  const SharedFolderContents({
    required this.rootBinId,
    required this.currentBinId,
    required this.currentBinName,
    required this.pageSize,
    required this.totalItems,
    required this.items,
    this.parentBinId,
  });

  factory SharedFolderContents.fromJson(JsonMap j) => SharedFolderContents(
    rootBinId: (j['rootBinId'] as num?)?.toInt() ?? 0,
    currentBinId: (j['currentBinId'] as num?)?.toInt() ?? 0,
    parentBinId: (j['parentBinId'] as num?)?.toInt(),
    currentBinName: j['currentBinName'] as String? ?? '',
    pageSize: ((j['pageSize'] as num?)?.toInt() ?? 50).clamp(1, 100),
    totalItems: (j['totalItems'] as num?)?.toInt() ?? 0,
    items: [
      for (final i in asJsonList(j['items']))
        SharedFolderItem.fromJson(asJsonMap(i)),
    ].where((i) => i.folder ? i.binId != null : i.assetId != null).toList(),
  );

  final int rootBinId;
  final int currentBinId;
  final int? parentBinId;
  final String currentBinName;
  final int pageSize;
  final int totalItems;
  final List<SharedFolderItem> items;
}

/// A short-lived address to play or download (`…-ticket`).
class ShareTicket {
  const ShareTicket({required this.url, this.hls});
  final String url;
  final bool? hls;
}

/// A failed call of the shared page: [status] (0 = never reached the server) and the server's
/// stable [code] (`share_sign_in_required`, `shared_link_expired`, …) or ''.
class SharedContentError implements Exception {
  const SharedContentError([this.status = 0, this.code = '']);
  final int status;
  final String code;

  @override
  String toString() => 'SharedContentError($status, $code)';
}

/// What a failed share call means for the visitor.
enum ShareFailure {
  signIn,
  notRecipient,
  expired,
  unavailable,
  playLimit,
  downloadLimit,
  downloadNotAllowed,
  processing,
  mediaMissing,
  origin,
  error,
}

const _failures = {
  'share_sign_in_required': ShareFailure.signIn,
  'share_not_recipient': ShareFailure.notRecipient,
  'share_unavailable': ShareFailure.unavailable,
  'share_outside_folder': ShareFailure.unavailable,
  'shared_link_expired': ShareFailure.expired,
  'shared_link_playback_limit': ShareFailure.playLimit,
  'shared_link_download_limit': ShareFailure.downloadLimit,
  'share_download_not_allowed': ShareFailure.downloadNotAllowed,
  'asset_security_pending': ShareFailure.processing,
  'playback_not_ready': ShareFailure.processing,
  'shared_media_not_ready': ShareFailure.processing,
  'original_not_ready': ShareFailure.mediaMissing,
  'share_media_unavailable': ShareFailure.mediaMissing,
  'share_origin_not_allowed': ShareFailure.origin,
};

enum ShareAction { open, play, download }

/// By the server's code; servers without codes are read by status (429 on a play, 403 on a
/// download).
ShareFailure shareFailure(Object error, [ShareAction action = ShareAction.open]) {
  if (error is! SharedContentError) return ShareFailure.error;
  final known = _failures[error.code];
  if (known != null) return known;
  final status = error.status;
  if (status == 401) return ShareFailure.signIn;
  if (status == 403) {
    return switch (action) {
      ShareAction.download => ShareFailure.downloadNotAllowed,
      ShareAction.open => ShareFailure.notRecipient,
      ShareAction.play => ShareFailure.unavailable,
    };
  }
  if (status == 410) return ShareFailure.expired;
  if (status == 429) return action == ShareAction.download ? ShareFailure.downloadLimit : ShareFailure.playLimit;
  if (status == 409) return ShareFailure.processing;
  if (status > 0 && status < 500) return ShareFailure.unavailable;
  return ShareFailure.error;
}

/// Calls of the shared page. A link for anyone is opened without credentials. A link for chosen
/// people sends the signed-in account's token (from any project) on every call; tokens are never
/// put in an address.
class PublicShareApi {
  PublicShareApi(this.client, this.idProject, this.token, {this.signedIn = false});

  final CloudClient client;
  final int idProject;
  final String token;

  /// Whether a session is there whose token may go along.
  final bool signedIn;

  ShareAccess? _audience;
  ShareAccess? get audience => _audience;

  String _path([String path = '']) => 'Shared/public/${Uri.encodeComponent(token)}$path';

  Map<String, Object?> _query([Map<String, Object?> more = const {}]) => {'id_project': idProject, ...more};

  Future<Object?> _send(String method, String path, Map<String, Object?> query, String? bearer) async {
    try {
      return await client.send(
        method,
        _path(path),
        query: query,
        auth: false,
        body: method == 'POST' ? const <String, Object?>{} : null,
        headers: {if (bearer != null) 'Authorization': 'Bearer $bearer'},
      );
    } on CloudException catch (e) {
      throw SharedContentError(e.status, e.code == 'unknown_error' ? '' : e.code);
    }
  }

  /// Sends the token where the audience needs it. Before the audience is known, a session's token
  /// goes along; if it is refused, the link is tried as a link for anyone, and only then is the
  /// token renewed.
  Future<Object?> _call(String method, String path, [Map<String, Object?> query = const {}]) async {
    final q = _query(query);
    if (!signedIn || _audience == ShareAccess.public) return _send(method, path, q, null);
    final bearer = client.session?.token.accessToken;
    try {
      return await _send(method, path, q, bearer);
    } on SharedContentError catch (e) {
      if (e.status != 401) rethrow;
      if (_audience == null && bearer != null) {
        try {
          return await _send(method, path, q, null);
        } on SharedContentError catch (anonymous) {
          if (anonymous.status != 401) rethrow;
        }
      }
      try {
        await client.refresh(rejected: bearer ?? '');
      } on Object {
        rethrow;
      }
      final renewed = client.session?.token.accessToken;
      if (renewed == null || renewed == bearer) rethrow;
      return _send(method, path, q, renewed);
    }
  }

  Future<PublicLink> resolve() async {
    _audience = null;
    final link = PublicLink.fromJson(asJsonMap(await _call('GET', '')));
    _audience = link.access;
    return link;
  }

  Future<SharedFolderContents> contents(int? bin, int pageIndex) async => SharedFolderContents.fromJson(
    asJsonMap(await _call('GET', '/contents', {'idBin': ?bin, 'pageIndex': pageIndex, 'pageSize': 50})),
  );

  Future<ShareTicket> playback(int? asset) async {
    final j = asJsonMap(await _call('POST', asset == null ? '/playback-ticket' : '/assets/$asset/playback-ticket'));
    final url = j['url'] as String?;
    if (url == null || url.isEmpty) throw const SharedContentError(404);
    return ShareTicket(url: client.absolute(url), hls: _playbackMode(j['playbackMode']));
  }

  Future<ShareTicket> downloadTicket(int? asset) async {
    final j = asJsonMap(await _call('POST', asset == null ? '/download-ticket' : '/assets/$asset/download-ticket'));
    final url = j['url'] as String?;
    if (url == null || url.isEmpty) throw const SharedContentError(404);
    return ShareTicket(url: client.absolute(url));
  }

  /// The download address of a link for anyone.
  String downloadUrl([int? asset]) => client
      .api(_path(asset == null ? '/download' : '/assets/$asset/download'), {'id_project': idProject})
      .toString();
}
