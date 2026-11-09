import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_models.dart';

/// Where files can be sent (a playout server, a partner's location, another file server).
class TransferTarget {
  const TransferTarget({required this.kind, required this.id, required this.name});

  /// `location` or `server`.
  final String kind;
  final int id;
  final String name;
}

/// A user's or group's rights on a folder (`Bin/getBinAuthorizationList`).
class FolderGrant {
  const FolderGrant({required this.bin, this.user, this.group, this.rights = const {}, this.raw = const {}});

  factory FolderGrant.fromJson(JsonMap j) => FolderGrant(
    bin: (j['id_bin'] as num?)?.toInt() ?? 0,
    user: (j['id_user'] as num?)?.toInt(),
    group: (j['id_group'] as num?)?.toInt(),
    rights: {for (final p in folderPermissions) p: j[p] == true},
    raw: j,
  );

  final int bin;
  final int? user;
  final int? group;
  final Map<String, bool> rights;
  final JsonMap raw;

  String get key => group != null && group != 0 ? 'g$group' : 'u$user';

  FolderGrant copyWith(Map<String, bool> changes) =>
      FolderGrant(bin: bin, user: user, group: group, rights: {...rights, ...changes}, raw: raw);

  JsonMap toJson() => {...raw, 'id_bin': bin, 'id_user': user, 'id_group': group, ...rights};
}

/// The rights a folder grant has, in the web's order.
const folderPermissions = [
  'canRead',
  'canWrite',
  'canEdit',
  'canDelete',
  'canDownload',
  'canDownloadProxy',
  'canArchive',
  'canBroadcast',
];

/// The library's folder and transfer calls the web makes (`lib/api/endpoints.ts`).
extension CloudLibrary on CloudApi {
  /// Target locations and file servers to send files to.
  Future<List<TransferTarget>> transferTargets() async {
    Future<List<Object?>> get(String path) async {
      try {
        return asJsonList(await client.get(path));
      } on Object {
        return const [];
      }
    }

    final locations = await get('Bin/getTargetLocationList');
    final servers = await get('Bin/GetProjectFileServerList');
    return [
      for (final l in locations.map(asJsonMap))
        TransferTarget(
          kind: 'location',
          id: (l['id_target_location'] as num?)?.toInt() ?? 0,
          name: '${l['name'] ?? ''}',
        ),
      for (final s in servers.map(asJsonMap))
        TransferTarget(
          kind: 'server',
          id: ((s['id_fileServer'] ?? s['id_file_server']) as num?)?.toInt() ?? 0,
          name: '${s['name'] ?? ''}',
        ),
    ].where((t) => t.id != 0).toList();
  }

  /// Sends [assets] to [target] (a transfer job each).
  Future<void> createTransferJobs(List<int> assets, TransferTarget target) => client.post(
    'Asset/createFileTransferJobs',
    query: target.kind == 'location' ? {'id_target_location': target.id} : {'id_file_server': target.id},
    body: assets,
  );

  Future<JsonMap> folderSection(String name, int bin) async =>
      asJsonMap(await client.get('Bin/getBin${name}Options', query: {'id_bin': bin}));

  /// Saves one page of a folder's settings (`General`, `FileProcessing`).
  Future<void> saveFolderSection(String name, int bin, JsonMap value) =>
      client.put('Bin/updateBin${name}Options', query: {'id_bin': bin}, body: value);

  Future<List<FolderGrant>> folderGrants(int bin) async => [
    for (final g in asJsonList(await client.get('Bin/getBinAuthorizationList', query: {'id_bin': bin})))
      FolderGrant.fromJson(asJsonMap(g)),
  ];

  Future<void> saveFolderGrant(FolderGrant grant) =>
      client.put('Bin/updateBinAuthorizationSettings', body: [grant.toJson()]);

  /// The chain of folders from the top down to [bin].
  Future<List<CloudBin>> folderPath(int bin) async {
    final path = <CloudBin>[];
    int? id = bin;
    for (var depth = 0; id != null && id > 0 && depth < 24; depth++) {
      final want = id;
      final list = asJsonList(await client.post('Bin/getBinListById', body: [want]));
      final found = list.map((b) => CloudBin.fromJson(asJsonMap(b))).where((b) => b.id == want).firstOrNull;
      if (found == null) break;
      path.insert(0, found);
      id = found.parentId;
    }
    return path;
  }
}
