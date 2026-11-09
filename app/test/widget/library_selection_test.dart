import 'package:easy_mam/features/library/library_controller.dart';
import 'package:easy_mam/shared/ui/results/selection_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

void main() {
  // The Mac: a click selects, a double click opens, ⌘ and ⇧ extend the selection.
  final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('click, ⌘-click and ⇧-click select; the bar acts on the selection', variant: mac, (tester) async {
    final h = TestHarness(
      videos: [
        sampleVideo(indexedWith: 'fake'),
        sampleVideo(id: 'v2', indexedWith: 'fake'),
        sampleVideo(id: 'v3', indexedWith: 'fake'),
      ],
    );
    await pumpApp(tester, h);
    await settle(tester, steps: 5);
    expect(find.byType(SelectionBar), findsNothing);

    await tester.tap(find.text('Holiday trip v1.mp4'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('1 selected'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.tap(find.text('Holiday trip v3.mp4'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('2 selected'), findsOneWidget);

    // Favourites from the bar; they are listed under Favorites.
    await tester.tap(find.text('Add to Favorites'));
    await tester.pump();
    final store = containerOf(tester).read(libraryProvider).store;
    expect(store.isFavorite('v1'), isTrue);
    expect(store.isFavorite('v3'), isTrue);
    expect(store.isFavorite('v2'), isFalse);

    // Esc clears; ⌘A selects everything.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byType(SelectionBar), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(find.text('3 selected'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    await tester.tap(find.text('Favorites'));
    await settle(tester, steps: 5);
    expect(find.text('Holiday trip v1.mp4'), findsOneWidget);
    expect(find.text('Holiday trip v3.mp4'), findsOneWidget);
    expect(find.text('Holiday trip v2.mp4'), findsNothing);
  });

  testWidgets('a double click opens the item, which is then recently opened', variant: mac, (tester) async {
    final h = TestHarness(
      videos: [
        sampleVideo(indexedWith: 'fake'),
        sampleVideo(id: 'v2', indexedWith: 'fake'),
      ],
    );
    await pumpApp(tester, h);
    await settle(tester, steps: 5);
    await tester.tap(find.text('Holiday trip v2.mp4'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Holiday trip v2.mp4'));
    await settle(tester, steps: 10);
    expect(find.text('Script'), findsWidgets); // the video page

    await tester.tap(find.text('Recently opened'));
    await settle(tester, steps: 5);
    expect(find.text('Holiday trip v2.mp4'), findsOneWidget);
    expect(find.text('Holiday trip v1.mp4'), findsNothing);
  });

  testWidgets('Space opens Quick Look, the arrows step through it', variant: mac, (tester) async {
    final h = TestHarness(
      videos: [
        sampleVideo(indexedWith: 'fake'),
        sampleVideo(id: 'v2', indexedWith: 'fake'),
      ],
    );
    await pumpApp(tester, h);
    await settle(tester, steps: 5);
    await tester.tap(find.text('Holiday trip v2.mp4'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester, steps: 10);
    final position = find.textContaining(' / 2');
    expect(position, findsOneWidget);
    final first = (tester.widget(position) as Text).data;
    await tester.sendKeyEvent(first == '1 / 2' ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect((tester.widget(position) as Text).data, isNot(first));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester, steps: 10);
    expect(find.textContaining(' / 2'), findsNothing);
  });

  testWidgets('the sort menu orders the grid', variant: mac, (tester) async {
    final h = TestHarness(
      videos: [
        sampleVideo(indexedWith: 'fake'),
        sampleVideo(id: 'v2', indexedWith: 'fake'),
      ],
    );
    await pumpApp(tester, h);
    await settle(tester, steps: 5);
    double x(String name) => tester.getTopLeft(find.text(name)).dx;
    Future<void> sortBy(String label) async {
      await tester.tap(find.byTooltip('Sort'));
      await settle(tester, steps: 25); // the menu comes in
      await tester.tap(find.text(label));
      await settle(tester, steps: 25);
    }

    await sortBy('Name Z–A');
    expect(x('Holiday trip v2.mp4') < x('Holiday trip v1.mp4'), isTrue);
    await sortBy('Name A–Z');
    expect(x('Holiday trip v1.mp4') < x('Holiday trip v2.mp4'), isTrue);
  });
}
