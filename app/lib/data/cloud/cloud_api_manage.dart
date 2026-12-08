import '../../core/json.dart';
import '../../core/metadata_scope.dart';
import 'cloud_api.dart';
import 'cloud_client.dart';

// The project's set-up, for its owners and administrators (the web's Manage): users, groups
// and what they may do, the metadata schema, accepted formats and transcode presets.

/// A user of the project (cloud accounts join by invitation; the list is read-only there).
class ProjectUser {
  const ProjectUser({
    required this.id,
    required this.username,
    this.name = '',
    this.lastName = '',
    this.email = '',
    this.admin = false,
    this.active = true,
  });

  factory ProjectUser.fromJson(JsonMap j) => ProjectUser(
    id: asIntOr(j['id_user'], 0),
    username: _str(j['username'], ''),
    name: _str(j['name'], ''),
    lastName: _str(j['lastname'], ''),
    email: _str(j['e_mail'], ''),
    admin: j['admin'] == true,
    active: j['active'] != false,
  );

  final int id;
  final String username;
  final String name;
  final String lastName;
  final String email;
  final bool admin;
  final bool active;

  String get displayName => [name, lastName].where((s) => s.isNotEmpty).join(' ').ifEmpty(username);
}

/// A group of users, granted permissions together.
class UserGroup {
  const UserGroup({required this.id, required this.name, this.active = true, this.directory = false});

  factory UserGroup.fromJson(JsonMap j) => UserGroup(
    id: asIntOr(j['id_group'], 0),
    name: _str(j['groupName'], ''),
    active: j['active'] != false,
    directory: j['ad_group'] == true,
  );

  final int id;
  final String name;
  final bool active;

  /// Comes from a directory (Active Directory); its members are not edited here.
  final bool directory;

  JsonMap toJson() => {if (id > 0) 'id_group': id, 'groupName': name, 'active': active, 'ad_group': directory};
}

/// What a user or a group may do across the project (a folder can grant its own).
class PermissionGrant {
  const PermissionGrant({this.id, this.userId, this.groupId, this.allowed = const {}});

  factory PermissionGrant.fromJson(JsonMap j) => PermissionGrant(
    id: _intOrNull(j['id_authorization']),
    userId: _intOrNull(j['id_user']),
    groupId: _intOrNull(j['id_group']),
    allowed: {
      for (final p in permissions)
        if (j[p] == true) p,
    },
  );

  /// The web's order: view, add, edit, delete, download …
  static const permissions = [
    'canRead',
    'canWrite',
    'canEdit',
    'canDelete',
    'canDownload',
    'canDownloadProxy',
    'canDownload_W_P',
    'canRequest',
    'canArchive',
    'canBroadcast',
    'canAuthorize',
  ];

  final int? id;
  final int? userId;
  final int? groupId;
  final Set<String> allowed;

  bool get isGroup => groupId != null && groupId! > 0;

  PermissionGrant withPermission(String p, bool on) => PermissionGrant(
    id: id,
    userId: userId,
    groupId: groupId,
    allowed: on ? {...allowed, p} : ({...allowed}..remove(p)),
  );

  JsonMap toJson() => {
    'id_authorization': ?id,
    'id_user': isGroup ? null : userId,
    'id_group': isGroup ? groupId : null,
    for (final p in permissions) p: allowed.contains(p),
  };
}

/// A metadata field's kind (the server's numbers).
enum MetaType {
  integer(1),
  decimal(2),
  check(3),
  text(4),
  dateTime(5),
  list(6),
  multilineText(7),
  date(8),
  time(9);

  const MetaType(this.code);
  final int code;

  static MetaType? of(int code) => values.where((t) => t.code == code).firstOrNull;
}

/// A metadata field of the schema.
class MetadataFieldDef {
  const MetadataFieldDef({required this.id, required this.name, required this.type});

  factory MetadataFieldDef.fromJson(JsonMap j) =>
      MetadataFieldDef(id: asIntOr(j['id_metadata'], 0), name: _str(j['name'], ''), type: asIntOr(j['metatype'], 4));

  final int id;
  final String name;

  /// [MetaType] code (others are shown by number).
  final int type;
}

/// A group of metadata fields (a page of the Metadata tab).
class MetadataGroupDef {
  const MetadataGroupDef({required this.id, required this.name, this.fields = const [], this.types});

