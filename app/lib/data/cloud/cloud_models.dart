import '../../core/json.dart';
import '../../core/metadata_scope.dart';

/// What an Easy MAM server offers (`GET /api/Login/Capabilities`).
class CloudCapabilities {
  const CloudCapabilities({
    required this.deploymentMode,
    required this.authenticationMode,
    this.registrationEnabled = false,
    this.projectSelectionEnabled = false,
    this.storageSelectionEnabled = false,
    this.storeProductId,
    this.loginEndpoint,
    this.forceLoginEndpoint,
    this.registerEndpoint,
    this.exchangeCodeEndpoint,
    this.uploadDeliveryMode,
    this.searchEnabled,
    this.vectorSearchEnabled,
    this.fingerprintEnabled,
    this.invitationEnabled = false,
    this.licenseLinkingEnabled = false,
    this.faceRecognitionEnabled,
    this.speechToTextEnabled,
    this.ocrEnabled,
    this.apiTokensEnabled,
    this.runtimeMode,
  });

  factory CloudCapabilities.fromJson(JsonMap j) => CloudCapabilities(
    deploymentMode: _str(j['deploymentMode']),
    authenticationMode: _str(j['authenticationMode']),
    registrationEnabled: j['registrationEnabled'] == true,
    projectSelectionEnabled: j['projectSelectionEnabled'] == true,
    storageSelectionEnabled: j['storageSelectionEnabled'] == true,
    storeProductId: j['storeProductId'] as String?,
    loginEndpoint: j['loginEndpoint'] as String?,
    forceLoginEndpoint: j['forceLoginEndpoint'] as String?,
    registerEndpoint: j['registerEndpoint'] as String?,
    exchangeCodeEndpoint: j['exchangeCodeEndpoint'] as String?,
    uploadDeliveryMode: j['uploadDeliveryMode'] as String?,
    searchEnabled: j['searchEnabled'] as bool?,
    vectorSearchEnabled: j['vectorSearchEnabled'] as bool?,
    fingerprintEnabled: j['fingerprintEnabled'] as bool?,
    invitationEnabled: j['invitationEnabled'] == true,
    licenseLinkingEnabled: j['licenseLinkingEnabled'] == true,
    faceRecognitionEnabled: j['faceRecognitionEnabled'] as bool?,
    speechToTextEnabled: j['speechToTextEnabled'] as bool?,
    ocrEnabled: j['ocrEnabled'] as bool?,
    apiTokensEnabled: j['apiTokensEnabled'] as bool?,
    runtimeMode: j['runtimeMode'] as String? ?? (j['deploymentMode'] == 'Standalone' ? 'Standalone' : null),
  );

  final String deploymentMode;
  final String authenticationMode;
  final bool registrationEnabled;
  final bool projectSelectionEnabled;
  final bool storageSelectionEnabled;
  final String? storeProductId;
  final String? loginEndpoint;
  final String? forceLoginEndpoint;
  final String? registerEndpoint;
  final String? exchangeCodeEndpoint;
  final String? uploadDeliveryMode;

  /// Search, visual (vector) search and fingerprint matching, where the server says.
  final bool? searchEnabled;
  final bool? vectorSearchEnabled;
  final bool? fingerprintEnabled;

  /// Members can be invited by email (Settings → Members), and a licence linked (Plan & billing).
  final bool invitationEnabled;
  final bool licenseLinkingEnabled;

  /// The AI modules switched on for this deployment; older servers leave them out (`null`),
  /// which counts as on (the web's `moduleEnabled`).
  final bool? faceRecognitionEnabled;
  final bool? speechToTextEnabled;
  final bool? ocrEnabled;

  /// Personal API tokens for AI assistants (Connect AI): only where the server says so.
  final bool? apiTokensEnabled;
  final String? runtimeMode;

  bool get faceModule => faceRecognitionEnabled != false;
  bool get speechModule => speechToTextEnabled != false;
  bool get ocrModule => ocrEnabled != false;
  bool get apiTokens => apiTokensEnabled == true;

