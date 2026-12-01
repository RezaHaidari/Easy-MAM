import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/manage/manage_page.dart';
import 'package:easy_mam/features/settings/settings_page.dart';
import 'package:easy_mam/shared/ui/ui.dart';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import '../screens/screens_test.dart' show loadScreenFonts;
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

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 100}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> fill(WidgetTester tester, String text) async {
    await tester.enterText(find.descendant(of: find.byType(MamDialog), matching: find.byType(TextField)).first, text);
    await tester.tap(find.descendant(of: find.byType(MamDialog), matching: find.text('Create')));
    await frames(tester);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (Platform.environment['SCREENS'] != '1') return;
    await tester.runAsync(() async {
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('build/screens').createSync(recursive: true);
      File('build/screens/mac-manage-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  testWidgets(
    'owners manage users, groups, permissions, metadata, formats and presets',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      if (Platform.environment['SCREENS'] == '1') await tester.runAsync(loadScreenFonts);
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      addTearDown(() => tester.runAsync(cloud.close));
      final h = TestHarness(settings: AppSettings(cloudServer: cloud.url));
      h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
      await pumpApp(tester, h, location: '/library');
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).signedIn);

      // In the sidebar for the project's owner: the Overview first.
      await wait(tester, () => find.text('Manage').evaluate().isNotEmpty);
      await tester.tap(find.text('Manage'));
      await wait(tester, () => find.text('Project setup').evaluate().isNotEmpty);
      expect(find.byType(ManagePage), findsOneWidget);
      expect(find.text('People & access'), findsOneWidget);
      await shot(tester, 'overview');

      await tester.tap(find.text('Users').first);
      await wait(tester, () => find.text('Sam').evaluate().isNotEmpty);
      expect(find.descendant(of: find.byType(ManagePage), matching: find.text('Reza H')), findsOneWidget);

      // Groups: a new one, then a member added to Editors.
      await tester.tap(find.text('Groups').first);
      await wait(tester, () => find.text('Editors').evaluate().isNotEmpty);
      await tester.tap(find.text('New group'));
      await frames(tester);
      await fill(tester, 'Producers');
      await wait(tester, () => cloud.groups.any((g) => g['groupName'] == 'Producers'));
      await wait(tester, () => find.text('Producers').evaluate().isNotEmpty);
      await tester.tap(find.text('Editors'));
      await frames(tester);
      expect(find.text('Members of Editors'), findsOneWidget);
      await wait(tester, () => false, tries: 10); // its members and the users
      final shown = find.text('Reza H').evaluate().length; // the account in the sidebar too
      await tester.tap(find.text('Add a member'));
      await wait(tester, () => find.text('Reza H').evaluate().length > shown);
      await frames(tester); // the menu finishes opening
      await tester.tap(find.text('Reza H').last);
      await wait(tester, () => cloud.memberships.contains((1, 1)));
      expect(cloud.memberships, contains((1, 1)));
      await shot(tester, 'groups');

      // Permissions: Delete for Editors.
      await tester.tap(find.text('Permissions').first);
      await wait(tester, () => find.bySemanticsLabel('Delete: Editors').evaluate().isNotEmpty);
      await tester.tap(find.bySemanticsLabel('Delete: Editors'));
      await wait(tester, () => cloud.grants.first['canDelete'] == true);
      expect(cloud.grants.first['canRead'], isTrue);
      await shot(tester, 'permissions');

      // Metadata: a new field.
      await tester.tap(find.text('Metadata').first);
      await wait(tester, () => find.text('Reporter').evaluate().isNotEmpty);
      await tester.tap(find.text('New field'));
      await frames(tester);
      await fill(tester, 'Location');
      await wait(tester, () => cloud.metaFields.any((f) => f['name'] == 'Location'));
      expect(cloud.metaFields.last['metatype'], 4);
      await shot(tester, 'metadata');

      // Transcode presets: a new one.
      await tester.tap(find.text('Transcode presets').first);
      await wait(tester, () => find.text('H.264 1080p').evaluate().isNotEmpty);
      await tester.tap(find.text('New preset'));
      await frames(tester);
      await fill(tester, 'ProRes');
      await wait(tester, () => cloud.presets.any((p) => p['title'] == 'ProRes'));

      // Members in Settings: an invitation sent again; the owner's mail server.
      cloud.invitations.add({
        'idUserInvitation': 1,
        'email': 'kim@example.com',
        'role': 'User',
        'status': 'Pending',
        'mailSent': true,
      });
      GoRouter.of(tester.element(find.byType(ManagePage))).go('/settings');
      await frames(tester);
      await tester.tap(find.descendant(of: find.byType(SettingsPage), matching: find.text('Members')).first);
      await wait(tester, () => find.text('Invitations').evaluate().isNotEmpty);
      await tester.tap(find.text('Invitations'));
      await wait(tester, () => find.text('kim@example.com').evaluate().isNotEmpty);
      await tester.tap(find.byTooltip('Manage invitation for kim@example.com'));
      await frames(tester);
      await tester.tap(find.text('Resend invitation'));
      await wait(tester, () => cloud.invitations.length == 2);
      expect(cloud.invitations.last['email'], 'kim@example.com');
      final mail = find.text('Send invitations from your own mail server');
      await tester.scrollUntilVisible(
        mail,
        300,
        scrollable: find.descendant(of: find.byType(SettingsPage), matching: find.byType(Scrollable)).first,
      );
      await frames(tester);
      await tester.tap(mail);
      await frames(tester);
      Finder field(String label) => find.descendant(
        of: find.ancestor(of: find.textContaining(label), matching: find.byType(MamField)).first,
        matching: find.byType(TextField),
      );
      await tester.enterText(field('SMTP host'), 'smtp.example.com');
      await tester.enterText(field('Sender email'), 'news@example.com');
      await tester.enterText(field('SMTP password'), 'secret');
      await tester.ensureVisible(find.text('Save mail settings'));
      await frames(tester);
      await tester.tap(find.text('Save mail settings'));
      await wait(tester, () => cloud.mailSettings != null);
      expect(cloud.mailSettings, {
        'host': 'smtp.example.com',
        'port': 587,
        'email': 'news@example.com',
        'password': 'secret',
      });
      await wait(tester, () => find.text('A password is stored.').evaluate().isNotEmpty);
      expect(find.text('A password is stored.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 20)); // the toasts and idle connections go
    },
  );
}
