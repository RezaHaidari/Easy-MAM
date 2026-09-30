import 'package:easy_mam/app/app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show settle;
import 'image_flow_test.dart' show sampleImage;

/// Every page on phones and tablets (as on iOS): nothing overflows, and the navigation
/// matches the width (bottom bar on phones, rail on tablets).
void main() {
  const sizes = {
    'iPhone portrait': Size(393, 852),
    'iPhone landscape': Size(852, 393),
    'iPhone SE': Size(375, 667),
    'iPad portrait': Size(834, 1194),
    'iPad landscape': Size(1194, 834),
  };
  const routes = ['/', '/search', '/models', '/activity', '/settings', '/video/v1', '/image/i1'];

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
        final phone = size.width < 600;
        final detail = route.startsWith('/video') || route.startsWith('/image');
        expect(find.byType(NavigationBar), phone && !detail ? findsOneWidget : findsNothing, reason: route);
        expect(find.byType(NavigationRail), phone ? findsNothing : findsOneWidget, reason: route);
      }
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
