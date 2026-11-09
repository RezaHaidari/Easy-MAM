import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../data/db/item_store.dart';
import '../../domain/entities/video_item.dart';
import '../library/library_controller.dart';
import '../library/media_files.dart';
import '../../domain/entities/app_settings.dart';
import '../settings/settings_controller.dart';
import 'cloud_account.dart';
import 'cloud_drive.dart';

enum UploadStage {
  /// Waiting for a free slot.
  queued,

  /// Reading the file (Photos) and starting the upload.
  preparing,
  sending,
  paused,

  /// Sent: the server checks the file (type, malware) and finishes it.
  checking,
  done,
  failed,
  cancelled,
}

/// One file going to the cloud.
class CloudUpload {
  const CloudUpload({
    required this.id,
    required this.name,
    required this.binId,
    required this.binName,
    this.itemId,
    this.path,
    this.size = 0,
    this.stage = UploadStage.queued,
    this.sent = 0,
    this.speed = 0,
    this.check,
    this.error,
    this.assetId,
    this.added,
    this.folderPath,
  });

  final String id;
  final String name;

  /// The cloud folder it goes to (0 until [folderPath] is found or made).
  final int binId;
  final String binName;

  /// Folders inside the default upload folder to put it in (made when missing): a watched
  /// folder's name and the folders below it.
  final List<String>? folderPath;

  /// The library item uploaded (null: a file picked from disk).
  final String? itemId;
  final String? path;
  final int size;
  final UploadStage stage;
  final int sent;

  /// Bytes per second, averaged over the last seconds.
  final double speed;

  /// The server's check in progress (see [uploadStates]).
  final String? check;
  final String? error;
  final int? assetId;
  final DateTime? added;

  double get fraction => size <= 0 ? 0 : (sent / size).clamp(0, 1);
  bool get active => const {UploadStage.preparing, UploadStage.sending, UploadStage.checking}.contains(stage);
  bool get finished => const {UploadStage.done, UploadStage.cancelled}.contains(stage);
  bool get canRetry => stage == UploadStage.failed || stage == UploadStage.cancelled;

  /// Time left at the current speed.
  Duration? get remaining =>
      stage == UploadStage.sending && speed > 0 ? Duration(seconds: ((size - sent) / speed).ceil()) : null;

  CloudUpload copyWith({
    UploadStage? stage,
    int? sent,
    int? size,
    double? speed,
    String? Function()? check,
    String? Function()? error,
    int? assetId,
    String? path,
    int? binId,
    String? binName,
  }) => CloudUpload(
    id: id,
    name: name,
    binId: binId ?? this.binId,
    binName: binName ?? this.binName,
    folderPath: folderPath,
    itemId: itemId,
    path: path ?? this.path,
    size: size ?? this.size,
    stage: stage ?? this.stage,
    sent: sent ?? this.sent,
    speed: speed ?? this.speed,
    check: check != null ? check() : this.check,
    error: error != null ? error() : this.error,
    assetId: assetId ?? this.assetId,
    added: added,
  );
}

class CloudUploadsState {
  const CloudUploadsState({this.uploads = const []});

  final List<CloudUpload> uploads;

  Iterable<CloudUpload> get unfinished => uploads.where((u) => !u.finished && u.stage != UploadStage.failed);
  int get activeCount => unfinished.length;
  int get failedCount => uploads.where((u) => u.stage == UploadStage.failed).length;

  /// Of everything not finished: bytes sent and to send.
  (int, int) get totals {
    var sent = 0, size = 0;
    for (final u in unfinished) {
      sent += u.stage == UploadStage.checking ? u.size : u.sent;
      size += u.size;
    }
    return (sent, size);
  }

  CloudUpload? byItem(String itemId) => uploads.reversed.where((u) => u.itemId == itemId).firstOrNull;
}

final cloudUploadsProvider = NotifierProvider<CloudUploads, CloudUploadsState>(CloudUploads.new);

