import 'dart:convert';
import 'dart:io';

import 'package:easy_mam/core/app_paths.dart';
import 'package:easy_mam/data/download/model_downloader.dart';
import 'package:easy_mam/data/repositories/catalog_model_repository.dart';
import 'package:easy_mam/domain/entities/model_descriptor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/fakes.dart';

void main() {
  late Directory root;
  late CatalogModelRepository repo;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('catalog');
    final paths = AppPaths(root);
    await paths.ensure();
    final client = MockClient.streaming(
      (req, _) async => http.StreamedResponse(Stream.value(utf8.encode('weights:${req.url.path}')), 200),
    );
    repo = CatalogModelRepository(
      paths: paths,
      loadBundledCatalog: () async => File(repoPath('config/models.catalog.json')).readAsString(),
      downloader: ModelDownloader(client: client),
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('bundled catalog lists every role', () async {
    final models = await repo.catalog();
    expect(models.map((m) => m.role).toSet(), ModelRole.values.toSet());
    expect(models.firstWhere((m) => m.id == 'histogram').isBuiltin, isTrue);
  });

  test('install writes files and model.json, remove deletes them', () async {
    final model = (await repo.catalog()).firstWhere((m) => m.id == 'qwen3-vl-2b-instruct-q4_k_m');
    await repo.install(model);
    final installed = await repo.installed();
    final dir = installed[model.id]!;
    expect(File('$dir/model.gguf').existsSync(), isTrue);
    final manifest = jsonDecode(File('$dir/model.json').readAsStringSync()) as Map;
    expect(manifest['backend'], 'llama_mtmd');
    expect(manifest.containsKey('source'), isFalse);
    await repo.remove(model.id);
    expect(await repo.installed(), isEmpty);
  });

  test('external folders are registered by their model.json', () async {
    final ext = Directory('${root.path}/external')..createSync();
    File('${ext.path}/model.json').writeAsStringSync(
      jsonEncode({'id': 'my-encoder', 'name': 'Mine', 'role': 'frame_encoder', 'backend': 'onnx_clip', 'params': {}}),
    );
    final d = await repo.addFolder(ext.path);
    expect(d.id, 'my-encoder');
    expect((await repo.installed())['my-encoder'], ext.path);
    expect((await repo.catalog()).any((m) => m.id == 'my-encoder'), isTrue);
    await expectLater(repo.addFolder(root.path), throwsA(isA<DownloadException>()));
  });
}