  /// A scene can be described in words (and found by a picture): as the web's
  /// `vectorSearchAvailable`.
  bool get visualSearch => (vectorSearchEnabled ?? searchEnabled) == true;

  /// Signs in through the identity provider's web page (Cloud), not a password form.
  bool get browserSignIn => authenticationMode == 'BrowserRedirect' && loginEndpoint != null;
}

class CloudProject {
  const CloudProject({
    required this.id,
    required this.name,
    required this.userId,
    required this.role,
    required this.storageMode,
  });

  factory CloudProject.fromJson(JsonMap j) => CloudProject(
    id: _int(j['idProject']),
    name: _str(j['projectName']),
    userId: _int(j['idUser']),
    role: _str(j['role']),
    storageMode: _str(j['storageMode']),
  );

  final int id;
  final String name;
  final int userId;
  final String role; // Owner | Admin | User
  final String storageMode; // ObjectStorage | SharedPath

  bool get objectStorage => storageMode == 'ObjectStorage';

  JsonMap toJson() => {
    'idProject': id,
    'projectName': name,
    'idUser': userId,
    'role': role,
    'storageMode': storageMode,
  };
}

class CloudUser {
  const CloudUser({required this.username, this.name = '', this.lastName = '', this.isAdmin = false});

  factory CloudUser.fromJson(JsonMap j) => CloudUser(
    username: _str(j['username']),
    name: _str(j['name']),
    lastName: _str(j['last_name']),
    isAdmin: j['is_admin'] == true,
  );

  final String username;
  final String name;
  final String lastName;
  final bool isAdmin;

  String get displayName {
    final full = [name, lastName].where((s) => s.trim().isNotEmpty).join(' ').trim();
    return full.isEmpty ? username : full;
  }

  JsonMap toJson() => {'username': username, 'name': name, 'last_name': lastName, 'is_admin': isAdmin};
}

/// An Easy MAM project session (`token` of a sign-in, rotated by RefreshLogin).
class CloudToken {
  const CloudToken({
    required this.accessToken,
    required this.accessExpires,
    required this.refreshExpires,
    required this.user,
    required this.project,
    this.refreshToken,
  });

  factory CloudToken.fromJson(JsonMap j) => CloudToken(
    accessToken: _str(j['accessToken']),
    refreshToken: (j['refreshToken'] as String?)?.nullIfEmpty,
    accessExpires: DateTime.parse(_str(j['accessTokenExpiration'])),
    refreshExpires: DateTime.parse(_str(j['refreshTokenExpiration'])),
    user: CloudUser.fromJson(asJsonMap(j['user'])),
    project: CloudProject.fromJson(asJsonMap(j['project'])),
  );

  final String accessToken;

  /// Null when the server keeps it only as its refresh cookie.
  final String? refreshToken;
  final DateTime accessExpires;
  final DateTime refreshExpires;
  final CloudUser user;
  final CloudProject project;

  JsonMap toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'accessTokenExpiration': accessExpires.toUtc().toIso8601String(),
    'refreshTokenExpiration': refreshExpires.toUtc().toIso8601String(),
    'user': user.toJson(),
    'project': project.toJson(),
  };
}

/// The EMS Store credential that comes with a sign-in (plans and licenses; separate from
/// the project session).
class StoreAuth {
  const StoreAuth({required this.accessToken, required this.expiresAt});

  static StoreAuth? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = asJsonMap(raw);
    final token = j['accessToken'];
    final expires = DateTime.tryParse(_str(j['accessTokenExpiresAt']));
    if (token is! String || token.isEmpty || expires == null) return null;
    return StoreAuth(accessToken: token, expiresAt: expires);
  }

  final String accessToken;
  final DateTime expiresAt;

  JsonMap toJson() => {
    'accessToken': accessToken,
    'tokenType': 'Bearer',
    'accessTokenExpiresAt': expiresAt.toIso8601String(),
  };
}

