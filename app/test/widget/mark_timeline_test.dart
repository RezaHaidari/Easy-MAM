import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_asset_details.dart';
import 'package:easy_mam/features/cloud/widgets/mark_owner.dart';
import 'package:easy_mam/features/cloud/widgets/mark_timeline.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _saved = <CloudMark>[];

class _Details extends CloudAssetDetailsController {
  _Details(super.assetId);

  @override
  CloudAssetDetails build() => const CloudAssetDetails(marks: Loaded(value: [], loading: false));

  @override
  Future<String?> saveMark(CloudMark mark) async {
    _saved.add(mark);
    return null;
  }
}

void main() {
  const trim = CloudMark(id: 2, name: 'Opening', start: 40, end: 80, description: 'Wide shot');
  const marker = CloudMark(id: 3, name: 'Goal', start: 150, marker: true);
  double? seekedTo;

  Future<void> pump(WidgetTester tester) async {
    _saved.clear();
    seekedTo = null;
    tester.view.physicalSize = const Size(1200, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cloudAssetDetailsProvider(6).overrideWith(() => _Details(6))],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 1000,
                // 200 s across 1000 px: 5 px a second.
                child: MarkTimeline(
                  owner: const CloudMarkOwner(6),
                  marks: const [trim, marker],
                  duration: 200,
                  position: 10,
                  fps: 25,
                  onSeek: (t) => seekedTo = t,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Offset at(WidgetTester tester, double seconds, {double y = 32}) =>
      tester.getTopLeft(find.byType(MarkTimeline)) + Offset(seconds * 5, y);

  MouseCursor cursor() => RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1)!;

  testWidgets('hovering shows the time, or a mark\'s details; the cursor tells what a drag does', (tester) async {
    await pump(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);

    await mouse.addPointer(location: at(tester, 120));
    await tester.pump();
    expect(find.text('00:02:00:00'), findsOneWidget);
    expect(cursor(), SystemMouseCursors.precise);

    await mouse.moveTo(at(tester, 60)); // inside the trim
    await tester.pump();
    expect(find.text('Opening'), findsOneWidget);
    expect(find.text('00:00:40:00 → 00:01:20:00 · 00:00:40:00'), findsOneWidget);
    expect(find.text('Wide shot'), findsOneWidget);
    expect(cursor(), SystemMouseCursors.grab);

    await mouse.moveTo(at(tester, 80)); // its Out edge
    await tester.pump();
    expect(cursor(), SystemMouseCursors.resizeLeftRight);

    await mouse.moveTo(at(tester, 150)); // the marker
    await tester.pump();
    expect(find.text('Goal'), findsOneWidget);
    expect(cursor(), SystemMouseCursors.grab);

    await mouse.moveTo(const Offset(5, 5)); // away
    await tester.pump();
    expect(find.text('Goal'), findsNothing);
  });

  testWidgets('a trim moves by its body and resizes by its edge, snapped to frames, then is saved', (tester) async {
    await pump(tester);
    await tester.timedDragFrom(at(tester, 60), const Offset(50, 0), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(_saved.single.id, 2);
    expect((_saved.single.start, _saved.single.end), (50.0, 90.0)); // 10 s later, same length
    expect(seekedTo, 50.0);

    // Shown at 50–90 now (until the server's list comes back): its Out edge 20 s earlier.
    _saved.clear();
    await tester.timedDragFrom(at(tester, 90), const Offset(-100, 0), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect((_saved.single.start, _saved.single.end), (50.0, 70.0)); // where it was moved, Out 20 s earlier

    // Empty space: a click seeks there.
    await tester.tapAt(at(tester, 120));
    await tester.pump();
    expect(seekedTo, 120.0);
  });

  testWidgets('right-click offers what fits the spot', (tester) async {
    await pump(tester);
    await tester.tapAt(at(tester, 60), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Play the trim'), findsOneWidget);
    expect(find.text('Go to Out'), findsOneWidget);
    expect(find.text('New asset from this trim'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.tapAt(at(tester, 120), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Go to 00:02:00:00'), findsOneWidget);
    expect(find.text('Copy timecode'), findsOneWidget);
  });
}