  final int id;

  /// The name without its "[Video, Audio]" tag (`core/metadata_scope.dart`).
  final String name;

  /// The media types it is for (the tag, or the server's `media_types`); null: every type.
  final List<MediaScope>? types;

  /// Its fields' ids.
  final List<int> fields;
}

/// A file extension the project takes in, and as what.
class SupportedFormat {
  const SupportedFormat({required this.id, required this.extension, required this.type, this.description = ''});

  factory SupportedFormat.fromJson(JsonMap j) => SupportedFormat(
    id: asIntOr(j['id_format'], 0),
    extension: _str(j['format'], ''),
    type: _str(j['type'], ''),
    description: _str(j['description'], ''),
  );

  static const types = ['Video', 'Audio', 'Image', 'Document', 'Subtitle', 'Closed_Caption'];

  final int id;
  final String extension;
  final String type;
  final String description;
}

/// An output for transcoding and exports: a title and the preset's XML.
class TranscodePreset {
  const TranscodePreset({required this.id, required this.title, this.xml = '', this.updated});

  factory TranscodePreset.fromJson(JsonMap j) => TranscodePreset(
    id: asIntOr(j['id_transcode_preset'], 0),
    title: _str(j['title'], ''),
    xml: _str(j['preset_xml'], ''),
    updated: DateTime.tryParse(_str(j['lastupdate'] ?? j['create_date'], '')),
  );

  final int id;
  final String title;
  final String xml;
  final DateTime? updated;

  JsonMap toJson() => {if (id > 0) 'id_transcode_preset': id, 'title': title, 'preset_xml': xml};
}

String _str(Object? v, String fallback) => v is String ? v : fallback;
int? _intOrNull(Object? v) => v is num ? v.toInt() : null;

/// Live job counts of one job type (`ProjectStatistics/Get` → processing).
class ProcessingStats {
  const ProcessingStats({
    this.jobType,
    this.waiting = 0,
    this.running = 0,
    this.completed = 0,
    this.failed = 0,
    this.canceled = 0,
    this.filesDone = 0,
  });

  factory ProcessingStats.fromJson(JsonMap j) => ProcessingStats(
    jobType: j['job_type'] is String || j['job_type'] is num ? j['job_type'] : null,
    waiting: asIntOr(j['waiting_job_count'], 0),
    running: asIntOr(j['running_job_count'], 0),
    completed: asIntOr(j['completed_job_count'], 0),
    failed: asIntOr(j['failed_job_count'], 0),
    canceled: asIntOr(j['canceled_job_count'], 0),
    filesDone: asIntOr(j['completed_file_count'], 0),
  );

  /// A name (`Transcode`) or, from older servers, a number.
  final Object? jobType;
  final int waiting, running, completed, failed, canceled, filesDone;
}

/// What the server counts for the project or a folder (the web's `lib/api/statistics.ts`).
class ProjectStatistics {
  const ProjectStatistics(this.json);

  final JsonMap json;

  int _n(String key) => asIntOr(json[key], 0);

  int get assets => _n('asset_count');
  int get folders => _n('bin_count');
  int get videos => _n('video_count');
  int get images => _n('image_count');
  int get audios => _n('audio_count');
  int get archived => _n('archived_asset_count');
  int get deletedAssets => _n('deleted_asset_count');
  int get deletedFolders => _n('deleted_bin_count');
  Duration get videoDuration => Duration(milliseconds: _n('video_duration_ms'));
  Duration get audioDuration => Duration(milliseconds: _n('audio_duration_ms'));
  int get originalFiles => _n('original_file_count');
  int get transcodeOutputs => _n('transcode_output_count');
  int get storageObjects => _n('storage_object_count');
  int get originalBytes => _n('original_size_bytes');
  int get transcodeBytes => _n('transcode_size_bytes');
  int get proxyBytes => _n('proxy_size_bytes');
  int get thumbnailBytes => _n('thumbnail_size_bytes');
  int get pendingDeletionBytes => _n('pending_deletion_size_bytes');
  int get storageBytes => _n('storage_size_bytes');
  DateTime? get calculatedAt => DateTime.tryParse('${json['calculated_at'] ?? ''}');
  List<ProcessingStats> get processing => [
    for (final p in asJsonList(json['processing'])) ProcessingStats.fromJson(asJsonMap(p)),
  ];
}

