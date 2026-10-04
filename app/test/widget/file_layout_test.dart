import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'image_flow_test.dart' show sampleImage;

void main() {
  Future<void> show(WidgetTester tester, Size size, FileLayout layout) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = TestHarness(
      settings: AppSettings(libraryLayout: layout),
      videos: [
        sampleVideo(),
        sampleVideo(id: 'v2'),
        sampleImage(),
      ],
    );
    await tester.pumpWidget(ProviderScope(overrides: h.overrides(), child: const EasyMamApp()));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final (name, size) in [('desktop', const Size(1440, 920)), ('phone', const Size(390, 844))]) {
    for (final layout in FileLayout.values) {
      testWidgets('the library shows its files as ${layout.name} on a $name', (tester) async {
        await show(tester, size, layout);
        expect(tester.takeException(), isNull);
        expect(find.text('Holiday trip v1.mp4'), findsOneWidget);
        expect(find.text('Holiday trip v2.mp4'), findsOneWidget);
        // The list's details: size of the frame and the date added.
        if (layout == FileLayout.list) expect(find.textContaining('1920×1080'), findsNWidgets(3));
      });
    }
  }

  testWidgets('the view switch changes the layout and keeps it', (tester) async {
    await show(tester, const Size(1440, 920), FileLayout.large);
    await tester.tap(find.byTooltip('List'));
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
    expect(container.read(settingsProvider).libraryLayout, FileLayout.list);
    expect(find.byIcon(Icons.more_horiz), findsNWidgets(3)); // a menu on each row
    await tester.tap(find.byTooltip('Small icons'));
    await tester.pump();
    expect(container.read(settingsProvider).libraryLayout, FileLayout.small);
  });
}
