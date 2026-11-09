import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/manage/manage_page.dart';
import 'package:easy_mam/features/settings/settings_page.dart';
import 'package:easy_mam/shared/ui/mam_dialog.dart';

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
    await tester.tap(find.descendant(of: find.byType(MamDialog), matching: find.text('Save')));
    await frames(tester);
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
      await pumpApp(tester, h, location: '/cloud');
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).signedIn);

      // In the sidebar for the project's owner.
      await wait(tester, () => find.text('Manage').evaluate().isNotEmpty);
      await tester.tap(find.text('Manage'));
      await wait(tester, () => find.text('Sam').evaluate().isNotEmpty);
      expect(find.byType(ManagePage), findsOneWidget);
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
      await tester.tap(find.byTooltip('Add a member'));
      await frames(tester);
      await tester.tap(find.text('Reza H').last);
      await wait(tester, () => cloud.memberships.contains((1, 1)));
      expect(cloud.memberships, contains((1, 1)));

      // Permissions: Delete for Editors.
      await tester.tap(find.text('Permissions').first);
      await wait(tester, () => find.byType(Checkbox).evaluate().isNotEmpty);
      await tester.tap(find.byWidgetPredicate((w) => w is Checkbox && w.semanticLabel == 'Delete: Editors'));
      await wait(tester, () => cloud.grants.first['canDelete'] == true);
      expect(cloud.grants.first['canRead'], isTrue);

      // Metadata: a new field.
      await tester.tap(find.text('Metadata').first);
      await wait(tester, () => find.text('Reporter').evaluate().isNotEmpty);
      await tester.tap(find.text('New field'));
      await frames(tester);
      await fill(tester, 'Location');
      await wait(tester, () => cloud.metaFields.any((f) => f['name'] == 'Location'));
      expect(cloud.metaFields.last['metatype'], 4);

      // Transcode presets: a new one.
      await tester.tap(find.text('Transcode presets').first);
      await wait(tester, () => find.text('H.264 1080p').evaluate().isNotEmpty);
      await tester.tap(find.text('New preset'));
      await frames(tester);
      await fill(tester, 'ProRes');
      await wait(tester, () => cloud.presets.any((p) => p['title'] == 'ProRes'));

      // SCREENS=1: a picture of Manage (build/screens/mac-manage-*.png).
      if (Platform.environment['SCREENS'] == '1') {
        for (final section in ['Groups', 'Permissions', 'Metadata']) {
          await tester.tap(find.text(section).first);
          await wait(tester, () => false, tries: 20);
          await tester.runAsync(() async {
            final boundary = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
            final image = await boundary.toImage(pixelRatio: 1);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            Directory('build/screens').createSync(recursive: true);
            File('build/screens/mac-manage-${section.toLowerCase()}.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
      }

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
      await tester.tap(find.descendant(of: find.byType(SettingsPage), matching: find.text('Cloud')).first);
      await wait(tester, () => find.text('Invitations (1)').evaluate().isNotEmpty);
      await tester.ensureVisible(find.text('Invitations (1)'));
      await frames(tester);
      await tester.tap(find.text('Invitations (1)'));
      await wait(tester, () => find.text('kim@example.com').evaluate().isNotEmpty);
      final row = find.ancestor(of: find.text('kim@example.com'), matching: find.byType(ListTile));
      await tester.ensureVisible(row);
      await frames(tester);
      await tester.tap(find.descendant(of: row, matching: find.byTooltip('Manage')));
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
      await tester.tap(find.text('Set up a mail server'));
      await frames(tester);
      await tester.enterText(find.widgetWithText(TextField, 'SMTP host'), 'smtp.example.com');
      await tester.enterText(find.widgetWithText(TextField, 'Sender email'), 'news@example.com');
      await tester.enterText(find.widgetWithText(TextField, 'SMTP password'), 'secret');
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