/// The person as the identity provider knows them.
class CloudProfile {
  const CloudProfile({this.email, this.name, this.provider});

  static CloudProfile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = asJsonMap(raw);
    return CloudProfile(email: j['email'] as String?, name: j['name'] as String?, provider: j['provider'] as String?);
  }

  final String? email;
  final String? name;
  final String? provider;

  JsonMap toJson() => {'email': email, 'name': name, 'provider': provider};
}

/// What a sign-in step returned (`ExchangeCode`, `SelectProject`, `RegisterComplete`).
class IdentityResult {
  const IdentityResult({
    required this.status,
    this.message,
    this.token,
    this.storeAuth,
    this.profile,
    this.registrationToken,
    this.invitationToken,
    this.projectSelectionToken,
    this.projects = const [],
    this.email,
  });

  factory IdentityResult.fromJson(JsonMap j) {
    // Nothing else is needed to try again; the other fields may be empty or hold Store credentials.
    if (j['status'] == 'license_inactive') return const IdentityResult(status: 'license_inactive');
    final identity = j['identity'] is Map ? asJsonMap(j['identity']) : const <String, dynamic>{};
    final token = j['token'];
    return IdentityResult(
      status: (j['status'] as String?) ?? (j['requires_force_login'] == true ? 'force_login_required' : 'login_ready'),
      message: j['message'] as String?,
      token: token is Map ? CloudToken.fromJson(asJsonMap(token)) : null,
      storeAuth: StoreAuth.fromJson(j['storeAuth']),
      profile: CloudProfile.fromJson(j['external_user']),
      registrationToken: j['registration_token'] as String?,
      invitationToken: j['invitation_token'] as String?,
      projectSelectionToken: j['project_selection_token'] as String?,
      projects: [for (final p in asJsonList(identity['projects'])) CloudProject.fromJson(asJsonMap(p))],
      email: identity['email'] as String?,
    );
  }

  /// login_ready, requires_registration, incomplete_registration,
  /// requires_project_selection, force_login_required, no_project_membership, blocked,
  /// license_inactive …
  final String status;
  final String? message;
  final CloudToken? token;
  final StoreAuth? storeAuth;
  final CloudProfile? profile;
  final String? registrationToken;
  final String? invitationToken;
  final String? projectSelectionToken;
  final List<CloudProject> projects;
  final String? email;
}

/// A folder of the cloud library.
class CloudBin {
  const CloudBin({required this.id, required this.name, this.parentId, this.canWrite = true, this.raw = const {}});

  factory CloudBin.fromJson(JsonMap j) {
    final auth = j['auth'] is Map ? asJsonMap(j['auth']) : const <String, dynamic>{};
    return CloudBin(
      id: _int(j['id_bin'] ?? j['id_asset']),
      name: _str(j['name']),
      parentId: j['id_parent_bin'] is num ? (j['id_parent_bin'] as num).toInt() : null,
      canWrite: auth['canWrite'] != false && j['locked'] != true,
      raw: j,
    );
  }

  final int id;
  final String name;
  final int? parentId;
  final bool canWrite;

  /// The server's description of the folder (its colour, locked, watched …).
  final JsonMap raw;

  /// `#rrggbb`, or null for the default folder colour.
  String? get color => switch (raw['color']) {
    final String c when c.isNotEmpty => c,
    _ => null,
  };
  bool get locked => raw['locked'] == true;
  bool get watching => raw['watching'] == true;
}

enum CloudMediaKind { video, image, audio, other }

/// A file in the cloud library.
class CloudAsset {
  const CloudAsset({
    required this.id,
    required this.name,
    required this.kind,
    this.binId,
    this.thumbnailUrl,
    this.proxyUrl,
    this.hlsUrls = const [],
    this.size = 0,
    this.durationSec = 0,
    this.width = 0,
    this.height = 0,
    this.created,
    this.extension = '',
    this.securityStatus,
    this.description = '',
    this.fps = 25,
    this.details = const CloudAssetFacts(),
    this.raw = const {},
  });

