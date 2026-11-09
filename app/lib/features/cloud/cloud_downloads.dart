import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/providers.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../data/db/item_store.dart' show CloudLink;
import '../library/library_controller.dart';
import 'cloud_account.dart';

enum DownloadStage { running, done, failed }

class CloudDownload {
  const CloudDownload({
    required this.id,
    required this.assetId,
    required this.name,
    this.stage = DownloadStage.running,
    this.received = 0,
    this.total,
    this.path,
    this.error,
    this.toLibrary = false,
  });

  final String id;
  final int assetId;
  final String name;
  final DownloadStage stage;
  final int received;
  final int? total;
  final String? path;
  final String? error;

  /// Added to the library (and analysed) once here.
  final bool toLibrary;

  double? get fraction => total == null || total == 0 ? null : (received / total!).clamp(0, 1);

  CloudDownload copyWith({DownloadStage? stage, int? received, int? total, String? path, String? error}) =>
      CloudDownload(
        id: id,
        assetId: assetId,
        name: name,
        stage: stage ?? this.stage,
        received: received ?? this.received,
        total: total ?? this.total,
        path: path ?? this.path,
        error: error ?? this.error,
        toLibrary: toLibrary,
      );
}

final cloudDownloadsProvider = NotifierProvider<CloudDownloads, List<CloudDownload>>(CloudDownloads.new);

/// Cloud files saved to this device: the Downloads folder on desktops, the app's own
/// (Files-visible) folder on phones and tablets. A file kept for the library is added to it
/// and linked to its cloud copy.
class CloudDownloads extends Notifier<List<CloudDownload>> {
  Timer? _publish;
  var _list = <CloudDownload>[];

  @override
  List<CloudDownload> build() {
    ref.onDispose(() => _publish?.cancel());
    return const [];
  }

  CloudDownload? running(int assetId) =>
      state.where((d) => d.assetId == assetId && d.stage == DownloadStage.running).firstOrNull;

  /// Saves [asset]; returns where, or null when it failed (see the list for why).
  /// [proxy]: the preview copy (smaller) instead of the original.
  Future<String?> download(CloudAsset asset, {bool toLibrary = false, bool proxy = false}) async {
    if (running(asset.id) != null) return null;
    final id = '${DateTime.now().microsecondsSinceEpoch}';
    _list = [..._list, CloudDownload(id: id, assetId: asset.id, name: asset.name, toLibrary: toLibrary)];
    _emit(now: true);
    try {
      final api = ref.read(cloudApiProvider);
      final (url, fileName) = await api.downloadLink(asset.id, proxy: proxy);
      final dir = await _folder();
      final target = _unique(p.join(dir.path, _safe(fileName.isEmpty ? asset.name : fileName)));
      await api.client.download(
        url,
        target,
        onProgress: (received, total) => _update(id, (d) => d.copyWith(received: received, total: total)),
      );
      _update(id, (d) => d.copyWith(stage: DownloadStage.done, path: target.path), now: true);
      if (toLibrary) await _addToLibrary(target.path, asset);
      return target.path;
    } on CloudException catch (e) {
      _update(id, (d) => d.copyWith(stage: DownloadStage.failed, error: e.message), now: true);
    } on FileSystemException {
      _update(id, (d) => d.copyWith(stage: DownloadStage.failed, error: 'The file could not be saved.'), now: true);
    }
    return null;
  }

  /// [asset]'s original in a cache for previewing (Quick Look), read once per version;
  /// its path, or null when it could not be read (the error's message is thrown).
  Future<String> fetchForPreview(CloudAsset asset) async {
    final api = ref.read(cloudApiProvider);
    final (url, fileName) = await api.downloadLink(asset.id);
    final dir = Directory(p.join(Directory.systemTemp.path, 'easymam-preview', '${asset.id}'))
      ..createSync(recursive: true);
    // (Quick Look tells the kind by the extension.)
    final name = p.extension(fileName).isEmpty ? asset.name : fileName;
    final target = File(p.join(dir.path, _safe(name)));
    if (target.existsSync() && (asset.size <= 0 || target.lengthSync() == asset.size)) return target.path;
    final partial = File('${target.path}.part');
    await api.client.download(url, partial);
    await partial.rename(target.path);
    return target.path;
  }

  Future<void> _addToLibrary(String path, CloudAsset asset) async {
    final library = ref.read(libraryProvider.notifier);
    await library.addFiles([path]);
    final store = ref.read(libraryProvider).store;
    final item = store.byPath(path);
    final project = ref.read(cloudAccountProvider).project;
    if (item == null || project == null) return;
    store.setCloudLink(
      item.id,
      CloudLink(
        server: ref.read(cloudClientProvider).server,
        project: project.id,
        asset: asset.id,
        bin: asset.binId,
        uploaded: DateTime.now(),
      ),
    );
    library.notifyItemChanged();
  }

  void clearFinished() {
    _list = [
      for (final d in _list)
        if (d.stage == DownloadStage.running) d,
    ];
    _emit(now: true);
  }

  Future<Directory> _folder() async {
    final platform = ref.read(platformServicesProvider);
    if (!platform.isMobile) {
      final downloads = await getDownloadsDirectory();
      if (downloads != null) return downloads..createSync(recursive: true);
    }
    final dir = ref.read(appPathsProvider).receivedDir;
    return dir..createSync(recursive: true);
  }

  static String _safe(String name) => name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');

  /// "clip.mp4", then "clip (2).mp4" … when taken.
  static File _unique(String path) {
    var file = File(path);
    final base = p.withoutExtension(path), ext = p.extension(path);
    for (var n = 2; file.existsSync(); n++) {
      file = File('$base ($n)$ext');
    }
    return file;
  }

  void _update(String id, CloudDownload Function(CloudDownload d) change, {bool now = false}) {
    _list = [for (final d in _list) d.id == id ? change(d) : d];
    _emit(now: now);
  }

  void _emit({bool now = false}) {
    if (!ref.mounted) return;
    if (now) {
      _publish?.cancel();
      _publish = null;
      state = _list;
      return;
    }
    _publish ??= Timer(const Duration(milliseconds: 150), () {
      _publish = null;
      if (ref.mounted) state = _list;
    });
  }
}