/// Uploads to Easy MAM Cloud: a queue worked two files at a time, each sent in parts (a
/// part that fails is sent again, up to a few times, after a pause), then followed while
/// the server checks it. A finished upload is linked to its library item (the cloud badge).
class CloudUploads extends Notifier<CloudUploadsState> {
  static const parallel = 2;
  static const _partRetries = 4;

  /// Name of the folder uploads go to when none is chosen (see [AppSettings.cloudUploadFolder]).
  static const defaultBin = AppSettings.defaultUploadFolder;

  /// Folders found or made this session, by path ("" is the default folder).
  final _folders = <String, int>{};

  final _cancel = <String, bool>{}; // id -> pause (true) or cancel (false) asked
  final _plans = <String, (UploadPlan, List<String>)>{}; // sent parts, kept to resume
  var _running = 0;
  Timer? _publish;
  var _uploads = <CloudUpload>[];

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  CloudUploadsState build() {
    ref.onDispose(() => _publish?.cancel());
    // A new account or server: what was going to the old one stops.
    ref.listen(cloudAccountProvider.select((s) => s.project?.id), (previous, next) {
      if (previous != null && previous != next) {
        for (final u in _uploads) {
          if (!u.finished) _cancel[u.id] = false;
        }
      }
    });
    return const CloudUploadsState();
  }

  /// The id of the default upload folder (made when missing).
  Future<(int, String)> defaultDestination() async {
    final settings = ref.read(settingsProvider);
    final id = settings.cloudUploadFolderId;
    if (id != null) return (id, settings.cloudUploadFolder);
    final name = settings.cloudUploadFolder.trim().isEmpty ? defaultBin : settings.cloudUploadFolder.trim();
    return (_folders['/$name'] ??= await _api.ensureBin(name), name);
  }

  /// The folder [path] inside the default upload folder, each part made when missing.
  Future<(int, String)> _folderFor(List<String> path) async {
    var (id, name) = await defaultDestination();
    var key = '$id';
    for (final part in path) {
      key = '$key/$part';
      id = _folders[key] ??= await _api.ensureBin(part, parent: id);
      name = '$name / $part';
    }
    return (id, name);
  }

  /// Uploads [items] into [path] inside the default upload folder (auto-upload of a
  /// watched folder); items on their way already, or that failed this session, are left.
  void uploadToFolders(Iterable<(VideoItem, List<String>)> items) {
    final known = {for (final u in _uploads) u.itemId};
    final now = DateTime.now();
    _add([
      for (final (v, path) in items)
        if (!known.contains(v.id))
          CloudUpload(
            id: '${now.microsecondsSinceEpoch}-${v.id}',
            name: v.name,
            binId: 0,
            binName: path.join(' / '),
            itemId: v.id,
            path: v.isPhotosAsset ? null : v.path,
            size: v.size,
            added: now,
            folderPath: path,
          ),
    ]);
  }

  /// Uploads library [items] into [binId] (the default folder when null). Items already
  /// on their way are left alone.
  Future<void> uploadItems(Iterable<VideoItem> items, {int? binId, String? binName}) async {
    final (bin, name) = binId == null ? await defaultDestination() : (binId, binName ?? '');
    final busy = {for (final u in _uploads.where((u) => !u.finished && u.stage != UploadStage.failed)) u.itemId};
    final now = DateTime.now();
    final added = [
      for (final v in items)
        if (!busy.contains(v.id))
          CloudUpload(
            id: '${now.microsecondsSinceEpoch}-${v.id}',
            name: v.name,
            binId: bin,
            binName: name,
            itemId: v.id,
            path: v.isPhotosAsset ? null : v.path,
            size: v.size,
            added: now,
          ),
    ];
    _add(added);
  }