  factory CloudAsset.fromJson(JsonMap j) {
    final type = _str(j['type']);
    return CloudAsset(
      id: _int(j['id_asset']),
      name: _str(j['name']),
      kind: switch (type) {
        'Video' => CloudMediaKind.video,
        'Image' => CloudMediaKind.image,
        'Audio' => CloudMediaKind.audio,
        _ => CloudMediaKind.other,
      },
      binId: j['id_parent_bin'] is num ? (j['id_parent_bin'] as num).toInt() : null,
      thumbnailUrl: (j['thumbnailUrl'] as String?)?.nullIfEmpty,
      proxyUrl: (j['proxyUrl'] as String?)?.nullIfEmpty,
      hlsUrls: [
        for (final s in asJsonList(j['hlsProxyList']))
          if (s is String && s.isNotEmpty) s else if (s is Map && s['url'] is String) s['url'] as String,
      ],
      size: _int(j['file_size']),
      // The server gives lengths in milliseconds (196430 is 3:16).
      durationSec: _num(j['real_duration'] ?? j['file_duration']) / 1000,
      width: _int(j['width']),
      height: _int(j['height']),
      created: DateTime.tryParse(_str(j['createDate'])),
      extension: _str(j['extension']),
      securityStatus: j['security_status'],
      description: _str(j['description']),
      fps: _fps(j['fps']),
      details: CloudAssetFacts.fromJson(j),
      raw: j,
    );
  }

  /// Frames per second (some servers send it times 1000); 25 when unknown.
  static double _fps(Object? raw) {
    var fps = raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0;
    if (fps >= 1000) fps /= 1000;
    return fps > 0 && fps <= 240 ? fps : 25;
  }

  final int id;
  final String name;
  final CloudMediaKind kind;
  final int? binId;
  final String? thumbnailUrl;
  final String? proxyUrl;
  final List<String> hlsUrls;
  final int size;
  final double durationSec;
  final int width;
  final int height;
  final DateTime? created;
  final String extension;
  final Object? securityStatus;
  final String description;
  final double fps;

  /// What the asset page shows besides (media ID, audio, bitrate, who and when).
  final CloudAssetFacts details;

  /// The server's description of the asset, as it came (media ID, channels, who made it …).
  final JsonMap raw;

  /// Its upload has passed the server's checks (a missing status: older assets).
  bool get ready {
    final state = uploadState(securityStatus);
    return state == null || state == 'Completed';
  }

  bool get isVideo => kind == CloudMediaKind.video;

  /// The server's type ("Video", "Document" …); from the kind when the server sent none.
  String? get assetType => switch (raw['type']) {
    final String t when t.isNotEmpty => t,
    _ => switch (kind) {
      CloudMediaKind.video => 'Video',
      CloudMediaKind.image => 'Image',
      CloudMediaKind.audio => 'Audio',
      CloudMediaKind.other => null,
    },
  };

  /// MP4, MOV, JPG … (from the extension, or the name).
  String get format {
    final ext = extension.isNotEmpty ? extension : (name.contains('.') ? name.substring(name.lastIndexOf('.')) : '');
    return ext.replaceFirst('.', '').toUpperCase();
  }

  bool get hasThumbnail => ready && thumbnailUrl != null;

  /// A playable or viewable preview (HLS renditions for audio and video, an image proxy).
  bool get hasPreview => ready && (hlsUrls.isNotEmpty || proxyUrl != null);
  bool get isImage => kind == CloudMediaKind.image;
}

/// More of an asset's record, for its page: the media ID, audio channels, bitrate, wrapper,
/// aspect, version, QC rate, and who created and last changed it, and when.
class CloudAssetFacts {
  const CloudAssetFacts({
    this.mediaId = '',
    this.audioChannels = 0,
    this.bitrate = 0,
    this.format = '',
    this.aspect = '',
    this.version = 0,
    this.qcRate = '',
    this.createdBy = '',
    this.updated,
    this.updatedBy = '',
    this.completed = false,
  });

