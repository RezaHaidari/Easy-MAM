import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

VideoItem _video(String path) =>
    VideoItem(id: path.hashCode.toRadixString(16), path: path, name: path.split('/').last, addedAt: DateTime(2026));

void main() {
  testWidgets('the library can be browsed by its real folders', (tester) async {
    final h = TestHarness(
      videos: [
        _video('/Users/me/Movies/Trip/beach.mp4'),
        _video('/Users/me/Movies/Trip/dunes.mp4'),
        _video('/Users/me/Movies/Work/demo.mp4'),
      ],
    );
    await pumpApp(tester, h);
    await settle(tester, steps: 5);
    expect(find.text('beach.mp4'), findsOneWidget); // all items

    await tester.tap(find.text('Folders'));
    await settle(tester, steps: 5);
    expect(containerOf(tester).read(settingsProvider).libraryView, LibraryView.folders);
    expect(h.settingsRepo.settings.libraryView, LibraryView.folders); // remembered
    // "/ › Users › me › Movies" is folded into one folder.
    expect(find.text('Movies'), findsOneWidget);
    expect(find.text('beach.mp4'), findsNothing);

    await tester.tap(find.text('Movies'));
    await settle(tester, steps: 5);
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    expect(find.text('2 items'), findsOneWidget);

    await tester.tap(find.text('Trip'));
    await settle(tester, steps: 5);
    expect(find.text('beach.mp4'), findsOneWidget);
    expect(find.text('demo.mp4'), findsNothing);

    // Up through the breadcrumbs.
    await tester.tap(find.widgetWithText(TextButton, 'Folders').last);
    await settle(tester, steps: 5);
    expect(find.text('Movies'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
