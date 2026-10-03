import 'dart:io';

import 'package:easy_mam/app/providers.dart';
import 'package:easy_mam/data/db/item_store.dart';
import 'package:easy_mam/domain/entities/library_source.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:easy_mam/features/library/media_files.dart';
import 'package:easy_mam/features/library/sources_controller.dart';
import 'package:easy_mam/platform/background_work.dart';
import 'package:easy_mam/platform/platform_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../helpers/fakes.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('emai_sources'));
  tearDown(() => dir.deleteSync(recursive: true));

  File touch(String name) => File(p.join(dir.path, name))
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(const [0]);

  Future<ProviderContainer> start(WidgetTester tester, TestHarness h) async {
    final container = ProviderContainer(overrides: h.overrides());
    addTearDown(container.dispose);
    container.read(libraryProvider);
    container.read(sourcesProvider);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    return container;
  }

  /// Real file I/O and the fake engine's timers both get to run.
  Future<void> settle(WidgetTester tester, [int ms = 200]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump(Duration(milliseconds: ms));
  }

  testWidgets('a watched folder adds new files where they are and drops deleted ones', (tester) async {
    touch('trip/beach.mp4');
    touch('trip/day 2/sunset.jpg');
    touch('trip/notes.txt');
    final h = TestHarness();
    final c = await start(tester, h);
    final sources = c.read(sourcesProvider.notifier);
    await tester.runAsync(() => sources.watchFolder(p.join(dir.path, 'trip')));
    await settle(tester, 400);

    List<VideoItem> items() => c.read(libraryProvider).videos;
    expect(items().map((v) => v.name), unorderedEquals(['beach.mp4', 'sunset.jpg']));
    expect(items().every((v) => v.sourceId == c.read(sourcesProvider).folders.single.id), isTrue);
    expect(items().map((v) => v.path), contains(p.join(dir.path, 'trip', 'beach.mp4'))); // not copied
    expect(h.library.sources.single.kind, SourceKind.folder); // saved

    // A new file appears and one is deleted.
    File(p.join(dir.path, 'trip', 'day 2', 'sunset.jpg')).deleteSync();
    touch('trip/clip.mov');
    await tester.runAsync(() => sources.scan(c.read(sourcesProvider).folders.single.id));
    await settle(tester, 400);
    expect(items().map((v) => v.name), unorderedEquals(['beach.mp4', 'clip.mov']));

    // Removed by the user: not added again; stopping the source empties the library.
    final beach = items().firstWhere((v) => v.name == 'beach.mp4');
    await tester.runAsync(() => c.read(libraryProvider.notifier).removeByUser(beach.id));
    await tester.runAsync(() => sources.scan(c.read(sourcesProvider).folders.single.id));
    await settle(tester);
    expect(items().map((v) => v.name), ['clip.mov']);
    expect(File(beach.path).existsSync(), isTrue); // the file itself stays
    await tester.runAsync(() => sources.remove(c.read(sourcesProvider).folders.single.id));
    await settle(tester);
    expect(items(), isEmpty);
    expect(h.platform.forgotten, [p.join(dir.path, 'trip')]);
  });

  testWidgets('the Photos library is read in place and followed', (tester) async {
    final h = TestHarness(mobile: true);
    PhotoAsset asset(String id, {bool video = false}) =>
        PhotoAsset(id: id, isVideo: video, name: '$id.${video ? 'MOV' : 'HEIC'}', width: 4032, height: 3024);
    h.platform.photos.addAll({'A1': asset('A1'), 'B2': asset('B2', video: true)});
    h.platform.albums = {
      'Holiday': ['A1'],
    };
    final c = await start(tester, h);
    final sources = c.read(sourcesProvider.notifier);
    expect(await tester.runAsync(sources.watchPhotos), PhotosWatchResult.on);
    await settle(tester, 400);

    List<VideoItem> items() => c.read(libraryProvider).videos;
    expect(items().map((v) => v.path), unorderedEquals(['photos://A1', 'photos://B2']));
    final a1 = items().firstWhere((v) => v.assetId == 'A1');
    expect(a1.contentKey, photoKey('A1'));
    expect(c.read(libraryProvider).store.ids(const LibraryQuery(album: 'Holiday')), [a1.id]);
    expect(a1.posterPath, isNotNull); // drawn by Photos
    expect(h.platform.watchingPhotos, isTrue);

    // Analysis reads a written-out copy, under the item's own key.
    // (New items are analysed by themselves.)
    for (var i = 0; i < 30 && c.read(libraryProvider).byId(a1.id)!.analyzedDepth == null; i++) {
      await settle(tester, 100);
    }
    expect(h.platform.materialized, contains('A1'));
    expect(c.read(libraryProvider).byId(a1.id)!.analyzedDepth, isNotNull);
    final request = h.engine.imageRequests.firstWhere((r) => r.key == photoKey('A1'));
    expect(p.dirname(request.image), c.read(appPathsProvider).originalsDir.path);

    // A photo is taken and another deleted while the app runs.
    h.platform.photos
      ..remove('B2')
      ..['C3'] = asset('C3');
    h.platform.photosChangedEvents.add(null);
    await settle(tester, 2600); // changes are read once they settle
    await settle(tester, 300);
    expect(items().map((v) => v.path), unorderedEquals(['photos://A1', 'photos://C3']));
    expect(h.engine.forgotten, contains(photoKey('B2')));
  });

  testWidgets('without access to Photos nothing is watched', (tester) async {
    final h = TestHarness(mobile: true)..platform.photoAccess = PhotosAccess.denied;
    final c = await start(tester, h);
    expect(await tester.runAsync(c.read(sourcesProvider.notifier).watchPhotos), PhotosWatchResult.denied);
    expect(c.read(sourcesProvider).photos, isNull);
  });

  testWidgets('files added one by one leave the library when deleted, and follow moves', (tester) async {
    final kept = touch('a/kept.mp4');
    final gone = touch('a/gone.jpg');
    final old = p.join(dir.path, 'old', 'moved.mp4');
    final h = TestHarness(
      videos: [
        for (final (i, path) in [kept.path, gone.path, old].indexed)
          VideoItem(id: 'x$i', path: path, name: p.basename(path), addedAt: DateTime(2026)),
      ],
    );
    touch('new/moved.mp4');
    h.platform.moved = {p.join(dir.path, 'old'): p.join(dir.path, 'new')};
    gone.deleteSync();
    final c = await start(tester, h);
    await settle(tester, 300);
    expect(c.read(libraryProvider).videos.map((v) => v.path), [kept.path, p.join(dir.path, 'new', 'moved.mp4')]);
  });

  testWidgets('a background refresh finds new files; they are analysed once the app is open', (tester) async {
    touch('cam/one.jpg');
    final h = TestHarness(mobile: true);
    final c = await start(tester, h);
    c.read(backgroundWorkProvider);
    await tester.runAsync(() => c.read(sourcesProvider.notifier).watchFolder(p.join(dir.path, 'cam')));
    await settle(tester, 400);
    expect(h.platform.scheduled, (true, true)); // the system wakes the app while watching

    // Leave the app; the system wakes it later and a new photo is there.
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    touch('cam/two.jpg');
    h.platform.bgTasks.add('refresh');
    for (var i = 0; i < 20 && h.platform.finishedTasks.isEmpty; i++) {
      await settle(tester, 100);
    }
    final two = c.read(libraryProvider).videos.firstWhere((v) => v.name == 'two.jpg');
    expect(two.analyzedDepth, isNull); // describing waits for the app
    expect(two.pendingAnalysis, isTrue);
    expect(h.platform.finishedTasks, ['refresh']);

    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    for (var i = 0; i < 20 && c.read(libraryProvider).byId(two.id)!.analyzedDepth == null; i++) {
      await settle(tester, 100);
    }
    expect(c.read(libraryProvider).byId(two.id)!.analyzedDepth, isNotNull);
    await settle(tester, 2500); // file events of the test's own writes settle
  });
}