  factory CloudAssetFacts.fromJson(JsonMap j) => CloudAssetFacts(
    mediaId: _str(j['id']),
    audioChannels: _int(j['a_channels']),
    bitrate: _int(j['bitrate']),
    format: _str(j['format']),
    aspect: _str(j['aspect']),
    version: _int(j['version']),
    qcRate: j['qc_rate'] == null || j['qc_rate'] == 0 ? '' : '${j['qc_rate']}',
    createdBy: _str(j['createdby']),
    updated: DateTime.tryParse(_str(j['lastupdate'])),
    updatedBy: _str(j['updatedby']),
    completed: j['complated'] == true || j['completed'] == true,
  );

  final String mediaId;
  final int audioChannels;

  /// Bits a second.
  final int bitrate;
  final String format;
  final String aspect;
  final int version;
  final String qcRate;
  final String createdBy;
  final DateTime? updated;
  final String updatedBy;

  /// The server finished processing it (proxy, thumbnails).
  final bool completed;
}

/// Server-side checks of an uploaded file, in order (`security_status`).
const uploadStates = [
  'PendingValidation',
  'Validating',
  'RejectedFileType',
  'PendingVirusScan',
  'Scanning',
  'Clean',
  'Infected',
  'ScanFailed',
  'Finalizing',
  'Completed',
  'FinalizationFailed',
  'Cancelled',
  'ManualReview',
];

/// The name of an upload state given as a number or a name; null when there is none.
String? uploadState(Object? value) {
  if (value == null) return null;
  final n = value is num ? value.toInt() : int.tryParse('$value');
  if (n != null) return n >= 0 && n < uploadStates.length ? uploadStates[n] : 'Unknown';
  return uploadStates.firstWhere((s) => s.toLowerCase() == '$value'.toLowerCase(), orElse: () => 'Unknown');
}

/// A started multipart upload (`FileUpload/direct-upload`).
class UploadPlan {
  const UploadPlan({
    required this.sessionId,
    required this.operationId,
    required this.partSize,
    required this.partCount,
    required this.expiresAt,
    required this.mode,
    this.partTemplate,
  });

  final String sessionId;
  final String operationId;
  final int partSize;
  final int partCount;
  final DateTime expiresAt;

  /// Presigned (parts go straight to storage) or MeteredProxy (through Easy MAM).
  final String mode;

  /// MeteredProxy: the API path of a part, with `{partNumber}`.
  final String? partTemplate;
}

/// What the server's checks of an upload have come to (`GetUploadSecurityStatus`).
class UploadCheck {
  const UploadCheck({
    required this.operationId,
    required this.state,
    this.assetId,
    this.errorCode,
    this.errorDetail,
    this.canRetry = false,
    this.canCancel = false,
    this.completedAt,
  });

  factory UploadCheck.fromJson(JsonMap j) => UploadCheck(
    operationId: _str(j['operationId']),
    state: uploadState(j['status']) ?? 'Unknown',
    assetId: j['assetId'] is num ? (j['assetId'] as num).toInt() : null,
    errorCode: j['errorCode'] as String?,
    errorDetail: j['errorDetail'] as String?,
    canRetry: j['canRetry'] == true,
    canCancel: j['canCancel'] == true,
    completedAt: j['completedAt'] as String?,
  );

  final String operationId;
  final String state;
  final int? assetId;
  final String? errorCode;
  final String? errorDetail;
  final bool canRetry;
  final bool canCancel;
  final String? completedAt;

  bool get duplicate => errorCode == 'upload_duplicate_file';
  bool get done => state == 'Completed' && !duplicate;
  bool get failed =>
      duplicate ||
      const {
        'RejectedFileType',
        'Infected',
        'Cancelled',
        'ScanFailed',
        'FinalizationFailed',
        'ManualReview',
      }.contains(state) ||
      (state == 'Unknown' && completedAt != null);
}

