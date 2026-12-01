// Screen parity, app side: signs in to the mock MAM API, then shoots every route of
// parity/routes.json at each of its viewports, in light and dark, into
// parity/app/<route>-<w>x<h>-<theme>.png, for tool/parity/diff.mjs to compare with the web.
//
//   flutter test integration_test/parity_test.dart -d macos \
//     --dart-define=SERVER=http://localhost:5176 --dart-define=PARITY_DIR=$PWD/parity
//
// Routes this app does not have yet (or whose steps it cannot follow) are skipped and listed
// in parity/app/_skipped.json. PARITY_ONLY, PARITY_VIEWPORTS and PARITY_THEMES (comma
// separated dart-defines) narrow the shoot. tool/parity/run.sh runs all of it.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';

import '../test/helpers/fakes.dart';

const _server = String.fromEnvironment('SERVER', defaultValue: 'http://localhost:5176');
const _dirDefine = String.fromEnvironment('PARITY_DIR');
List<String>? _list(String v) => v.isEmpty ? null : v.split(',').map((s) => s.trim()).toList();
final _onlyRoutes = _list(const String.fromEnvironment('PARITY_ONLY'));
final _onlyViewports = _list(const String.fromEnvironment('PARITY_VIEWPORTS'));
final _onlyThemes = _list(const String.fromEnvironment('PARITY_THEMES'));

final _dir = Directory(_dirDefine.isNotEmpty ? _dirDefine : '${Directory.current.path}/parity');
final _out = Directory('${_dir.path}/app');

typedef Json = Map<String, dynamic>;

class _Viewport {
  _Viewport(Json j)
    : name = j['name'] as String,
      size = Size((j['width'] as num).toDouble(), (j['height'] as num).toDouble()),
      dpr = (j['dpr'] as num? ?? 1).toDouble(),
      phone = j['phone'] == true;
  final String name;
  final Size size;
  final double dpr;
  final bool phone;
}

/// A screen that was not shot, or shot somewhere else than asked (a redirect).
final _report = <Json>[];

void _note(String route, _Viewport vp, String theme, String reason, {bool shot = false}) {
  _report.add({'route': route, 'viewport': vp.name, 'theme': theme, 'reason': reason, 'shot': shot});
  debugPrint('parity: $route ${vp.name} $theme: $reason');
}

/// The mock's sign-in page answers at once with a redirect to the app's callback: the
/// browser sheet is not needed, only where it would have gone.
Future<String?> _followSignIn(Uri url) async {
  final http = HttpClient();
  try {
    var at = url;
    for (var hop = 0; hop < 5; hop++) {
      final request = await http.getUrl(at)
        ..followRedirects = false;
      final response = await request.close();
      await response.drain<void>();
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (location == null) return null;
      final next = at.resolve(location);
      if (!next.isScheme('http') && !next.isScheme('https') || next.queryParameters.containsKey('code')) {
        return next.toString();
      }
      at = next;
    }
    return null;
  } finally {
    http.close(force: true);
  }
}

/// Frames until nothing is scheduled for a moment (spinners stop it at [max]).
Future<void> _settle(
  WidgetTester tester, {
  Duration min = const Duration(milliseconds: 600),
  Duration max = const Duration(seconds: 6),
}) async {
  final start = DateTime.now();
  var quiet = 0;
  while (DateTime.now().difference(start) < max) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await tester.pump();
    quiet = tester.binding.hasScheduledFrame ? 0 : quiet + 1;
    if (quiet >= 5 && DateTime.now().difference(start) >= min) break;
  }
}

/// The widget a step's target names: a semantics label, a tooltip or a text.
Finder? _find(Json t) {
  if (t['css'] != null && t['label'] == null && t['name'] == null && t['text'] == null) return null;
  final exact = t['exact'] != false;
  final candidates = <Finder>[
    for (final key in ['label', 'name', 'text'])
      if (t[key] case final String s) ...[
        find.bySemanticsLabel(exact ? RegExp('^${RegExp.escape(s)}\$') : RegExp(RegExp.escape(s))),
        find.byTooltip(s),
        exact ? find.text(s) : find.textContaining(s),
      ],
  ];
  for (final f in candidates) {
    if (f.evaluate().isNotEmpty) return f.at((t['nth'] as num?)?.toInt() ?? 0);
  }
  return null;
}

/// Runs one step of routes.json; the reason it cannot, or null.
Future<String?> _run(WidgetTester tester, Json step) async {
  if (step['wait'] case final num ms) {
    await Future<void>.delayed(Duration(milliseconds: ms.toInt()));
    return null;
  }
  if (step['press'] case final String key) {
    final logical = switch (key) {
      'Escape' => LogicalKeyboardKey.escape,
      'Enter' => LogicalKeyboardKey.enter,
      'Tab' => LogicalKeyboardKey.tab,
      _ => null,
    };
    if (logical == null) return 'key $key is not supported here';
    await tester.sendKeyEvent(logical);
    return null;
  }
  for (final action in ['click', 'rightClick', 'hover', 'waitFor', 'fill']) {
    final target = step[action];
    if (target is! Json) continue;
    final finder = _find(target);
    if (finder == null) return '$action target ${jsonEncode(target)} not found';
    switch (action) {
      case 'click':
        await tester.tap(finder, warnIfMissed: false);
      case 'rightClick':
        await tester.tap(finder, buttons: kSecondaryButton, warnIfMissed: false);
      case 'hover':
        final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await gesture.addPointer(location: tester.getCenter(finder));
        await gesture.removePointer();
      case 'fill':
        await tester.enterText(finder, '${step['value'] ?? ''}');
    }
    return null;
  }
  return 'step ${jsonEncode(step)} is not supported';
}

