import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:easy_mam/shared/ui/results/asset_card.dart';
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
    await tester.pumpWidget(ProviderScope(overrides: h.overrides(), child: const EasyMamApp(initialLocation: '/local')));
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
    await tester.tap(find.byTooltip('Photo wall'));
    await tester.pump();
    expect(container.read(settingsProvider).libraryLayout, FileLayout.wall);
    expect(find.byType(PhotoWallTile), findsNWidgets(3));
    await tester.tap(find.byTooltip('Filmstrip'));
    await tester.pump();
    expect(container.read(settingsProvider).libraryLayout, FileLayout.filmstrip);
    expect(find.byType(FilmstripRow), findsNWidgets(3));
    expect(find.textContaining('1920×1080 FHD'), findsNWidgets(3));
  });

  test('the photo wall fills each row exactly, the last at its natural height', () {
    final ratios = [16 / 9, 4 / 3, 1.0, 3 / 2, 16 / 9, 0.75, 10.0];
    final wall = JustifiedLayout(
      width: 1000,
      target: 200,
      gap: 6,
      ratioAt: (i) => i < ratios.length ? ratios[i] : null,
    );
    final rows = [for (var i = 0; wall.row(i) != null; i++) wall.row(i)!];
    expect(rows.fold<int>(0, (n, r) => n + r.length), ratios.length);
    for (final r in rows.take(rows.length - 1)) {
      final used = r.widths.fold<double>(0, (a, b) => a + b) + 6 * (r.length - 1);
      expect(used, closeTo(1000, 0.001));
      expect(r.height, greaterThan(0));
    }
    expect(rows.last.height, lessThanOrEqualTo(200));
    // A very wide picture is held to 3.2:1.
    final last = rows.last;
    expect(last.widths.last / last.height, closeTo(3.2, 0.001));
    expect(wall.rowOf(4), isNotNull);
    expect(wall.row(rows.length), isNull);
    expect(resolutionClass(3840, 2160), 'UHD');
    expect(resolutionClass(1920, 1080), 'FHD');
    expect(resolutionClass(1080, 1920), 'FHD'); // portrait
    expect(resolutionClass(640, 480), 'SD');
  });
}