/// The project's storage and seats (`Login/ProjectQuota`).
class ProjectQuota {
  const ProjectQuota({
    this.capacityBytes,
    this.usedBytes = 0,
    this.remainingBytes,
    this.userLimit,
    this.activeUsers = 0,
    this.canUpload = true,
    this.licenseMode = '',
    this.licenseStatus = '',
    this.reservedBytes = 0,
    this.pendingInvitations = 0,
    this.allocatedUsers = 0,
    this.canInvite = true,
  });

  factory ProjectQuota.fromJson(JsonMap j) => ProjectQuota(
    reservedBytes: _int(j['storageReservedBytes']),
    pendingInvitations: _int(j['pendingInvitationCount']),
    allocatedUsers: _int(j['allocatedUserCount']),
    canInvite: j['canInviteUser'] != false,
    capacityBytes: (j['storageCapacityBytes'] as num?)?.toInt(),
    usedBytes: _int(j['storageUsedBytes']),
    remainingBytes: (j['storageRemainingBytes'] as num?)?.toInt(),
    userLimit: (j['totalUserLimit'] as num?)?.toInt(),
    activeUsers: _int(j['activeUserCount']),
    canUpload: j['canUpload'] != false,
    licenseMode: _str(j['licenseMode']),
    licenseStatus: _str(j['licenseStatus']),
  );

  /// Null: unlimited.
  final int? capacityBytes;
  final int usedBytes;
  final int? remainingBytes;
  final int? userLimit;
  final int activeUsers;
  final bool canUpload;
  final String licenseMode;
  final String licenseStatus;

  /// Set aside for uploads in progress.
  final int reservedBytes;
  final int pendingInvitations;

  /// Seats taken (members and pending invitations).
  final int allocatedUsers;
  final bool canInvite;
}

/// The person's EMS Store plan (from their licenses).
class CloudPlan {
  const CloudPlan({required this.name, this.trial = false, this.expiresAt, this.active = true});

  final String name;
  final bool trial;
  final DateTime? expiresAt;
  final bool active;
}

String _str(Object? v) => v is String ? v : (v == null ? '' : '$v');
int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

// ---- team ----------------------------------------------------------------------------------

/// A person in the project.
class CloudMember {
  const CloudMember({required this.id, required this.email, required this.role, this.name, this.username});

  factory CloudMember.fromJson(JsonMap j) => CloudMember(
    id: _int(j['idGlobalUser']),
    email: _str(j['email']),
    role: _str(j['role']),
    name: j['name'] as String?,
    username: j['username'] as String?,
  );

  final int id;
  final String email;
  final String role; // Owner | Admin | User
  final String? name;
  final String? username;

  String get displayName => (name?.trim().isNotEmpty ?? false) ? name!.trim() : (username ?? email);
}

/// An invitation not yet accepted.
class CloudInvitation {
  const CloudInvitation({
    required this.id,
    required this.email,
    required this.role,
    this.expiresAt,
    this.status,
    this.mailSent,
    this.mailError,
    this.url,
  });

  factory CloudInvitation.fromJson(JsonMap j) => CloudInvitation(
    id: _int(j['idUserInvitation']),
    email: _str(j['email']),
    role: _str(j['role']),
    expiresAt: DateTime.tryParse(_str(j['expiresAt'])),
    status: j['status'] as String?,
    mailSent: j['mailSent'] as bool?,
    mailError: j['mailError'] as String?,
    url: j['invitationUrl'] as String?,
  );

  final int id;
  final String email;
  final String role;
  final DateTime? expiresAt;
  final String? status;
  final bool? mailSent;
  final String? mailError;

  /// The address to send by other means when no mail went out.
  final String? url;
}

/// The project's license as the server sees it.
class CloudLicense {
  const CloudLicense({
    required this.status,
    this.expiresAt,
    this.message,
    this.linked = false,
    this.lastError,
    this.licenseId,
    this.lastCheckedAt,
  });