  /// Uploads files from disk into [binId].
  Future<void> uploadFiles(Iterable<String> paths, {required int binId, required String binName}) async {
    final now = DateTime.now();
    _add([
      for (final (i, path) in paths.indexed)
        CloudUpload(
          id: '${now.microsecondsSinceEpoch}-$i',
          name: p.basename(path),
          binId: binId,
          binName: binName,
          path: path,
          size: File(path).existsSync() ? File(path).lengthSync() : 0,
          added: now,
        ),
    ]);
  }

  void _add(List<CloudUpload> added) {
    if (added.isEmpty) return;
    _uploads = [..._uploads, ...added];
    _emit(now: true);
    _pump();
  }

  void pause(String id) {
    final u = _find(id);
    if (u == null) return;
    if (u.stage == UploadStage.queued) {
      _update(id, (u) => u.copyWith(stage: UploadStage.paused), now: true);
    } else if (u.stage == UploadStage.sending || u.stage == UploadStage.preparing) {
      _cancel[id] = true;
    }
  }

  void resume(String id) {
    final u = _find(id);
    if (u == null || !(u.stage == UploadStage.paused || u.canRetry)) return;
    _update(id, (u) => u.copyWith(stage: UploadStage.queued, error: () => null, speed: 0), now: true);
    _pump();
  }

  /// Stops [id] and releases what the server set aside for it.
  void cancel(String id) {
    final u = _find(id);
    if (u == null || u.finished) return;
    if (u.stage == UploadStage.sending || u.stage == UploadStage.preparing) {
      _cancel[id] = false;
    } else {
      _abort(id);
      _update(id, (u) => u.copyWith(stage: UploadStage.cancelled), now: true);
    }
  }

  void retryFailed() {
    for (final u in _uploads.where((u) => u.stage == UploadStage.failed)) {
      resume(u.id);
    }
  }

  /// Takes [id] off the list (stopping it first when it is on its way).
  void remove(String id) {
    final u = _find(id);
    if (u == null) return;
    if (!u.finished && u.stage != UploadStage.failed) cancel(id);
    _uploads = [
      for (final x in _uploads)
        if (x.id != id) x,
    ];
    _emit(now: true);
  }

  /// Takes finished uploads off the list.
  void clearFinished() {
    _uploads = [
      for (final u in _uploads)
        if (!u.finished) u,
    ];
    _emit(now: true);
  }

  CloudUpload? _find(String id) => _uploads.where((u) => u.id == id).firstOrNull;

  void _update(String id, CloudUpload Function(CloudUpload u) change, {bool now = false}) {
    _uploads = [for (final u in _uploads) u.id == id ? change(u) : u];
    _emit(now: now);
  }

  /// Progress comes many times a second: the list is shown at most ~8 times a second.
  void _emit({bool now = false}) {
    if (!ref.mounted) return;
    if (now) {
      _publish?.cancel();
      _publish = null;
      state = CloudUploadsState(uploads: _uploads);
      return;
    }
    _publish ??= Timer(const Duration(milliseconds: 120), () {
      _publish = null;
      if (ref.mounted) state = CloudUploadsState(uploads: _uploads);
    });
  }

  void _pump() {
    while (_running < parallel) {
      final next = _uploads.where((u) => u.stage == UploadStage.queued).firstOrNull;
      if (next == null) return;
      _running++;
      _update(next.id, (u) => u.copyWith(stage: UploadStage.preparing, error: () => null), now: true);
      unawaited(
        _run(next.id).whenComplete(() {
          _running--;
          if (ref.mounted) _pump();
        }),
      );
    }
  }

