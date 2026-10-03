import 'dart:io';

import 'package:easy_mam/core/app_paths.dart';
import 'package:easy_mam/data/db/item_store.dart';
import 'package:easy_mam/features/library/media_scan.dart';
import 'package:easy_mam/features/library/source_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('emai_scan'));
  tearDown(() => dir.deleteSync(recursive: true));

  void write(String name, List<int> bytes) => File(p.join(dir.path, name))
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);

  List<String> found(ScanRules rules) =>
      [for (final f in scanFolder(dir.path, rules)) p.relative(f.path, from: dir.path)]..sort();

  test('only real photos and videos: developer, app and hidden folders are not entered', () {
    final big = List.filled(80 * 1024, 1);
    write('Movies/trip.mp4', big);
    write('Movies/clip.ts', [...transportStreamHeader(), ...big]); // a real transport stream
    write('code/app/main.ts', 'export const x = 1;'.codeUnits); // TypeScript
    write('code/node_modules/pkg/clip.mp4', big);
    write('code/.git/objects/x.png', big);
    write('Apps/Tool.app/Contents/Resources/icon.png', big);
    write('Pictures/photo.jpg', big);
    write('Pictures/.hidden.jpg', big);
    write('Pictures/icon.png', [1, 2, 3]); // a tiny icon
    write('Library/Caches/thumb.jpg', big);

    // ("Caches" is never entered either.)
    expect(found(const ScanRules()), ['Movies/clip.ts', 'Movies/trip.mp4', 'Pictures/icon.png', 'Pictures/photo.jpg']);
    // A whole home folder: also no Library and no small images.
    expect(found(const ScanRules(everything: true)), ['Movies/clip.ts', 'Movies/trip.mp4', 'Pictures/photo.jpg']);
  });

  test('changes in a watched home folder are dropped unless they can be media', () {
    const home = '/Users/me';
    const rules = ScanRules(everything: true, ownData: '/Users/me/Library/Application Support/app');
    bool watches(String path) => rules.watches(home, path);
    expect(watches('/Users/me/Pictures/beach.jpg'), isTrue);
    expect(watches('/Users/me/Movies/New Trip'), isTrue); // maybe a folder copied in
    expect(watches('/Users/me/Library/Caches/thumb.jpg'), isFalse);
    expect(watches('/Users/me/code/app/node_modules/x/clip.mp4'), isFalse);
    expect(watches('/Users/me/Downloads/movie.mp4.crdownload'), isFalse);
    expect(watches('/Users/me/Documents/notes.txt'), isFalse);
    expect(watches('/Users/me/.config/x.png'), isFalse);
    expect(watches('/Users/me/Apps/Tool.app/Contents/icon.png'), isFalse);
    expect(watches('/elsewhere/a.jpg'), isFalse);
    // A watched folder (not a whole home) may have its own Library.
    expect(const ScanRules().watches('/Volumes/Media', '/Volumes/Media/Library/a.jpg'), isTrue);
  });

  test('a folder sync adds, keeps, updates and removes in one pass', () {
    final big = List.filled(80 * 1024, 1);
    write('w/a.mp4', big);
    write('w/b.jpg', big);
    final db = p.join(dir.path, 'library.db');
    final store = ItemStore.open(db, AppPaths(dir));
    FolderSyncResult sync() => syncFolder(
      FolderSyncJob(
        dbFile: db,
        root: dir.path,
        documents: null,
        sourceId: 'f1',
        folder: p.join(dir.path, 'w'),
        rules: const ScanRules(),
        excluded: {p.join(dir.path, 'w', 'excluded.jpg')},
      ),
    );

    var r = sync();
    expect(r.added, 2);
    store.invalidate();
    expect(store.count(), 2);

    write('w/c.mov', big);
    write('w/excluded.jpg', big);
    File(p.join(dir.path, 'w', 'b.jpg')).deleteSync();
    File(p.join(dir.path, 'w', 'a.mp4'))
      ..writeAsBytesSync([...big, 1])
      ..setLastModifiedSync(DateTime.now().add(const Duration(minutes: 1)));
    r = sync();
    store.invalidate();
    expect(r.added, 1);
    expect(r.removed.map((v) => v.name), ['b.jpg']);
    expect(r.changed, hasLength(1));
    expect({for (final v in store.all()) v.name}, {'a.mp4', 'c.mov'});
    expect(store.all().every((v) => v.sourceId == 'f1'), isTrue);
    store.close();
  });

  test('a library of 100 000 items is paged, counted and queued quickly', () {
    final store = ItemStore.open(p.join(dir.path, 'big.db'), AppPaths(dir));
    final t = DateTime(2026);
    final watch = Stopwatch()..start();
    // (Inserted through the same path a sync uses.)
    store.db.transaction(() {
      final insert = store.db.prepare(
        'INSERT INTO items(id, path, dir, name, kind, added, pending, data) VALUES (?, ?, ?, ?, ?, ?, 1, ?)',
      );
      for (var i = 0; i < 100000; i++) {
        final path = '/m/${i ~/ 1000}/f$i.jpg';
        insert.run([
          'i$i',
          path,
          '/m/${i ~/ 1000}',
          'f$i.jpg',
          1,
          t.millisecondsSinceEpoch + i,
          '{"id":"i$i","path":"$path","name":"f$i.jpg","added_at":"2026-01-01T00:00:00.000","kind":"image"}',
        ]);
      }
    });
    final inserted = watch.elapsedMilliseconds;
    watch.reset();
    expect(store.count(), 100000);
    expect(store.page(const LibraryQuery(), offset: 50000, limit: 120), hasLength(120));
    expect(store.nextPending(), 'i99999');
    expect(store.dirStats(), hasLength(100));
    expect(store.pendingCount(), 100000);
    expect(watch.elapsedMilliseconds, lessThan(2000), reason: 'queries');
    expect(inserted, lessThan(10000), reason: 'insert');
    store.close();
  });
}
