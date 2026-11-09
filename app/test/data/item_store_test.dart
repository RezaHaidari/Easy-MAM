import 'dart:io';

import 'package:easy_mam/core/app_paths.dart';
import 'package:easy_mam/data/db/item_store.dart';
import 'package:easy_mam/data/db/library_overview.dart';
import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  late ItemStore store;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('emai_store');
    store = ItemStore.open(p.join(dir.path, 'library.db'), AppPaths(dir));
  });
  tearDown(() {
    store.close();
    dir.deleteSync(recursive: true);
  });

  VideoItem item(int i, {bool image = false, String folder = '/media/a'}) => VideoItem(
    id: 'v$i',
    path: '$folder/clip$i.${image ? 'jpg' : 'mp4'}',
    name: 'clip$i',
    addedAt: DateTime.fromMillisecondsSinceEpoch(1000000 + i),
    kind: image ? MediaKind.image : MediaKind.video,
    pendingAnalysis: i.isEven,
  );

  test('items are stored, paged newest first, counted and found', () {
    store.putAll([for (var i = 0; i < 250; i++) item(i, image: i % 5 == 0, folder: i < 100 ? '/media/a' : '/media/b')]);
    expect(store.count(), 250);
    expect(store.count(const LibraryQuery(kind: KindFilter.images)), 50);
    expect(store.count(const LibraryQuery(dir: '/media/a')), 100);
    expect(store.ids(const LibraryQuery(), limit: 3), ['v249', 'v248', 'v247']);
    expect(store.page(const LibraryQuery(), offset: 248, limit: 5).map((v) => v.id), ['v1', 'v0']);
    expect(store.byPath('/media/b/clip121.mp4')?.id, 'v121');
    expect(store.existing(['/media/a/clip3.mp4', '/nope.mp4']), {'/media/a/clip3.mp4'});
    expect(store.neighbour('v10', const LibraryQuery(), 1), 'v9');
    expect(store.neighbour('v10', const LibraryQuery(), -1), 'v11');
    expect({for (final d in store.dirStats()) d.dir: d.count}, {'/media/a': 100, '/media/b': 150});

    // The queue: newest pending first, an item asked for jumps ahead.
    expect(store.nextPending(), 'v248');
    store.prioritize('v2');
    expect(store.nextPending(), 'v2');
    expect(store.nextPending(skip: {'v2'}), 'v248');
    expect(store.pendingCount(), 125);

    final gone = store.delete(['v0', 'v1']);
    expect(gone.map((v) => v.id), ['v0', 'v1']);
    expect(store.count(), 248);
    expect(store.get('v0'), isNull);
  });

  test('lists sort by name, size and length; favourites and recently opened are collections', () {
    store.putAll([
      for (var i = 0; i < 5; i++)
        VideoItem(
          id: 'v$i',
          path: '/m/clip$i.mp4',
          name: 'clip ${'edcba'[i]}',
          addedAt: DateTime.fromMillisecondsSinceEpoch(1000000 + i),
          size: i * 10,
          durationSec: (i * 7 % 5).toDouble(),
        ),
    ]);
    List<String> order(LibrarySort s) => store.ids(LibraryQuery(sort: s), limit: 10);
    expect(order(LibrarySort.newest), ['v4', 'v3', 'v2', 'v1', 'v0']);
    expect(order(LibrarySort.oldest), ['v0', 'v1', 'v2', 'v3', 'v4']);
    expect(order(LibrarySort.nameAz), ['v4', 'v3', 'v2', 'v1', 'v0']); // a, b, c, d, e
    expect(order(LibrarySort.nameZa).first, 'v0');
    expect(order(LibrarySort.largest).first, 'v4');
    expect(order(LibrarySort.longest).first, 'v2'); // 14 % 5 = 4
    expect(order(LibrarySort.shortest).first, 'v0');

    const favorites = LibraryQuery(collection: LibraryCollection.favorites);
    store.setFavorite(['v1', 'v3'], true);
    expect(store.isFavorite('v1'), isTrue);
    expect(store.count(favorites), 2);
    expect(store.favoriteCount, 2);
    store.setFavorite(['v1'], false);
    expect(store.ids(favorites), ['v3']);

    const recent = LibraryQuery(collection: LibraryCollection.recent);
    store.markOpened('v0');
    store.markOpened('v2');
    store.markOpened('v0');
    expect(store.ids(recent), ['v0', 'v2']);
    expect(store.count(recent), 2);
  });

  test('markers and trims are kept per item, in time order, and go with it', () {
    store.putAll([item(1), item(2)]);
    final trim = store.saveMark('v1', (id: 0, name: 'Opening', start: 4, end: 9.5, note: 'wide', marker: false));
    store.saveMark('v1', (id: 0, name: 'Goal', start: 2, end: 7, note: '', marker: true));
    store.saveMark('v2', (id: 0, name: 'Other', start: 1, end: 0, note: '', marker: true));
    expect(store.marks('v1').map((m) => m.name), ['Goal', 'Opening']);
    expect(store.marks('v1').first.end, 0); // a marker has no end
    store.saveMark('v1', (id: trim, name: 'Opening titles', start: 3, end: 9.5, note: 'wide', marker: false));
    expect(store.marks('v1').map((m) => (m.name, m.start)), [('Goal', 2.0), ('Opening titles', 3.0)]);
    store.deleteMark(trim);
    expect(store.marks('v1').map((m) => m.name), ['Goal']);
    store.delete(['v1']);
    expect(store.marks('v1'), isEmpty);
    expect(store.marks('v2'), hasLength(1));
  });

  test('starred cloud files are kept per server and project, newest first', () {
    store.setCloudFavorite('https://a', 7, 101, {'id_asset': 101, 'name': 'one.mp4'});
    store.setCloudFavorite('https://a', 7, 102, {'id_asset': 102, 'name': 'two.mp4'});
    store.setCloudFavorite('https://a', 8, 103, {'id_asset': 103, 'name': 'other project.mp4'});
    expect(store.cloudFavorites('https://a', 7).map((j) => j['name']), ['two.mp4', 'one.mp4']);
    store.setCloudFavorite('https://a', 7, 102, null);
    expect(store.cloudFavorites('https://a', 7).map((j) => j['id_asset']), [101]);
    expect(store.cloudFavorites('https://b', 7), isEmpty);
  });

  test('an older library.json moves into the database once', () {
    final json = File(p.join(dir.path, 'library.json'))
      ..writeAsStringSync(
        '{"schema":1,"videos":[{"id":"a","path":"/x/a.mp4","name":"a.mp4","added_at":"2026-01-01T00:00:00.000"}]}',
      );
    expect(store.importJson(json), 1);
    expect(store.get('a')?.path, '/x/a.mp4');
    expect(json.existsSync(), isFalse);
  });

  test('counts are kept by the database as items come, change and go (any connection)', () {
    (int, int, int) counted() => (store.countWhere('1'), store.countWhere('kind = 1'), store.countWhere('pending = 1'));
    store.putAll([for (var i = 0; i < 40; i++) item(i, image: i % 4 == 0)]);
    expect(store.stats(), counted());
    expect(store.stats(), (40, 10, 20));

    store.put(item(1).copyWith(pendingAnalysis: true)); // an update, not a new item
    store.markPending('kind = 1');
    store.prioritize('v3');
    store.delete(['v0', 'v2', 'v5']);
    expect(store.stats(), counted());

    // A scan writes through its own connection.
    final other = ItemStore.open(store.file, store.paths);
    other.putAll([for (var i = 100; i < 110; i++) item(i, image: true)]);
    other.delete(['v1']);
    other.close();
    expect(store.stats(), counted());
    expect(store.count(), store.stats().$1);
    expect(store.count(const LibraryQuery(kind: KindFilter.videos)), store.countWhere('kind = 0'));
    expect(store.pendingCount(), store.countWhere('pending = 1'));
  });

  test('the overview counts files, analysis, proxies, cloud copies and days without loading items', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 12);
    store.putAll([
      VideoItem(
        id: 'a',
        path: '/m/a.mp4',
        name: 'a',
        addedAt: today,
        durationSec: 600,
        size: 5000,
        posterPath: '/p/a.jpg',
        analyzedDepth: AnalysisDepth.standard,
        proxyPath: '/p/a_proxy.mp4',
        proxyBytes: 700,
      ),
      VideoItem(id: 'b', path: '/m/b.mp4', name: 'b', addedAt: today, durationSec: 300, size: 3000),
      VideoItem(
        id: 'c',
        path: '/m/c.jpg',
        name: 'c',
        kind: MediaKind.image,
        addedAt: today.subtract(const Duration(days: 2)),
        size: 1000,
        posterPath: '/p/c.jpg',
        analyzedDepth: AnalysisDepth.quick,
        pendingAnalysis: true,
      ),
      VideoItem(
        id: 'd',
        path: '/m/d.jpg',
        name: 'd',
        kind: MediaKind.image,
        addedAt: today.subtract(const Duration(days: 40)),
        lastError: 'broken',
      ),
    ]);
    store.setCloudLink('a', CloudLink(server: 's', project: 1, asset: 9, uploaded: now));
    final o = LibraryOverview.read(store.db, since: today.subtract(const Duration(days: 13)));
    expect((o.files, o.videos, o.images), (4, 2, 2));
    expect((o.thumbnails, o.proxies, o.described, o.describedImages, o.describedVideos), (2, 1, 2, 1, 1));
    expect((o.pending, o.failed, o.inCloud), (1, 1, 1));
    expect((o.bytes, o.proxyBytes), (9000, 700));
    expect((o.videoSeconds, o.describedSeconds), (900.0, 600.0));
    expect(o.addedByDay, {
      LibraryOverview.dayOf(today): 2,
      LibraryOverview.dayOf(today.subtract(const Duration(days: 2))): 1,
    });
  });
}
