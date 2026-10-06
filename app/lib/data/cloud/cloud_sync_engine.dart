import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'cloud_api.dart';
import 'cloud_api_features.dart';
import 'cloud_client.dart';
import 'cloud_models.dart';

/// A folder or file of the cloud as a folder on disk shows it.
class SyncEntry {
  const SyncEntry({required this.name, required this.id, required this.folder, this.size = 0, this.modified});

  /// Its name in its folder (made unique there, and safe for the file system).
  final String name;

  /// `bin-<id>` or `asset-<id>` (Windows keeps it with the placeholder).
  final String id;
  final bool folder;
  final int size;
  final DateTime? modified;

  /// Changes when the content does (a new download is needed).
  String get version => '$id|$size|${modified?.millisecondsSinceEpoch ?? 0}';

  Map<String, Object?> toJson() => {
    'name': name,
    'id': id,
    'folder': folder,
    'size': size,
    if (modified != null) 'modified': modified!.millisecondsSinceEpoch,
  };
}

/// What changed in a folder since it was last listed.
class SyncChanges {
  const SyncChanges({this.added = const [], this.updated = const [], this.removed = const []});
  final List<SyncEntry> added;

  /// Same name, new content.
  final List<SyncEntry> updated;

  /// Names no longer there.
  final List<String> removed;

  bool get isEmpty => added.isEmpty && updated.isEmpty && removed.isEmpty;

  Map<String, Object?> toJson() => {
    'added': [for (final e in added) e.toJson()],
    'updated': [for (final e in updated) e.toJson()],
    'removed': removed,
  };
}

/// The Easy MAM Cloud folder on Windows (Cloud Files placeholders) and Linux (a FUSE
/// drive): the native side asks, the engine answers from the cloud. Paths are relative to
/// the folder, with `/` between names (`''` is the top of the project).
///
/// - [list]: what a folder holds (its folders, then its files, all pages).
/// - [fetch]: a file's content (downloaded once into [cacheDir], again when it changed).
/// - [create]: a folder made, or a file added, there.
/// - [replace]: a file whose content changed there (uploaded as a new asset; the old one goes
///   to the recycle bin).
/// - [rename]: renamed and/or moved; [delete]: files to the recycle bin, folders deleted.
/// - [changes]: what changed in the cloud in a folder listed before.
class CloudSyncEngine {
  CloudSyncEngine(this.api, {required this.cacheDir, this.windowsNames = false});

  final CloudApi api;
  final Directory cacheDir;

  /// Names valid on Windows (no `\ : * ? " < > |`, no trailing dot or space).
  final bool windowsNames;

  final _nodes = <String, _Node>{'': const _Node(0, folder: true)};

  /// What each folder held when last listed (its children by name).
  final _listed = <String, Map<String, SyncEntry>>{};

  CloudClient get _client => api.client;

  /// Folders listed so far (the ones [changes] keeps up to date), the top first.
  List<String> get listedFolders => ['', ..._listed.keys.where((k) => k.isNotEmpty)];

  // ---- reading -------------------------------------------------------------------------------

  Future<List<SyncEntry>> list(String path) async {
    path = _norm(path);
    final node = await _resolve(path);
    if (!node.folder) throw const CloudException('This is a file, not a folder.', status: 400);
    final entries = await _read(node.id);
    _remember(path, entries);
    return entries;
  }

  /// The local copy of the file at [path] (downloaded when missing or changed).
  Future<String> fetch(String path, {void Function(int received, int? total)? onProgress}) async {
    path = _norm(path);
    final node = await _resolve(path);
    if (node.folder) throw const CloudException('This is a folder, not a file.', status: 400);
    final dir = Directory(p.join(cacheDir.path, 'files'))..createSync(recursive: true);
    final target = File(p.join(dir.path, '${node.id}'));
    // Downloaded before, with the content the cloud has now (a note beside it says which).
    final note = File('${target.path}.version');
    final version = '${node.id}|${node.size}';
    if (target.existsSync() && note.existsSync() && note.readAsStringSync() == version) return target.path;
    final (url, _) = await api.downloadLink(node.id);
    await _client.download(url, target, onProgress: onProgress);
    note.writeAsStringSync(version);
    return target.path;
  }