  Future<void> _run(String id) async {
    try {
      final account = ref.read(cloudAccountProvider);
      if (!account.signedIn) throw const CloudException('Sign in to Easy MAM Cloud to upload.', status: 401);
      var upload = _find(id)!;
      if (upload.binId == 0 && upload.folderPath != null) {
        final (bin, name) = await _folderFor(upload.folderPath!);
        _update(id, (u) => u.copyWith(binId: bin, binName: name));
        upload = _find(id)!;
      }
      final path = upload.path ?? await _localFile(upload);
      if (path == null || !File(path).existsSync()) throw const CloudException('The file is not on this device.');
      final file = File(path);
      final size = await file.length();
      _update(id, (u) => u.copyWith(path: path, size: size));
      _checkStop(id);

      var (plan, eTags) =
          _plans[id] ??
          (
            await _api.startUpload(file, bin: upload.binId, name: upload.name, contentType: contentTypeFor(path)),
            <String>[],
          );
      if (plan.expiresAt.isBefore(DateTime.now())) {
        // The session expired while paused: a new one from the start.
        await _api.abortUpload(plan.sessionId).catchError((Object _) {});
        plan = await _api.startUpload(file, bin: upload.binId, name: upload.name, contentType: contentTypeFor(path));
        eTags = <String>[];
      }
      _plans[id] = (plan, eTags);
      _update(id, (u) => u.copyWith(stage: UploadStage.sending, sent: eTags.length * plan.partSize), now: true);

      final raf = await file.open();
      final speed = _Speed();
      try {
        for (var part = eTags.length + 1; part <= plan.partCount; part++) {
          _checkStop(id);
          final start = (part - 1) * plan.partSize;
          final length = math.min(plan.partSize, size - start);
          await raf.setPosition(start);
          final bytes = await raf.read(length);
          eTags.add(await _sendPart(id, plan, part, bytes, start, speed));
        }
      } finally {
        await raf.close();
      }
      _checkStop(id);
      await _api.completeUpload(plan.sessionId, eTags);
      _plans.remove(id);
      _update(
        id,
        (u) => u.copyWith(stage: UploadStage.checking, sent: size, speed: 0, check: () => 'PendingValidation'),
        now: true,
      );
      await _follow(id, plan.operationId);
    } on _Stopped catch (stop) {
      if (stop.pause) {
        _update(id, (u) => u.copyWith(stage: UploadStage.paused, speed: 0), now: true);
      } else {
        await _abort(id);
        _update(id, (u) => u.copyWith(stage: UploadStage.cancelled, speed: 0), now: true);
      }
    } on CloudException catch (e) {
      // A refused session (quota, validation) starts over next time; a dropped connection
      // continues from the part that failed.
      if (!e.offline && e.status != 408 && e.status < 500) await _abort(id);
      _update(id, (u) => u.copyWith(stage: UploadStage.failed, error: () => e.message, speed: 0), now: true);
    } on FileSystemException {
      await _abort(id);
      _update(
        id,
        (u) => u.copyWith(stage: UploadStage.failed, error: () => 'The file could not be read.', speed: 0),
        now: true,
      );
    } finally {
      _cancel.remove(id);
    }
  }

