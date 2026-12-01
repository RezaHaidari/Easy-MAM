import 'package:easy_mam/app/app.dart';
import 'package:flutter/foundation.dart';
import 'package:easy_mam/shared/layout/app_frame.dart';
import 'package:easy_mam/shared/layout/bottom_tabs.dart';
import 'package:easy_mam/shared/layout/nav_rail.dart';
import 'package:easy_mam/shared/ui/ui.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:easy_mam/features/workspace/widgets/phone_player.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show settle;
import 'image_flow_test.dart' show sampleImage;

/// Every page on phones and tablets (as on iOS): nothing overflows, and the navigation
/// follows the web's widths (bottom tabs under 768 pt, the rail from 768 pt).
void main() {
  const sizes = {
    'iPhone portrait': Size(393, 852),
    'iPhone landscape': Size(852, 393),
    'iPhone SE': Size(375, 667),
    'iPad portrait': Size(834, 1194),
    'iPad landscape': Size(1194, 834),
  };
  const routes = ['/local', '/search', '/local/models', '/activity', '/settings', '/local/video/v1', '/local/image/i1'];

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    testWidgets('every page fits an $name', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final h = TestHarness(
        videos: [
          sampleVideo(indexedWith: 'fake'),
          sampleImage(),
        ],
        mobile: true,
      );
      final report = FlutterError.onError;
      FlutterError.onError = (details) {
        debugPrint('LAYOUT ${details.toString().split('\n').where((l) => l.contains('file:///')).take(2).join(' | ')}');
        report?.call(details);
      };
      addTearDown(() => FlutterError.onError = report);
      for (final route in routes) {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(route),
            overrides: h.overrides(),
            child: EasyMamApp(initialLocation: route),
          ),
        );
        await settle(tester, steps: 10);
        final error = tester.takeException();
        if (error is FlutterError) debugPrint(error.toStringDeep());
        expect(error, isNull, reason: '$route on an $name');
        final phoneWidth = size.width < 768;
        final detail = route.startsWith('/local/video') || route.startsWith('/local/image');
        // A phone on its side gives videos and images the whole screen.
        final sideways = size.shortestSide < 600 && size.width > size.height;
        final framed = !(sideways && detail);
        expect(find.byType(AppFrame), framed ? findsOneWidget : findsNothing, reason: route);
        expect(find.byType(BottomTabs), framed && phoneWidth ? findsOneWidget : findsNothing, reason: route);
        expect(find.byType(NavRail), framed && !phoneWidth ? findsOneWidget : findsNothing, reason: route);
      }
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('phone detail pages: every tab, the keyboard and the image sheet fit', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.view.physicalSize = const Size(375, 667) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final h = TestHarness(
      videos: [
        sampleVideo(indexedWith: 'fake'),
        sampleImage(),
      ],
      mobile: true,
    );
    Future<void> open(String route) async {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(route),
          overrides: h.overrides(),
          child: EasyMamApp(initialLocation: route),
        ),
      );
      await settle(tester, steps: 10);
    }

    await open('/local/video/v1');
    expect(find.byType(PhonePlayer), findsOneWidget);
    for (final tab in ['Search', 'Script', 'Transcript', 'Keywords', 'On screen', 'People']) {
      // Tabs that do not fit are under "More".
      if (find.text(tab).evaluate().isEmpty) {
        await tester.tap(find.text('More').first);
        await settle(tester, steps: 25);
      }
      await tester.tap(find.text(tab).last);
      await settle(tester, steps: 25);
      expect(tester.takeException(), isNull, reason: tab);
    }
    // Typing a search with the keyboard up.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    await tester.tap(find.text('Search').first);
    await settle(tester, steps: 5);
    expect(tester.takeException(), isNull, reason: 'keyboard');
    tester.view.resetViewInsets();
    await settle(tester, steps: 5);

    // Full screen: only the player; the panels open from the side.
    await tester.tap(find.byTooltip('Full screen'));
    await settle(tester, steps: 5);
    expect(find.byType(MamTabs), findsNothing);
    await tester.tap(find.byTooltip('Script'));
    await settle(tester, steps: 10);
    expect(find.byType(MamTabs), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'full screen');

    await open('/local/image/i1');
    final sheet = find.byType(DraggableScrollableSheet);
    expect(sheet, findsOneWidget);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -400));
    await settle(tester, steps: 10);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 600));
    await settle(tester, steps: 10);
    expect(tester.takeException(), isNull, reason: 'image sheet');
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
}
