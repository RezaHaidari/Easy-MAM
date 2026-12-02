import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/contact_sheet/contact_sheet_page.dart';
import 'package:easy_mam/features/duplicates/duplicates_review.dart';
import 'package:easy_mam/features/people/people_page.dart';
import 'package:easy_mam/features/timeline/timeline_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

/// People, Timeline, the contact sheet and the duplicates review against the fake cloud.
void main() {
  late FakeCloud cloud;
  HttpOverrides? overrides;
  setUp(() {
    CloudClient.ioZone = Zone.root;
    overrides = HttpOverrides.current;
    HttpOverrides.global = null;
  });
  tearDown(() {
    CloudClient.ioZone = null;
    HttpOverrides.global = overrides;
  });

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 150}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  Future<void> waitText(WidgetTester tester, String text) =>
      wait(tester, () => find.text(text).evaluate().isNotEmpty);

  /// Signs in to the fake cloud and goes to [location].
  Future<void> open(WidgetTester tester, String location, {void Function(FakeCloud cloud)? setup}) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    setup?.call(cloud);
    addTearDown(() => tester.runAsync(cloud.close));
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h);
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);
    await settle(tester, steps: 10);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  }

  testWidgets('People: everyone, rename, faces to identify and media to analyse', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (tester) async {
    await open(tester, '/people');
    await waitText(tester, 'Maya Torres');
    expect(find.byType(PeoplePage), findsOneWidget);
    expect(find.text('Daniel Okafor'), findsOneWidget);
    // The automatic card of someone not named yet.
    expect(find.text('Unknown person'), findsOneWidget);
    expect(find.text('Not named yet'), findsOneWidget);
    expect(find.text('3 people'), findsOneWidget);
    // The badge counts the faces nobody named.
    expect(find.text('4'), findsOneWidget);

    // A person's page: appearances by media, with their timecodes.
    await tester.tap(find.text('Maya Torres'));
    await waitText(tester, 'Appearances');
    await waitText(tester, 'clip1.mp4');
    expect(find.text('Find in archive'), findsOneWidget);
    expect(find.text('00:00:00:00'), findsOneWidget);
    expect(find.text('00:00:01:00'), findsOneWidget);

    // Same person as: Daniel joins Maya.
    await tester.tap(find.text('Same person as'));
    await waitText(tester, 'Join');
    expect(find.textContaining('Every appearance of Maya Torres'), findsOneWidget);
    await tester.tap(find.text('Daniel Okafor').last);
    await settle(tester, steps: 3);
    await tester.tap(find.text('Join'));
    await wait(tester, () => cloud.faceCalls.contains('POST Face/persons/1/merge'));
    expect(cloud.persons.map((p) => p['id_person']), isNot(contains(1)));

    // To identify: faces grouped by media, filtered by media name.
    GoRouter.of(tester.element(find.byType(Navigator).first)).go('/people?view=identify');
    await waitText(tester, 'clip3.mp4');
    expect(find.text('clip4.mp4'), findsOneWidget);
    expect(find.text('2 faces'), findsNWidgets(1));
    await tester.enterText(find.byType(EditableText).first, 'clip4');
    await wait(tester, () => find.text('clip3.mp4').evaluate().isEmpty);
    expect(find.text('clip4.mp4'), findsOneWidget);
    await tester.tap(find.text('Select all from this media'));
    await settle(tester, steps: 3);
    expect(find.text('2 selected'), findsOneWidget);
    // Name them: a new person.
    await tester.enterText(find.byType(EditableText).last, 'Lena Fischer');
    await settle(tester, steps: 3);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await wait(tester, () => cloud.persons.any((p) => p['name'] == 'Lena Fischer'));
    expect(cloud.faces.where((f) => f['id_file'] == 303).every((f) => f['id_person'] != null), isTrue);

    // Analyse media: only media never analysed can be picked; a failed job can be retried.
    GoRouter.of(tester.element(find.byType(Navigator).first)).go('/people?view=analyse');
    await waitText(tester, 'Recent analysis');
    await waitText(tester, 'clip2.mp4');
    expect(find.text('Not analysed'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.text('Select all not analysed'));
    await wait(tester, () => find.text('1 selected').evaluate().isNotEmpty);
    await tester.tap(find.text('Find people'));
    await wait(tester, () => cloud.faceCalls.contains('POST Face/jobs'));
    await tester.tap(find.text('Retry').first);
    await wait(tester, () => cloud.faceCalls.contains('POST Face/jobs/7/retry'));
    await close(tester);
  });

  testWidgets('People says so where face recognition is off', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (tester) async {
    await open(tester, '/people', setup: (c) => c.faceEnabled = false);
    await waitText(tester, 'Face recognition is not available in this project');
    expect(find.textContaining('Ask your administrator'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Timeline: day headings, media types and the date scrubber', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (tester) async {
    await open(tester, '/timeline');
    await waitText(tester, 'Newest first');
    expect(find.byType(TimelinePage), findsOneWidget);
    expect(find.text('By date added'), findsOneWidget);
    for (final tab in ['All', 'Video', 'Images', 'Audio', 'Documents']) {
      expect(find.text(tab), findsWidgets);
    }
    await waitText(tester, 'clip1.mp4');
    // The fake's assets have no date: one "No date" heading with the count.
    expect(find.text('No date'), findsWidgets);
    expect(find.text('Days'), findsOneWidget);
    // The year of the whole library in the scrubber.
    await waitText(tester, '${DateTime.now().year}');
    await tester.tap(find.text('Images').first);
    await settle(tester, steps: 10);
    expect(GoRouter.of(tester.element(find.byType(TimelinePage))).state.uri.toString(), '/timeline?type=image');
    await wait(tester, () => cloud.searches.any((s) => s['type'] == 'Image'));
    await close(tester);
  });

  testWidgets('Contact sheet: what was handed over, with its columns and facts', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (tester) async {
    await open(tester, '/contact-sheet');
    await waitText(tester, 'Nothing to print');
    final c = containerOf(tester);
    c.read(contactSheetProvider.notifier).set('Goals', [
      for (var i = 1; i <= 5; i++)
        CloudAsset.fromJson({'id_asset': 100 + i, 'name': 'clip$i.mp4', 'type': 'Video', 'file_size': 2048 * i, 'width': 1920, 'height': 1080}),
    ]);
    await settle(tester, steps: 5);
    expect(find.text('Goals'), findsOneWidget);
    expect(find.text('5 items'), findsWidgets);
    expect(find.text('Print or save as PDF'), findsOneWidget);
    expect(find.textContaining('1920×1080'), findsNWidgets(5));
    // Description off by default; turning it on keeps the choice.
    await tester.tap(find.text('Description'));
    await settle(tester, steps: 5);
    expect(find.byType(ContactSheetPage), findsOneWidget);
    await close(tester);
  });

  testWidgets('Duplicates review opens on what the server can compare', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (tester) async {
    await open(tester, '/library');
    await settle(tester, steps: 5);
    unawaited(openDuplicatesReview(tester.element(find.byType(Navigator).first)));
    await settle(tester, steps: 10);
    expect(find.text('Find files that look the same'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('The whole library'), findsOneWidget);
    await tester.tap(find.text('Find duplicates'));
    await wait(tester, () => find.textContaining('Checked').evaluate().isNotEmpty || find.text('No duplicates found').evaluate().isNotEmpty);
    await close(tester);
  });
}