/// The answer of `ProjectStatistics/Get`: [stats] null while the project has no snapshot yet
/// (HTTP 202 "Preparing"), so there is nothing to show rather than zeros.
typedef StatisticsResult = ({bool preparing, ProjectStatistics? stats});

/// Material to add Easy MAM to an authenticator app (`Mfa/setup`): the setup key, the
/// otpauth:// link (QR code) and when it stops working.
class MfaSetup {
  const MfaSetup({required this.key, required this.uri, this.expiresAt});

  factory MfaSetup.fromJson(JsonMap j) => MfaSetup(
    key: '${j['manualEntryKey'] ?? ''}',
    uri: '${j['otpAuthUri'] ?? ''}',
    expiresAt: DateTime.tryParse('${j['expiresAtUtc'] ?? ''}'),
  );

  final String key;
  final String uri;
  final DateTime? expiresAt;
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

extension CloudManage on CloudApi {
  // ---- users and groups --------------------------------------------------------------------

  Future<List<ProjectUser>> projectUsers() async => [
    for (final u in asJsonList(await client.get('AdminPanel/getUserList'))) ProjectUser.fromJson(asJsonMap(u)),
  ];

  Future<List<UserGroup>> groups() async => [
    for (final g in asJsonList(await client.get('AdminPanel/getGroupList'))) UserGroup.fromJson(asJsonMap(g)),
  ];

  Future<void> saveGroup(UserGroup g) =>
      client.post(g.id > 0 ? 'AdminPanel/editGroup' : 'AdminPanel/createGroup', body: g.toJson());

  Future<void> deleteGroup(int id) => client.post('AdminPanel/deleteGroup', query: {'id_group': id});

  /// Who is in which group: (group, user) pairs.
  Future<List<(int, int)>> groupMemberships() async => [
    for (final m in asJsonList(await client.get('AdminPanel/getUserGroupList')))
      (asIntOr(asJsonMap(m)['id_group'], 0), asIntOr(asJsonMap(m)['id_user'], 0)),
  ];

  Future<void> addToGroup(int group, int user) =>
      client.post('AdminPanel/addUserToGroup', query: {'id_group': group, 'id_user': user});

  Future<void> removeFromGroup(int group, int user) =>
      client.post('AdminPanel/removeUserFromGroup', query: {'id_group': group, 'id_user': user});

  // ---- permissions -------------------------------------------------------------------------

  Future<List<PermissionGrant>> permissionGrants() async => [
    for (final g in asJsonList(await client.get('AdminPanel/getGeneralAuthorizationList')))
      PermissionGrant.fromJson(asJsonMap(g)),
  ];

  Future<void> savePermissionGrant(PermissionGrant g) =>
      client.post('AdminPanel/updateGeneralAuthorizationSettings', body: [g.toJson()]);

  // ---- metadata schema ---------------------------------------------------------------------

  Future<List<MetadataFieldDef>> metadataFields() async => [
    for (final f in asJsonList(await client.get('Metadata/getMetadataList'))) MetadataFieldDef.fromJson(asJsonMap(f)),
  ];

  Future<void> saveMetadataField(int id, String name, int type) => id > 0
      ? client.post('Metadata/editMetadata', body: {'id_metadata': id, 'name': name, 'metatype': type})
      : client.post('Metadata/addMetadata', body: {'name': name, 'metatype': type});

  Future<void> deleteMetadataField(int id) => client.post('Metadata/deleteMetadata', query: {'id_metadata': id});

  Future<void> addListItem(int field, String item) =>
      client.post('Metadata/addMetadataListItem', query: {'id_metadata': field, 'item': item});

  Future<void> removeListItem(int field, String item) =>
      client.post('Metadata/removeMetadataListItem', query: {'id_metadata': field, 'item': item});

  /// The groups with the ids of their fields.
  Future<List<MetadataGroupDef>> metadataGroups() async {
    final (groups, relations) = await (
      client.get('Metadata/getMetadataGroupList'),
      client.get('Metadata/getMetadataGroupRelations'),
    ).wait;
    final byGroup = <int, List<int>>{};
    for (final r in asJsonList(relations)) {
      final m = asJsonMap(r);
      byGroup.putIfAbsent(asIntOr(m['id_metadata_group'], 0), () => []).add(asIntOr(m['id_metadata'], 0));
    }
    MetadataGroupDef group(JsonMap g) {
      final types = g['media_types'];
      final scope = parseGroupName(_str(g['name'], ''), types is List ? [for (final t in types) '$t'] : null);
      final id = asIntOr(g['id_metadata_group'], 0);
      return MetadataGroupDef(id: id, name: scope.label, fields: byGroup[id] ?? const [], types: scope.types);
    }

    return [for (final g in asJsonList(groups)) group(asJsonMap(g))];
  }

