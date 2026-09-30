import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/app_paths.dart';
import '../../core/json.dart';
import '../../core/json_store.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../domain/repositories/model_repository.dart';
import '../download/model_downloader.dart';

/// Catalog = bundled config/models.catalog.json + the user's catalog.user.json
/// + folders added with "Add model from folder". Installed models live in
/// `<app-support>/models/<id>/` with a model.json manifest.
class CatalogModelRepository implements ModelRepository {
  CatalogModelRepository({required this.paths, required this.loadBundledCatalog, ModelDownloader? downloader})
    : _downloader = downloader ?? ModelDownloader();

  final AppPaths paths;
  final Future<String> Function() loadBundledCatalog;
  final ModelDownloader _downloader;

  Future<List<String>> _externalDirs() async =>
      asJsonList(asJsonMap(await JsonStore(paths.externalModelsFile).read())['folders']).whereType<String>().toList();

  Future<ModelDescriptor?> _readManifest(String dir) async {
    final f = File(p.join(dir, 'model.json'));
    if (!await f.exists()) return null;
    final json = asJsonMap(await JsonStore(f).read());
    if (json['id'] is! String || json['backend'] is! String) return null;
    return ModelDescriptor.fromJson(json);
  }

  @override
  Future<List<ModelDescriptor>> catalog() async {
    final byId = <String, ModelDescriptor>{};
    void addAll(Object? json) {
      for (final m in asJsonList(asJsonMap(json)['models'])) {
        final d = ModelDescriptor.fromJson(asJsonMap(m));
        byId[d.id] = d;
      }
    }

    addAll(await JsonStore(paths.userCatalogFile).read());
    for (final m in asJsonList(asJsonMap(_decode(await loadBundledCatalog()))['models'])) {
      final d = ModelDescriptor.fromJson(asJsonMap(m));
      byId.putIfAbsent(d.id, () => d); // user entries override bundled ones
    }
    for (final dir in await _externalDirs()) {
      final d = await _readManifest(dir);
      if (d != null) byId[d.id] = d;
    }
    // Models installed by hand into the models folder also count.
    if (await paths.modelsDir.exists()) {
      await for (final e in paths.modelsDir.list()) {
        if (e is Directory) {
          final d = await _readManifest(e.path);
          if (d != null) byId.putIfAbsent(d.id, () => d);
        }
      }
    }
    return byId.values.toList();
  }

  static Object? _decode(String s) {
    try {
      return jsonDecode(s);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<Map<String, String>> installed() async {
    final out = <String, String>{};
    if (await paths.modelsDir.exists()) {
      await for (final e in paths.modelsDir.list()) {
        if (e is Directory) {
          final d = await _readManifest(e.path);
          if (d != null) out[d.id] = e.path;
        }
      }
    }
    for (final dir in await _externalDirs()) {
      final d = await _readManifest(dir);
      if (d != null) out[d.id] = dir;
    }
    return out;
  }

  @override
  Future<void> install(
    ModelDescriptor model, {
    void Function(DownloadProgress)? onProgress,
    CancelSignal? cancel,
  }) async {
    if (!model.isDownloadable) {
      throw DownloadException('${model.name} cannot be downloaded; see docs/models.md to export it.');
    }
    final dir = Directory(p.join(paths.modelsDir.path, model.id));
    final staging = Directory('${dir.path}.download');
    await staging.create(recursive: true);
    final sizes = model.files.map((f) => f.sizeBytes ?? 0).toList();
    var doneBytes = 0;
    for (var i = 0; i < model.files.length; i++) {
      final f = model.files[i];
      await _downloader.download(
        Uri.parse(f.url),
        File(p.join(staging.path, f.path)),
        expectedSha256: f.sha256,
        expectedBytes: f.sizeBytes,
        cancel: cancel,
        onProgress: (received, total) {
          final expected = model.sizeBytes > 0 ? model.sizeBytes : sizes.fold<int>(0, (a, b) => a + b);
          onProgress?.call(DownloadProgress(doneBytes + received, expected > 0 ? expected : total, file: f.path));
        },
      );
      doneBytes += await File(p.join(staging.path, f.path)).length();
    }
    await JsonStore(File(p.join(staging.path, 'model.json'))).write(model.manifest);
    if (await dir.exists()) await dir.delete(recursive: true);
    await staging.rename(dir.path);
  }

  @override
  Future<void> remove(String modelId) async {
    final dir = Directory(p.join(paths.modelsDir.path, modelId));
    if (await dir.exists()) await dir.delete(recursive: true);
    // Forget external folders with this id (the folder itself is left untouched).
    final kept = <String>[];
    for (final d in await _externalDirs()) {
      if ((await _readManifest(d))?.id != modelId) kept.add(d);
    }
    await JsonStore(paths.externalModelsFile).write({'folders': kept});
  }

  @override
  Future<ModelDescriptor> addFolder(String dir) async {
    final d = await _readManifest(dir);
    if (d == null) throw DownloadException('No valid model.json in $dir');
    final folders = {...await _externalDirs(), dir}.toList();
    await JsonStore(paths.externalModelsFile).write({'folders': folders});
    return d;
  }
}
