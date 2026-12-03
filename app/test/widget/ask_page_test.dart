// Find | Work (/ask) against the fake cloud: the start page, a search and its answer, topics, and
// a Work action card run by typing "yes".
import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/ask/ask_state.dart';
import 'package:easy_mam/features/ask/logic/topics.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp;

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

  Future<void> signIn(WidgetTester tester) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(() => tester.runAsync(cloud.close));
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h);
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
  }

  Future<void> go(WidgetTester tester, String location) async {
    GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).last, text);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(seconds: 20));
  }

  testWidgets(
    'Find: a request becomes a topic with its answer; Work runs an action on "yes" and undoes it',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester);
      await go(tester, '/ask');
      final c = containerOf(tester);

      // A new topic: the question, the box and the examples.
      expect(find.text('What are you looking for?'), findsOneWidget);
      expect(find.text('Drone shots at sunset in 4K'), findsOneWidget);
      expect(find.text('New topic'), findsWidgets);

      // A request: a topic named after it, what it was understood as, and its results.
      await send(tester, 'clip1');
      await wait(tester, () => find.textContaining('found').evaluate().isNotEmpty);
      final topics = c.read(askTopicsProvider).topics;
      expect(topics, hasLength(1));
      expect(topics.single.title, 'clip1');
      expect(find.text('clip1'), findsWidgets);
      expect(find.textContaining('matches found'), findsOneWidget);
      expect(cloud.textSearches, contains('clip1'));

      // Work: the same topic, an action card that waits for "yes".
      await go(tester, '/ask?topic=${topics.single.id}');
      c.read(askTopicsProvider.notifier).setMode(topics.single.id, AskMode.work);
      await tester.pump();
      await send(tester, 'tag these as archive');
      await wait(tester, () => find.text('Add #archive').evaluate().isNotEmpty);
      expect(find.text('Add #archive'), findsOneWidget);
      expect(find.textContaining('Add to '), findsOneWidget);

      await send(tester, 'yes');
      await wait(tester, () => find.text('Done').evaluate().isNotEmpty);
      final tagged = cloud.assetTags.values.where((l) => l.any((t) => t['value'] == 'archive')).length;
      expect(tagged, greaterThan(1));
      expect(find.textContaining('Added #archive to'), findsOneWidget);

      await send(tester, 'undo');
      await wait(tester, () => find.text('Undone.').evaluate().isNotEmpty);
      expect(cloud.assetTags.values.every((l) => l.isEmpty), isTrue);

      // Topics: deleting one leaves an empty start page.
      c.read(askTopicsProvider.notifier).remove(topics.single.id);
      await go(tester, '/ask');
      expect(find.text('No topics yet'), findsOneWidget);
      await done(tester);
    },
  );
}