  // ---- changes made on this device -----------------------------------------------------------

  /// A folder made at [path], or the file [localFile] added there; its entry.
  Future<SyncEntry> create(String path, {required bool folder, String? localFile}) async {
    path = _norm(path);
    final (dir, name) = _split(path);
    final parent = await _resolve(dir);
    if (!parent.folder) throw const CloudException('Files can be added to folders only.', status: 400);
    final SyncEntry entry;
    if (folder) {
      final id = await api.ensureBin(name, parent: parent.id);
      entry = SyncEntry(name: name, id: 'bin-$id', folder: true, modified: DateTime.now());
      _nodes[path] = _Node(id, folder: true, cloudName: name);
    } else {
      if (localFile == null) throw const CloudException('There is nothing to upload.', status: 400);
      final file = File(localFile);
      final id = await upload(file, bin: parent.id, name: name);
      final size = file.lengthSync();
      entry = SyncEntry(name: name, id: 'asset-$id', folder: false, size: size, modified: DateTime.now());
      _nodes[path] = _Node(id, folder: false, size: size, cloudName: name);
    }
    _listed[dir]?[name] = entry;
    return entry;
  }

  /// The file at [path] now has the content of [localFile]: a new asset in its folder, and
  /// the old one to the recycle bin.
  Future<SyncEntry> replace(String path, String localFile) async {
    path = _norm(path);
    final node = await _resolve(path);
    if (node.folder) throw const CloudException('This is a folder, not a file.', status: 400);
    final (dir, name) = _split(path);
    final parent = await _resolve(dir);
    final file = File(localFile);
    final id = await upload(file, bin: parent.id, name: node.cloudName ?? name);
    try {
      await api.deleteAssets([node.id]);
    } on CloudException {
      // the new copy is there; the old one stays until removed by hand
    }
    final size = file.lengthSync();
    _nodes[path] = _Node(id, folder: false, size: size, cloudName: node.cloudName ?? name);
    final entry = SyncEntry(name: name, id: 'asset-$id', folder: false, size: size, modified: DateTime.now());
    _listed[dir]?[name] = entry;
    return entry;
  }

  /// [from] renamed and/or moved to [to] (both in the folder).
  Future<void> rename(String from, String to) async {
    from = _norm(from);
    to = _norm(to);
    if (from == to) return;
    final node = await _resolve(from);
    final (fromDir, fromName) = _split(from);
    final (toDir, toName) = _split(to);
    if (fromDir != toDir) {
      final target = await _resolve(toDir);
      if (!target.folder) throw const CloudException('Files can be moved into folders only.', status: 400);
      node.folder ? await api.moveBins([node.id], target.id) : await api.moveAssets([node.id], target.id);
    }
    var cloudName = node.cloudName;
    if (fromName != toName) {
      // A file listed with its extension added keeps the cloud's way of naming.
      cloudName = toName;
      if (!node.folder && node.addedExtension != null && toName.endsWith(node.addedExtension!)) {
        cloudName = toName.substring(0, toName.length - node.addedExtension!.length);
      }
      if (node.folder) {
        await api.renameBin(node.id, cloudName);
      } else {
        final description = (await api.asset(node.id).then<CloudAsset?>((a) => a, onError: (_) => null))?.description;
        await api.renameAsset(node.id, cloudName, description: description ?? '');
      }
    }
    _move(from, to, node.copyWith(cloudName: cloudName));
    final entry = _listed[fromDir]?.remove(fromName);
    if (entry != null) {
      _listed[toDir]?[toName] = SyncEntry(
        name: toName,
        id: entry.id,
        folder: entry.folder,
        size: entry.size,
        modified: entry.modified,
      );
    }
  }

  /// [path] removed: a file goes to the recycle bin, a folder is deleted.
  Future<void> delete(String path) async {
    path = _norm(path);
    if (path.isEmpty) throw const CloudException('The top of the project can\'t be deleted.', status: 400);
    final node = await _resolve(path);
    node.folder ? await api.deleteBin(node.id) : await api.deleteAssets([node.id]);
    _forget(path);
    final (dir, name) = _split(path);
    _listed[dir]?.remove(name);
  }

  // ---- changes made in the cloud -------------------------------------------------------------