  /// Saves a group; its media types go into the name as the "[Video, Audio]" tag, and along as
  /// `media_types` for servers that keep them (unknown properties are ignored).
  Future<void> saveMetadataGroup(int id, String name, [List<MediaScope>? types]) {
    final body = {'name': formatGroupName(name, types), 'media_types': types?.map((s) => s.name).toList()};
    return id > 0
        ? client.post('Metadata/editMetadataGroup', body: {'id_metadata_group': id, ...body})
        : client.post('Metadata/addMetadataGroup', body: body);
  }

  Future<void> deleteMetadataGroup(int id) =>
      client.post('Metadata/deleteMetadataGroup', query: {'id_metadata_group': id});

  Future<void> addFieldToGroup(int group, int field) =>
      client.post('Metadata/addMetadataToGroup', query: {'id_metadata_group': group, 'id_metadata': field});

  Future<void> removeFieldFromGroup(int group, int field) =>
      client.post('Metadata/removeMetadataFromGroup', query: {'id_metadata_group': group, 'id_metadata': field});

  // ---- formats and transcode presets ---------------------------------------------------------

  Future<List<SupportedFormat>> supportedFormats() async => [
    for (final f in asJsonList(await client.get('Metadata/getSupportedFormats')))
      SupportedFormat.fromJson(asJsonMap(f)),
  ];

  Future<void> addSupportedFormat(String extension, String type, {String description = ''}) => client.post(
    'Metadata/addSupportedFormat',
    body: {'format': extension.startsWith('.') ? extension : '.$extension', 'type': type, 'description': description},
  );

  Future<void> deleteSupportedFormat(int id) => client.post('Metadata/deleteSupportedFormat', query: {'id_format': id});

  Future<List<TranscodePreset>> transcodePresets() async => [
    for (final p in asJsonList(await client.get('Transcode/getTranscodePresetList')))
      TranscodePreset.fromJson(asJsonMap(p)),
  ];

  Future<void> saveTranscodePreset(TranscodePreset p) =>
      client.post(p.id > 0 ? 'Transcode/editTranscodePreset' : 'Transcode/addTranscodePreset', body: p.toJson());

  Future<void> deleteTranscodePreset(int id) =>
      client.post('Transcode/deleteTranscodePreset', query: {'id_transcode_preset': id});

  // ---- invitation mail ---------------------------------------------------------------------

  /// The project's own SMTP server for invitation emails; whether a password is stored.
  Future<bool> setInvitationMailSettings({
    required String host,
    required int port,
    required String email,
    required String password,
  }) async {
    final data = await client.post(
      'AdminPanel/setInvitationMailSettings',
      body: {'host': host.trim(), 'port': port, 'email': email.trim(), 'password': password},
    );
    return data is Map && data['passwordConfigured'] == true;
  }

  // ---- statistics --------------------------------------------------------------------------

  /// Totals of the project, or of [bin] and the subfolders this user may read. Null when the
  /// server has no statistics (404 / 405), so the caller keeps what it showed before.
  Future<StatisticsResult?> projectStatistics({int? bin}) async {
    try {
      final data = await client.get('ProjectStatistics/Get', query: {if (bin != null && bin > 0) 'id_bin': bin});
      if (data is Map && '${data['status'] ?? ''}'.toLowerCase() == 'preparing') return (preparing: true, stats: null);
      return (preparing: false, stats: ProjectStatistics(asJsonMap(data)));
    } on CloudException catch (e) {
      if (e.status == 404 || e.status == 405) return null;
      rethrow;
    }
  }

  // ---- authenticator (Settings → Security) -------------------------------------------------

  /// Starts enrolling an authenticator app, with the setup material's expiry.
  Future<MfaSetup> mfaSetupMaterial() async => MfaSetup.fromJson(asJsonMap(await client.post('Mfa/setup')));
}