  factory CloudLicense.fromJson(JsonMap j) => CloudLicense(
    licenseId: j['licenseId'] as String?,
    lastCheckedAt: DateTime.tryParse(_str(j['lastCheckedAt'])),
    status: _str(j['status']),
    expiresAt: DateTime.tryParse(_str(j['expiresAt'])),
    message: j['message'] as String?,
    linked: j['lmIdentityLinked'] == true,
    lastError: j['lastError'] as String?,
  );

  final String status;
  final DateTime? expiresAt;
  final String? message;
  final bool linked;
  final String? lastError;

  /// The License Manager's license (null for the default trial).
  final String? licenseId;
  final DateTime? lastCheckedAt;
}

// ---- an asset's details --------------------------------------------------------------------

class CloudTag {
  const CloudTag({required this.id, required this.value});
  factory CloudTag.fromJson(JsonMap j) => CloudTag(id: _int(j['id_tag']), value: _str(j['value']));
  final int id;
  final String value;
}

/// Kinds of metadata fields (`metatype`).
abstract final class MetaType {
  static const staticText = 0, integer = 1, decimal = 2, check = 3, text = 4, dateTime = 5, list = 6;
  static const multiline = 7, date = 8, time = 9, relationalList = 10;
}

class MetadataField {
  const MetadataField({
    required this.relationId,
    required this.metadataId,
    required this.name,
    required this.type,
    required this.value,
    this.options = const [],
    this.raw = const {},
  });

  factory MetadataField.fromJson(JsonMap j) => MetadataField(
    relationId: _int(j['id_metadata_group_relation']),
    metadataId: _str(j['id_metadata']),
    name: _str(j['name']),
    type: _int(j['metatype']),
    value: j['value'] == null ? '' : '${j['value']}',
    options: [for (final v in asJsonList(j['values'])) '$v'],
    raw: j,
  );

  final int relationId;
  final String metadataId;
  final String name;
  final int type;
  final String value;
  final List<String> options;
  final JsonMap raw;

  bool get readOnly => type == MetaType.staticText || type < 0;
  bool get isList => type == MetaType.list || type == MetaType.relationalList;

  JsonMap toJson(String newValue) => {...raw, 'value': newValue};
}

/// A group of metadata fields (a page of the metadata form).
class MetadataPage {
  const MetadataPage({
    required this.id,
    required this.title,
    required this.canEdit,
    required this.fields,
    this.mediaTypes,
  });

  /// The title without its "[Video, Audio]" tag; the tag (or the server's `media_types`)
  /// becomes [mediaTypes] (`core/metadata_scope.dart`).
  factory MetadataPage.fromJson(JsonMap j) {
    final types = j['media_types'];
    final scope = parseGroupName(_str(j['title']), types is List ? [for (final t in types) '$t'] : null);
    return MetadataPage(
      id: _int(j['id_metadata_group']),
      title: scope.label,
      canEdit: j['canEdit'] != false,
      fields: [for (final f in asJsonList(j['metaFieldList'])) MetadataField.fromJson(asJsonMap(f))],
      mediaTypes: scope.types,
    );
  }

  final int id;
  final String title;
  final bool canEdit;
  final List<MetadataField> fields;

  /// The media types the group is for; null: every type.
  final List<MediaScope>? mediaTypes;

  /// The same group with only [fields] (what is copied of it).
  MetadataPage withFields(List<MetadataField> fields) =>
      MetadataPage(id: id, title: title, canEdit: canEdit, fields: fields, mediaTypes: mediaTypes);
}

/// A marker (one moment) or a trim (In to Out) on a cloud video; times in seconds.
class CloudMark {
  const CloudMark({
    required this.id,
    required this.name,
    required this.start,
    this.end = 0,
    this.description = '',
    this.marker = false,
  });