  /// What changed in the folder at [path] since it was last listed (null: it is gone).
  Future<SyncChanges?> changes(String path) async {
    path = _norm(path);
    final before = _listed[path];
    if (before == null) return const SyncChanges();
    final List<SyncEntry> now;
    try {
      now = await list(path);
    } on CloudException catch (e) {
      if (e.status == 404) {
        _forget(path);
        return null;
      }
      rethrow;
    }
    final added = <SyncEntry>[];
    final updated = <SyncEntry>[];
    for (final e in now) {
      final old = before[e.name];
      if (old == null || old.folder != e.folder) {
        added.add(e);
      } else if (!e.folder && old.version != e.version) {
        updated.add(e);
      }
    }
    final names = {for (final e in now) e.name};
    final removed = [
      for (final e in before.values)
        if (!names.contains(e.name) || now.firstWhere((n) => n.name == e.name).folder != e.folder) e.name,
    ];
    return SyncChanges(added: added, updated: updated, removed: removed);
  }

  // ---- uploads -----------------------------------------------------------------------------

  /// Uploads [file] into [bin] as [name] (in parts), waits for the server's checks; the new
  /// asset's id.
  Future<int> upload(File file, {required int bin, required String name}) async {
    final plan = await api.startUpload(file, bin: bin, name: name, contentType: _contentType(name));
    final tags = <String>[];
    final raf = await file.open();
    try {
      for (var n = 1; n <= plan.partCount; n++) {
        final start = (n - 1) * plan.partSize;
        final length = math.min(plan.partSize, await raf.length() - start);
        await raf.setPosition(start);
        final bytes = Uint8List.fromList(await raf.read(length));
        tags.add(await api.uploadPart(plan, n, bytes));
      }
      await api.completeUpload(plan.sessionId, tags);
    } catch (_) {
      await api.abortUpload(plan.sessionId).catchError((Object _) {});
      rethrow;
    } finally {
      await raf.close();
    }
    for (var i = 0; i < 600; i++) {
      final check = await api.uploadCheck(plan.operationId);
      if (check.done && check.assetId != null) return check.assetId!;
      if (check.failed) {
        throw CloudException(
          check.duplicate
              ? 'Easy MAM Cloud already has this file.'
              : check.errorDetail ?? 'Easy MAM Cloud did not accept this file (${check.state}).',
          status: 422,
        );
      }
      await Future<void>.delayed(Duration(milliseconds: i < 10 ? 300 : 1000));
    }
    throw const CloudException('Easy MAM Cloud is still checking this file.', status: 408);
  }

  static String _contentType(String name) => switch (p.extension(name).toLowerCase()) {
    '.mp4' || '.m4v' => 'video/mp4',
    '.mov' => 'video/quicktime',
    '.mkv' => 'video/x-matroska',
    '.webm' => 'video/webm',
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.png' => 'image/png',
    '.gif' => 'image/gif',
    '.webp' => 'image/webp',
    '.pdf' => 'application/pdf',
    '.mp3' => 'audio/mpeg',
    '.wav' => 'audio/wav',
    _ => 'application/octet-stream',
  };

  // ---- paths ------------------------------------------------------------------------------

  static String _norm(String path) =>
      path.replaceAll('\\', '/').split('/').where((s) => s.isNotEmpty && s != '.').join('/');

  static (String, String) _split(String path) {
    final i = path.lastIndexOf('/');
    return i < 0 ? ('', path) : (path.substring(0, i), path.substring(i + 1));
  }

  /// The cloud folder or file at [path] (its parents are listed when not known yet).
  Future<_Node> _resolve(String path) async {
    final known = _nodes[path];
    if (known != null) return known;
    final (dir, _) = _split(path);
    final parent = await _resolve(dir);
    if (!parent.folder) throw const CloudException('No such folder.', status: 404);
    _remember(dir, await _read(parent.id));
    return _nodes[path] ?? (throw const CloudException('This is no longer in the cloud.', status: 404));
  }