Future<void> _shoot(GlobalKey key, _Viewport vp, String file) async {
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: vp.dpr);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  File('${_out.path}/$file').writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  final spec = jsonDecode(File('${_dir.path}/routes.json').readAsStringSync()) as Json;
  final viewports = [for (final v in spec['viewports'] as List) _Viewport(v as Json)]
      .where((v) => _onlyViewports == null || _onlyViewports!.contains(v.name));
  final themes = [for (final t in spec['themes'] as List) t as String]
      .where((t) => _onlyThemes == null || _onlyThemes!.contains(t));
  final routes = [for (final r in spec['routes'] as List) r as Json];

  setUpAll(() async {
    _out.createSync(recursive: true);
    // The app signs in to Cloud only: the mock serves Cloud (as it does for the web shoot).
    final http = HttpClient();
    final request = await http.postUrl(Uri.parse('$_server/__mock/mode'));
    request
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'mode': 'Cloud', 'role': 'Owner'}));
    final response = await request.close();
    await response.drain<void>();
    http.close();
    if (response.statusCode != 200) throw StateError('The mock at $_server did not switch to Cloud');
  });

  tearDownAll(() {
    File('${_out.path}/_skipped.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(_report));
  });

  for (final vp in viewports) {
    for (final theme in themes) {
      testWidgets('${vp.name} $theme', (tester) async {
        // Phones get the iOS look (as on Android); desktops and tablets the Mac's.
        debugDefaultTargetPlatformOverride = vp.phone ? TargetPlatform.iOS : TargetPlatform.macOS;
        tester.view.physicalSize = vp.size * vp.dpr;
        tester.view.devicePixelRatio = vp.dpr;
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
        await binding.setSurfaceSize(vp.size);
        // The app's own errors (an overflow, a failed image) are noted on the screen they came
        // from, not failed: the picture still shows how far the port is.
        var current = '(sign-in)';
        final noted = <String>{};
        final onError = FlutterError.onError;
        FlutterError.onError = (details) {
          final what = details.exceptionAsString().split('\n').first;
          if (noted.add('$current $what')) _note(current, vp, theme, 'Flutter error: $what', shot: true);
        };
        try {
          final h = TestHarness(
            settings: AppSettings(
              themeMode: theme == 'light' ? ThemeMode.light : ThemeMode.dark,
              cloudServer: _server,
              // Fully in the cloud, as the web is.
              localAi: false,
              localProcessing: false,
            ),
            mobile: vp.phone,
            signInRequired: true,
          );
          h.platform.onAuthenticate = _followSignIn;
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: ProviderScope(overrides: h.overrides(), child: const EasyMamApp()),
            ),
          );
          await _settle(tester);

          final container = ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
          final account = container.read(cloudAccountProvider.notifier);
          await account.signIn();
          await _settle(tester);
          final state = container.read(cloudAccountProvider);
          if (!state.signedIn) throw StateError('Sign-in to $_server failed: ${state.phase} ${state.error ?? ''}');

          for (final route in routes) {
            final name = route['name'] as String;
            current = name;
            if (_onlyRoutes != null && !_onlyRoutes!.contains(name)) continue;
            if (route['only'] == 'web') continue;
            if (route['viewports'] case final List<Object?> only when !only.contains(vp.name)) continue;
            final file = '$name-${vp.name}-$theme.png';
            final path = (route['appPath'] ?? route['path']) as String;

            final router = GoRouter.of(tester.element(find.byType(Navigator).first));
            final match = router.configuration.findMatch(Uri.parse(path));
            if (match.isError || match.isEmpty) {
              _note(name, vp, theme, 'no route $path in the app');
              continue;
            }
            router.go(path);
            await _settle(tester, min: const Duration(milliseconds: 1500));
            if (router.routerDelegate.currentConfiguration.isError) {
              _note(name, vp, theme, 'route $path ends in an error page');
              continue;
            }

            String? failed;
            for (final step in [for (final s in (route['appSteps'] ?? route['steps'] ?? const []) as List) s as Json]) {
              failed = await _run(tester, step);
              if (failed != null) break;
              await _settle(tester);
            }
            if (failed != null) {
              _note(name, vp, theme, failed);
              continue;
            }
            await _shoot(key, vp, file);
            final landed = router.state.uri.toString();
            if (Uri.parse(landed).path != Uri.parse(path).path) {
              _note(name, vp, theme, 'redirected to $landed', shot: true);
            }
          }
        } finally {
          FlutterError.onError = onError;
          debugDefaultTargetPlatformOverride = null;
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
          tester.view.reset();
          await binding.setSurfaceSize(null);
        }
      });
    }
  }
}
