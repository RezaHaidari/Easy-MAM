import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_sync_engine.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';

void main() {
  late FakeCloud cloud;
  late Directory cache;
  late CloudSyncEngine engine;

  setUp(() async {
    cloud = await FakeCloud.start();
    cloud.bins.add({'id_bin': 12, 'name': 'Day 1', 'id_parent_bin': 10});
    cache = Directory.systemTemp.createTempSync('emai_sync');
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = ProviderContainer(overrides: h.overrides());
    addTearDown(c.dispose);
    for (var i = 0; i < 200 && c.read(cloudAccountProvider).phase != CloudPhase.signedOut; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await c.read(cloudAccountProvider.notifier).signIn();
    engine = CloudSyncEngine(c.read(cloudApiProvider), cacheDir: cache, windowsNames: true);
  });
  tearDown(() async {
    await cloud.close();
    cache.deleteSync(recursive: true);
  });

  test('folders list as the cloud has them, files download once', () async {
    final top = await engine.list('');
    expect(top.map((e) => (e.name, e.folder)), unorderedEquals([('Archive', true), ('Projects', true)]));
    final projects = await engine.list('Projects');
    expect(projects.first.name, 'Day 1');
    expect(projects.where((e) => !e.folder), hasLength(75));
    // Deeper paths resolve their parents by themselves.
    final fresh = CloudSyncEngine(engine.api, cacheDir: cache);
    expect(await fresh.list('Projects/Day 1'), isEmpty);

    final file = await engine.fetch('Projects/clip3.mp4');
    expect(File(file).readAsStringSync(), 'content-103');
    final downloads = cloud.requests.where((r) => r == 'GET /files/103').length;
    await engine.fetch('Projects/clip3.mp4');
    expect(cloud.requests.where((r) => r == 'GET /files/103'), hasLength(downloads)); // from the cache
  });

  test('folders made and files added there go to the cloud', () async {
    final folder = await engine.create('Projects/New shoot', folder: true);
    expect(folder.folder, isTrue);
    final made = cloud.bins.singleWhere((b) => b['name'] == 'New shoot');
    expect(made['id_parent_bin'], 10);

    final local = File('${cache.path}/beach.mp4')..writeAsBytesSync(List.filled(2500, 65));
    final added = await engine.create('Projects/New shoot/beach.mp4', folder: false, localFile: local.path);
    expect(added.size, 2500);
    final asset = cloud.assets.singleWhere((a) => a['name'] == 'beach.mp4');
    expect(asset['id_parent_bin'], made['id_bin']);
    expect(cloud.files[asset['id_asset']], hasLength(2500));
    expect((await engine.list('Projects/New shoot')).single.name, 'beach.mp4');

    // A new version: a new asset; the old one goes to the recycle bin.
    local.writeAsBytesSync(List.filled(1200, 66));
    final replaced = await engine.replace('Projects/New shoot/beach.mp4', local.path);
    expect(replaced.id, isNot(added.id));
    expect(cloud.deleted.single['name'], 'beach.mp4');
    expect(cloud.assets.where((a) => a['name'] == 'beach.mp4'), hasLength(1));
  });

  test('renames, moves and deletes reach the cloud', () async {
    await engine.list('Projects');
    await engine.rename('Projects/clip1.mp4', 'Projects/Opening.mp4');
    expect(cloud.assets.firstWhere((a) => a['id_asset'] == 101)['name'], 'Opening.mp4');
    await engine.rename('Projects/Opening.mp4', 'Archive/Opening.mp4');
    expect(cloud.assets.firstWhere((a) => a['id_asset'] == 101)['id_parent_bin'], 11);
    await engine.rename('Projects/Day 1', 'Archive/Day one');
    final day = cloud.bins.singleWhere((b) => b['id_bin'] == 12);
    expect((day['name'], day['id_parent_bin']), ('Day one', 11));

    await engine.delete('Archive/Opening.mp4');
    expect(cloud.deleted.single['id_asset'], 101);
    await engine.delete('Archive/Day one');
    expect(cloud.bins.where((b) => b['id_bin'] == 12), isEmpty);
    await expectLater(engine.delete(''), throwsA(isA<CloudException>()));
  });

  test('changes in the cloud are found in folders listed before', () async {
    await engine.list('Projects');
    expect(engine.listedFolders, ['', 'Projects']);
    cloud.assets.removeWhere((a) => a['id_asset'] == 102);
    cloud.assets.firstWhere((a) => a['id_asset'] == 104)['file_size'] = 1;
    cloud.assets.add({'id_asset': 500, 'name': 'new.mp4', 'type': 'Video', 'id_parent_bin': 10, 'file_size': 9});
    cloud.bins.add({'id_bin': 13, 'name': 'Day 2', 'id_parent_bin': 10});
    final changes = (await engine.changes('Projects'))!;
    expect(changes.added.map((e) => e.name), unorderedEquals(['Day 2', 'new.mp4']));
    expect(changes.updated.single.name, 'clip4.mp4');
    expect(changes.removed, ['clip2.mp4']);
    expect((await engine.changes('Projects'))!.isEmpty, isTrue);

    // A folder gone from the cloud.
    cloud.bins.removeWhere((b) => b['id_bin'] == 12);
    await engine.list('Projects/Day 1').catchError((_) => <SyncEntry>[]);
  });

  test('same names in a folder are told apart, and names are safe for Windows', () async {
    cloud.assets.add({'id_asset': 600, 'name': 'clip1.mp4', 'type': 'Video', 'id_parent_bin': 11});
    cloud.assets.add({'id_asset': 601, 'name': 'clip1.mp4', 'type': 'Video', 'id_parent_bin': 11});
    cloud.assets.add({
      'id_asset': 602,
      'name': 'what? a: "take"',
      'extension': 'mov',
      'type': 'Video',
      'id_parent_bin': 11,
    });
    final names = (await engine.list('Archive')).map((e) => e.name).toList();
    expect(names, containsAll(['clip1.mp4', 'clip1 (2).mp4', 'what- a- -take-.mov']));
  });

  test('the top lists only its own files (the server lists every file of the project there)', () async {
    cloud.topListsEverything = true;
    cloud.assets.add({'id_asset': 800, 'name': 'loose.mp4', 'type': 'Video', 'id_parent_bin': null});
    final top = await engine.list('');
    expect(top.where((e) => !e.folder).map((e) => e.name), ['loose.mp4']);
    expect((await engine.list('Projects')).where((e) => !e.folder), hasLength(75));
  });
}
