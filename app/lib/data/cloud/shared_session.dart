import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/json.dart';
import 'cloud_client.dart';

/// The cloud session as a file other processes share: on macOS and iOS, the app group's
/// `Session/cloud.session`, which the Finder / Files extension (native/CloudFileProvider)
/// reads and renews too. The format is `{server, session}` ([CloudSession.toJson]).
///
/// The server's refresh tokens work once, so a renewal happens under [locked]: the lock is
/// `cloud.session.lock`, created exclusively (one older than 30 s was left by a process that
/// is gone), and the renewed session is written before it is let go. The extension follows
/// the same rules (SharedSession.swift).
class SharedSessionFile {
  SharedSessionFile(this.dir);

  final Directory dir;
  File get file => File('${dir.path}/cloud.session');
  File get _lock => File('${dir.path}/cloud.session.lock');

  /// What was last read or written here (to notice the other process's changes).
  DateTime? _seen;
  String? _written;

  /// The session stored for [server], or null.
  Future<CloudSession?> read(String server) async {
    try {
      final text = await file.readAsString();
      _seen = await file.lastModified();
      final j = asJsonMap(jsonDecode(text));
      if (j['server'] != server) return null;
      return CloudSession.fromJson(asJsonMap(j['session']));
    } on Object {
      return null;
    }
  }

  /// The stored session when another process changed it since this one last looked.
  Future<CloudSession?> changed(String server) async {
    final DateTime modified;
    try {
      modified = await file.lastModified();
    } on FileSystemException {
      return null;
    }
    if (_seen != null && !modified.isAfter(_seen!)) return null;
    return read(server);
  }

  /// Stores [session] for [server] (null: signed out). The same content is not written again.
  Future<void> write(String server, CloudSession? session) async {
    if (session == null) {
      _written = null;
      if (await file.exists()) await file.delete();
      return;
    }
    final text = jsonEncode({'server': server, 'session': session.toJson()});
    if (text == _written && await file.exists()) return;
    final temp = File('${file.path}.$pid.tmp');
    await temp.writeAsString(text, flush: true);
    await temp.rename(file.path);
    _written = text;
    _seen = await file.lastModified();
  }

  /// Runs [body] holding the renewal lock (waits up to 20 s for the other process).
  Future<T> locked<T>(Future<T> Function() body) async {
    final started = DateTime.now();
    while (true) {
      try {
        await _lock.create(exclusive: true);
        break;
      } on FileSystemException {
        DateTime? made;
        try {
          made = await _lock.lastModified();
        } on FileSystemException {
          continue; // let go meanwhile
        }
        final stale = DateTime.now().difference(made) > const Duration(seconds: 30);
        if (stale || DateTime.now().difference(started) > const Duration(seconds: 20)) {
          try {
            await _lock.delete();
          } on FileSystemException {
            // the other process let go meanwhile
          }
          continue;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    try {
      return await body();
    } finally {
      try {
        await _lock.delete();
      } on FileSystemException {
        // already gone
      }
    }
  }
}
