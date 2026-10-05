import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_sync_engine.dart';

/// The native side of the Easy MAM folder on Windows and Linux (`easymam/syncroot`):
/// Windows/runner/cloud_sync_root.cpp (Cloud Files placeholders, the Explorer sidebar) and
/// linux/runner/cloud_fuse.cc (a FUSE drive).
abstract class SyncRootNative {
  /// The system can show the folder (Windows 10 1709+; Linux with FUSE 3).
  Future<bool> available();

  /// Shows the folder at [root] named [name] for [project] (what was there for another
  /// project is cleared first).
  Future<void> start({required String root, required String name, required int project});

  /// Takes the folder away ([unregister]: also from the sidebar and the disk).
  Future<void> stop({bool unregister = false});

  /// The cloud changed in the folder at [path] (Windows updates its placeholders).
  Future<void> apply(String path, SyncChanges changes);

  /// Answers the native side's questions (list, fetch, create, replace, rename, delete).
  void setHandler(Future<Object?> Function(String method, Map<String, Object?> args)? handler);
}

class MethodChannelSyncRoot implements SyncRootNative {
  static const _channel = MethodChannel('easymam/syncroot');

  @override
  Future<bool> available() async {
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> start({required String root, required String name, required int project}) =>
      _channel.invokeMethod<void>('start', {'root': root, 'name': name, 'project': project});

  @override
  Future<void> stop({bool unregister = false}) => _channel.invokeMethod<void>('stop', {'unregister': unregister});

  @override
  Future<void> apply(String path, SyncChanges changes) =>
      _channel.invokeMethod<void>('apply', {'path': path, ...changes.toJson()});

  @override
  void setHandler(Future<Object?> Function(String method, Map<String, Object?> args)? handler) {
    _channel.setMethodCallHandler(
      handler == null
          ? null
          : (call) => handler(call.method, Map<String, Object?>.from(call.arguments as Map? ?? const {})),
    );
  }
}

final syncRootNativeProvider = Provider<SyncRootNative?>(
  (ref) => Platform.isWindows || Platform.isLinux ? MethodChannelSyncRoot() : null,
);

/// The Easy MAM folder of one project on Windows or Linux: answers the native side from
/// [engine], and passes the cloud's changes on ([poll]).
class CloudSyncHost {
  CloudSyncHost(this.native, this.engine, {required this.root, required this.project});

  final SyncRootNative native;
  final CloudSyncEngine engine;
  final String root;
  final int project;

  static const displayName = 'Easy MAM';

  /// `~/Easy MAM` (`%USERPROFILE%\Easy MAM` on Windows).
  static String defaultRoot() {
    final home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? Directory.current.path;
    return p.join(home, displayName);
  }

  Future<void> start() async {
    native.setHandler(_answer);
    await native.start(root: root, name: displayName, project: project);
    if (Platform.isLinux) await _bookmark(add: true);
  }

  Future<void> stop({bool unregister = false}) async {
    native.setHandler(null);
    await native.stop(unregister: unregister);
    if (Platform.isLinux && unregister) await _bookmark(add: false);
  }

  var _polling = false;

  /// Looks for cloud changes in the folders listed so far and hands them to the native side.
  Future<void> poll() async {
    if (_polling) return;
    _polling = true;
    try {
      for (final folder in engine.listedFolders.take(150)) {
        final changes = await engine.changes(folder);
        if (changes != null && !changes.isEmpty) await native.apply(folder, changes);
      }
    } on CloudException {
      // tried again on the next poll
    } finally {
      _polling = false;
    }
  }

  /// One question from the native side; errors go back as `cloud` errors with the message
  /// (shown by Explorer or the file manager) and the HTTP status.
  Future<Object?> _answer(String method, Map<String, Object?> args) async {
    final path = args['path'] as String? ?? '';
    try {
      switch (method) {
        case 'list':
          return [for (final e in await engine.list(path)) e.toJson()];
        case 'fetch':
          return await engine.fetch(path);
        case 'create':
          return (await engine.create(
            path,
            folder: args['folder'] == true,
            localFile: args['file'] as String?,
          )).toJson();
        case 'replace':
          return (await engine.replace(path, args['file']! as String)).toJson();
        case 'rename':
          await engine.rename(path, args['to']! as String);
          return true;
        case 'delete':
          await engine.delete(path);
          return true;
      }
      throw MissingPluginException(method);
    } on CloudException catch (e) {
      throw PlatformException(code: 'cloud', message: e.message, details: e.status);
    }
  }

  /// The folder in the Files sidebar (GTK bookmarks), as Dropbox does on Linux.
  Future<void> _bookmark({required bool add}) async {
    final home = Platform.environment['HOME'];
    if (home == null) return;
    final file = File(p.join(home, '.config', 'gtk-3.0', 'bookmarks'));
    final line = '${Uri.directory(root).toString().replaceFirst(RegExp(r'/$'), '')} $displayName';
    try {
      final lines = file.existsSync() ? file.readAsLinesSync() : <String>[];
      final has = lines.contains(line);
      if (add == has) return;
      file.parent.createSync(recursive: true);
      await file.writeAsString('${[...lines.where((l) => l != line), if (add) line].join('\n')}\n');
    } on FileSystemException {
      // the sidebar entry is a convenience
    }
  }
}
