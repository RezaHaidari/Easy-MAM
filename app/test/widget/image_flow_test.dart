import 'dart:async';
import 'dart:io';

import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/features/image_viewer/image_page.dart';
import 'package:easy_mam/features/image_viewer/keywords.dart';
import 'package:easy_mam/features/image_viewer/mask_art.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

VideoItem sampleImage({String id = 'i1'}) => VideoItem(
  id: id,
  path: (File('${Directory.systemTemp.path}/emai_widget_test_$id.jpg')..writeAsBytesSync(const [0])).path,
  name: 'Snack ad $id.jpg',
  addedAt: DateTime(2026, 9, 1),
  kind: MediaKind.image,
  width: 1920,
  height: 1080,
);

void main() {
  test('keywords light up the objects they name', () {
    Annotation object(String label, List<String> keywords) =>
        Annotation(id: label, kind: 'object', start: 0, end: 0, label: label, text: label, keywords: keywords);
    final man = object('man in beige jacket', ['man', 'person']);
    final bag = object("Lay's chip bag", ['chips']);
    expect(keywordMatchesObject('man in a beige jacket', man), isTrue); // same thing, other words
    expect(keywordMatchesObject('man', man), isTrue);
    expect(keywordMatchesObject('chips', bag), isTrue);
    expect(keywordMatchesObject("lay's chip bags", bag), isTrue);
    expect(keywordMatchesObject('living room', man), isFalse);
    expect(keywordMatchesObject('orange armchair', bag), isFalse);
  });

  test('a folder import finds videos and images, skipping hidden files', () async {
    final dir = await Directory.systemTemp.createTemp('emai_folder');
    addTearDown(() => dir.delete(recursive: true));
    for (final name in ['a.jpg', 'b.PNG', 'clip.mp4', 'notes.txt', '.hidden.jpg', 'sub/c.webp', '.cache/d.jpg']) {
      File('${dir.path}/$name')
        ..createSync(recursive: true)
        ..writeAsBytesSync(const [0]);
    }
    final found = await LibraryController.mediaInFolder(dir.path);
    expect(found.map((f) => f.substring(dir.path.length + 1)).toList(), ['a.jpg', 'b.PNG', 'clip.mp4', 'sub/c.webp']);
    expect((await LibraryController.mediaInFolder(dir.path, recursive: false)).length, 3);
  });

  testWidgets('imported images are analysed; the library filters videos and images', (tester) async {
    final h = TestHarness(videos: [sampleVideo()]);
    await pumpApp(tester, h);
    final image = File('${Directory.systemTemp.path}/emai_widget_test_new.jpg')..writeAsBytesSync(const [0]);
    await containerOf(tester).read(libraryProvider.notifier).addFiles([image.path]);
    await settle(tester, steps: 30);
    final added = h.library.videos.firstWhere((v) => v.isImage);
    expect(added.kind, MediaKind.image);
    expect(h.engine.imageRequests.single.image, image.path);
    expect(added.objectCount, 3);
    expect(find.text('3 objects'), findsOneWidget);

    await tester.tap(find.text('Images · 1'));
    await tester.pump();
    expect(find.text('Holiday trip v1.mp4'), findsNothing);
    expect(find.text('emai_widget_test_new.jpg'), findsOneWidget);
  });

  testWidgets('selecting a keyword highlights the matching object; search hits open it selected', (tester) async {
    final h = TestHarness(videos: [sampleImage()]);
    await pumpApp(tester, h, location: '/image/i1');
    unawaited(containerOf(tester).read(libraryProvider.notifier).analyze('i1'));
    await settle(tester, steps: 30);
    expect(find.text('Keywords'), findsWidgets);

    // The Keywords tab groups what was found; choosing one selects that object.
    await tester.tap(find.widgetWithText(FilterChip, "Lay's chip bag").first);
    await tester.pump();
    MaskPainter painter() =>
        tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<MaskPainter>().single;
    expect(painter().selected, {'objects-3'});
    expect(find.textContaining('Clear selection'), findsOneWidget);

    // Escape clears it.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(painter().selected, isEmpty);

    // Opening from a search result pre-selects the matched object.
    GoRouter.of(tester.element(find.byType(ImagePage))).go('/');
    await tester.pump();
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/image/i1?select=objects-2');
    await settle(tester, steps: 10);
    expect(tester.widget<ImagePage>(find.byType(ImagePage)).select, 'objects-2');
    expect(painter().selected, {'objects-2'});
  });
}