  static CloudMark? fromJson(JsonMap j) {
    double? number(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
    final type = number(j['type'])?.toInt();
    final id = number(j['id_trim_point'])?.toInt();
    final start = number(j['mark_in']);
    if ((type != 0 && type != 1) || id == null || id <= 0 || start == null || start < 0) return null;
    return CloudMark(
      id: id,
      name: (j['name'] as String?)?.trim().isNotEmpty ?? false ? j['name'] as String : 'Untitled',
      start: start / 1000,
      end: type == 1 ? 0 : (number(j['mark_out']) ?? 0) / 1000,
      description: (j['description'] as String?) ?? '',
      marker: type == 1,
    );
  }

  final int id;
  final String name;
  final double start;
  final double end;
  final String description;
  final bool marker;

  double get duration => marker ? 0 : end - start;
}

// ---- sharing -------------------------------------------------------------------------------

/// A public link to an asset or a folder.
class SharedLink {
  const SharedLink({
    required this.id,
    required this.folder,
    required this.targetId,
    required this.targetName,
    required this.allowDownload,
    required this.revoked,
    required this.createdAt,
    required this.expiresAt,
    this.plays = 0,
    this.downloads = 0,
    this.maxPlays,
    this.maxDownloads,
    this.label,
    this.url,
  });

  factory SharedLink.fromJson(JsonMap j) => SharedLink(
    id: _int(j['idSharedLink']),
    folder: j['targetType'] == 'Folder',
    targetId: _int(j['targetType'] == 'Folder' ? j['idBin'] : j['idAsset']),
    targetName: _str(j['targetName']),
    allowDownload: j['allowDownload'] == true,
    revoked: j['revoked'] == true,
    createdAt: DateTime.tryParse(_str(j['createdAtUtc'])) ?? DateTime.now(),
    expiresAt: DateTime.tryParse(_str(j['expiresAtUtc'])) ?? DateTime.now(),
    plays: _int(j['playbackSessionCount']),
    downloads: _int(j['downloadCount']),
    maxPlays: (j['maxPlaybackSessions'] as num?)?.toInt(),
    maxDownloads: (j['maxDownloads'] as num?)?.toInt(),
    label: (j['description'] as String?)?.nullIfEmpty,
    url: (j['publicUrl'] as String?)?.nullIfEmpty,
  );

  final int id;
  final bool folder;
  final int targetId;
  final String targetName;
  final bool allowDownload;
  final bool revoked;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int plays;
  final int downloads;
  final int? maxPlays;
  final int? maxDownloads;
  final String? label;

  /// The public address (null when the server did not return it again).
  final String? url;

  bool get expired => expiresAt.isBefore(DateTime.now());
  bool get active => !revoked && !expired;

  SharedLink withUrl(String? url) => SharedLink(
    id: id,
    folder: folder,
    targetId: targetId,
    targetName: targetName,
    allowDownload: allowDownload,
    revoked: revoked,
    createdAt: createdAt,
    expiresAt: expiresAt,
    plays: plays,
    downloads: downloads,
    maxPlays: maxPlays,
    maxDownloads: maxDownloads,
    label: label,
    url: url,
  );
}

/// What a share link allows.
class SharePolicy {
  const SharePolicy({
    required this.expiresAt,
    this.allowDownload = false,
    this.maxPlays,
    this.maxDownloads,
    this.label = '',
  });

  final DateTime expiresAt;
  final bool allowDownload;
  final int? maxPlays;
  final int? maxDownloads;
  final String label;

  JsonMap toJson() => {
    'allowDownload': allowDownload,
    'expiresAtUtc': expiresAt.toUtc().toIso8601String(),
    'maxPlaybackSessions': maxPlays,
    'maxDownloads': allowDownload ? maxDownloads : null,
    'description': label.trim(),
  };
}

// ---- search --------------------------------------------------------------------------------

/// A cloud file that looks like a visual query, with its best moments.
class VisualHit {
  const VisualHit({required this.asset, required this.score, this.segments = const [], this.scores = const []});
  final CloudAsset asset;
  final double score;

  /// Matching moments (start, end) in seconds.
  final List<(double, double)> segments;

  /// Each segment's similarity (0–1), where the server gives one.
  final List<double> scores;
}
