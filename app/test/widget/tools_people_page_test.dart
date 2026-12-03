import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/people/people_page.dart';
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

  Future<void> waitText(WidgetTester tester, String text) => wait(tester, () => find.text(text).evaluate().isNotEmpty);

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
    // Requests in flight end, the app goes, then its idle connections close.
    await wait(tester, () => false, tries: 40);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
    await tester.pump(const Duration(seconds: 20));
  }

  testWidgets(
    'People: everyone, rename, faces to identify and media to analyse',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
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
      await waitText(tester, 'Daniel Okafor');
      await tester.tap(find.text('Daniel Okafor').last);
      await settle(tester, steps: 3);
      await tester.tap(find.text('Join'));
      await wait(tester, () => cloud.faceCalls.contains('POST Face/persons/1/merge'));
      expect(cloud.persons.map((p) => p['id_person']), isNot(contains(1)));

      // To identify: faces grouped by media, filtered by media name.
      GoRouter.of(tester.element(find.byType(Navigator).first)).go('/people?view=identify');
      await waitText(tester, 'clip3.mp4');
      expect(find.text('clip4.mp4'), findsOneWidget);
      expect(find.text('2 faces'), findsNWidgets(2));
      await tester.enterText(
        find.descendant(of: find.byType(PeoplePage), matching: find.byType(EditableText)).first,
        'clip4',
      );
      await wait(tester, () => find.text('clip3.mp4').evaluate().isEmpty);
      expect(find.text('clip4.mp4'), findsOneWidget);
      await tester.tap(find.text('Select all from this media'));
      await settle(tester, steps: 3);
      expect(find.text('2 selected'), findsOneWidget);
      // Name them: a new person.
      await tester.enterText(
        find.descendant(of: find.byType(PeoplePage), matching: find.byType(EditableText)).last,
        'Lena Fischer',
      );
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
    },
  );
}