  Future<String> _sendPart(String id, UploadPlan plan, int part, Uint8List bytes, int start, _Speed speed) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await _api.uploadPart(
          plan,
          part,
          bytes,
          onProgress: (sent) {
            final total = start + sent;
            final rate = speed.add(total);
            _update(id, (u) => u.copyWith(sent: total, speed: rate));
          },
        );
      } on CloudException catch (e) {
        final transient = e.offline || e.status == 408 || e.status == 429 || e.status >= 500;
        if (!transient || attempt >= _partRetries) rethrow;
        _checkStop(id);
        _update(id, (u) => u.copyWith(sent: start, error: () => 'Connection problem: trying again…'));
        await Future<void>.delayed(e.retryAfter > Duration.zero ? e.retryAfter : Duration(seconds: 2 << attempt));
        _update(id, (u) => u.copyWith(error: () => null));
      }
    }
  }

  /// Follows the server's checks until the file is ready (or refused).
  Future<void> _follow(String id, String operationId) async {
    var wait = const Duration(seconds: 2);
    for (var errors = 0; ;) {
      if (!ref.mounted) return;
      UploadCheck check;
      try {
        check = await _api.uploadCheck(operationId);
        errors = 0;
      } on CloudException catch (e) {
        if (++errors > 5 || e.status == 404 || e.status == 401) rethrow;
        await Future<void>.delayed(wait);
        continue;
      }
      if (check.done) {
        _linked(id, check.assetId);
        _update(
          id,
          (u) => u.copyWith(stage: UploadStage.done, check: () => 'Completed', assetId: check.assetId),
          now: true,
        );
        // Finder / Files show it soon.
        ref.read(cloudDriveProvider.notifier).changed();
        return;
      }
      if (check.failed) {
        throw CloudException(
          check.duplicate ? 'This file is already in the cloud.' : check.errorDetail ?? _checkFailure(check.state),
        );
      }
      _update(id, (u) => u.copyWith(check: () => check.state));
      await Future<void>.delayed(wait);
      if (wait < const Duration(seconds: 12)) wait *= 2;
    }
  }

  static String _checkFailure(String state) => switch (state) {
    'RejectedFileType' => 'This kind of file is not accepted.',
    'Infected' => 'The malware scan found a problem with this file.',
    'ScanFailed' => 'The malware scan could not finish.',
    'FinalizationFailed' => 'The server could not finish storing this file.',
    'ManualReview' => 'This file waits for a review by an administrator.',
    'Cancelled' => 'The upload was cancelled on the server.',
    _ => 'The server could not accept this file.',
  };

  void _linked(String id, int? assetId) {
    final upload = _find(id);
    final project = ref.read(cloudAccountProvider).project;
    if (upload?.itemId == null || assetId == null || project == null) return;
    final store = ref.read(libraryProvider).store;
    store.setCloudLink(
      upload!.itemId!,
      CloudLink(
        server: ref.read(cloudClientProvider).server,
        project: project.id,
        asset: assetId,
        bin: _find(id)?.binId ?? upload.binId,
        uploaded: DateTime.now(),
      ),
    );
    ref.read(libraryProvider.notifier).notifyItemChanged();
  }

  Future<void> _abort(String id) async {
    final plan = _plans.remove(id);
    if (plan != null) await _api.abortUpload(plan.$1.sessionId).catchError((Object _) {});
  }

  void _checkStop(String id) {
    final pause = _cancel[id];
    if (pause != null) throw _Stopped(pause);
  }

  /// A Photos item's original, written out for the upload.
  Future<String?> _localFile(CloudUpload upload) async {
    final item = upload.itemId == null ? null : ref.read(libraryProvider).store.get(upload.itemId!);
    if (item == null) return null;
    return ref.read(mediaFilesProvider).local(item);
  }

  /// The MIME type uploads are sent with (by the file's extension).
  static String contentTypeFor(String path) => switch (p.extension(path).toLowerCase()) {
    '.mp4' || '.m4v' => 'video/mp4',
    '.mov' => 'video/quicktime',
    '.mkv' => 'video/x-matroska',
    '.webm' => 'video/webm',
    '.avi' => 'video/x-msvideo',
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.png' => 'image/png',
    '.webp' => 'image/webp',
    '.gif' => 'image/gif',
    '.heic' => 'image/heic',
    '.tif' || '.tiff' => 'image/tiff',
    _ => 'application/octet-stream',
  };
}

class _Stopped implements Exception {
  const _Stopped(this.pause);
  final bool pause;
}

/// Bytes per second over the last few seconds.
class _Speed {
  final _samples = <(int, int)>[]; // ms, bytes

  /// The speed with [bytes] sent now (null until there is enough to tell).
  double? add(int bytes) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _samples.add((now, bytes));
    while (_samples.length > 2 && now - _samples.first.$1 > 4000) {
      _samples.removeAt(0);
    }
    final (t0, b0) = _samples.first;
    return now - t0 < 300 ? null : (bytes - b0) * 1000 / (now - t0);
  }
}