  /// The children of the cloud folder [bin] (0: the top), named uniquely.
  Future<List<SyncEntry>> _read(int bin) async {
    final bins = await api.bins(parent: bin == 0 ? null : bin);
    final assets = <CloudAsset>[];
    var seen = 0;
    for (var page = 0; ; page++) {
      final CloudPage result;
      try {
        result = await api.assets(bin, page: page);
      } on CloudException {
        if (bin == 0) break; // the top holds folders; some servers list no files there
        rethrow;
      }
      // Only the files of this folder (the top's listing has every file of the project).
      assets.addAll(result.assets.where((a) => (a.binId ?? 0) == bin));
      seen += result.assets.length;
      if (result.assets.isEmpty || seen >= result.total) break;
    }
    final used = <String>{};
    String unique(String name) {
      var candidate = name;
      final ext = p.extension(name);
      final stem = name.substring(0, name.length - ext.length);
      for (var n = 2; used.contains(candidate.toLowerCase()); n++) {
        candidate = '$stem ($n)$ext';
      }
      used.add(candidate.toLowerCase());
      return candidate;
    }

    return [
      for (final b in bins)
        _entry(
          SyncEntry(name: unique(_safe(b.name)), id: 'bin-${b.id}', folder: true),
          _Node(b.id, folder: true, cloudName: b.name),
        ),
      for (final a in assets)
        () {
          final (name, added) = _fileName(a);
          return _entry(
            SyncEntry(name: unique(_safe(name)), id: 'asset-${a.id}', folder: false, size: a.size, modified: a.created),
            _Node(a.id, folder: false, size: a.size, cloudName: a.name, addedExtension: added),
          );
        }(),
    ];
  }

  final _pendingNodes = <String, _Node>{};

  SyncEntry _entry(SyncEntry e, _Node node) {
    _pendingNodes[e.id] = node;
    return e;
  }

  /// [entries] are what [path] holds now.
  void _remember(String path, List<SyncEntry> entries) {
    final prefix = path.isEmpty ? '' : '$path/';
    final names = {for (final e in entries) e.name};
    // Children gone from the cloud (and what was under them) are forgotten.
    for (final key in _nodes.keys.toList()) {
      if (key.isEmpty || !key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      final first = rest.split('/').first;
      if (!names.contains(first)) _nodes.remove(key);
    }
    for (final e in entries) {
      final node = _pendingNodes.remove(e.id);
      if (node != null) _nodes['$prefix${e.name}'] = node;
    }
    _listed[path] = {for (final e in entries) e.name: e};
  }

  void _move(String from, String to, _Node node) {
    for (final key in _nodes.keys.toList()) {
      if (key == from) {
        _nodes.remove(key);
      } else if (key.startsWith('$from/')) {
        _nodes['$to${key.substring(from.length)}'] = _nodes.remove(key)!;
      }
    }
    for (final key in _listed.keys.toList()) {
      if (key == from || key.startsWith('$from/')) _listed['$to${key.substring(from.length)}'] = _listed.remove(key)!;
    }
    _nodes[to] = node;
  }

  void _forget(String path) {
    _nodes.removeWhere((k, _) => k == path || k.startsWith('$path/'));
    _listed.removeWhere((k, _) => k == path || k.startsWith('$path/'));
  }

  /// A file's name with its extension (the cloud may keep it apart); the part added.
  static (String, String?) _fileName(CloudAsset a) {
    var ext = a.extension.trim();
    if (ext.isNotEmpty && !ext.startsWith('.')) ext = '.$ext';
    if (ext.isEmpty || a.name.toLowerCase().endsWith(ext.toLowerCase())) return (a.name, null);
    return ('${a.name}$ext', ext);
  }

  String _safe(String name) {
    var s = name.replaceAll('/', '-').trim();
    if (windowsNames) {
      s = s.replaceAll(RegExp(r'[\\:*?"<>|\x00-\x1f]'), '-').replaceAll(RegExp(r'[. ]+$'), '');
    }
    return s.isEmpty ? 'Untitled' : s;
  }
}

class _Node {
  const _Node(this.id, {required this.folder, this.size = 0, this.cloudName, this.addedExtension});

  final int id;
  final bool folder;
  final int size;

  /// Its name in the cloud (without an extension the folder adds).
  final String? cloudName;
  final String? addedExtension;

  _Node copyWith({String? cloudName}) =>
      _Node(id, folder: folder, size: size, cloudName: cloudName ?? this.cloudName, addedExtension: addedExtension);
}
