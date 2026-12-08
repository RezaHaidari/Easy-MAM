import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/store_links.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/account/connect_ai.dart';
import 'package:easy_mam/features/account/account_menu.dart';
import 'package:easy_mam/features/account/plan.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/widgets/cloud_publish.dart' show socialPublishingProvider;
import 'package:easy_mam/features/legal/legal_page.dart';
import 'package:easy_mam/features/manage/manage_page.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:easy_mam/features/settings/settings_page.dart';
import 'package:easy_mam/features/settings/widgets/preference_cards.dart';
import 'package:easy_mam/features/settings/widgets/settings_frame.dart';
import 'package:easy_mam/shared/ui/ui.dart';
import 'package:flutter/material.dart';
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

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 100}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  /// Lets requests still in flight (status refetches) finish before the fake server closes.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(seconds: 2));
    }
  }

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> signIn(WidgetTester tester, {void Function(FakeCloud)? setUp, bool social = false}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(() => tester.runAsync(cloud.close));
    setUp?.call(cloud);
    final h = TestHarness(
      settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false),
      extraOverrides: [if (social) socialPublishingProvider.overrideWithValue(true)],
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h, location: '/library');
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
  }

  Finder inSettings(Finder f) => find.descendant(of: find.byType(SettingsPage), matching: f);

  List<String> sections(WidgetTester tester) => [
    for (final s in tester.widget<SectionFrame<SettingsTab>>(find.byType(SectionFrame<SettingsTab>)).sections) s.label,
  ];

  testWidgets('Upgrade opens Plan & billing, including after switching back to Preferences',
      variant: TargetPlatformVariant.only(TargetPlatform.macOS), (tester) async {
    await signIn(tester, setUp: (c) => c.licenseStatus = 'DefaultTrial');
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/settings');
    final upgrade = find.descendant(of: find.byType(PlanChip), matching: find.text('Upgrade'));
    await wait(tester, () => upgrade.evaluate().isNotEmpty && inSettings(find.text('Appearance')).evaluate().isNotEmpty);
    for (var i = 0; i < 2; i++) {
      await tester.tap(upgrade);
      await wait(tester, () => inSettings(find.text('Current plan')).evaluate().isNotEmpty);
      expect(router.state.uri.path, '/settings/license');
      expect(tester.widget<SectionFrame<SettingsTab>>(find.byType(SectionFrame<SettingsTab>)).selected, SettingsTab.license);
      await tester.tap(inSettings(find.text('Preferences')).first);
      await frames(tester);
      expect(inSettings(find.text('Appearance')), findsOneWidget);
    }
    await tester.tap(find.byType(AccountButton));
    await frames(tester);
    await tester.tap(find.descendant(of: find.byType(AccountPanel), matching: find.text('Upgrade')));
    await wait(tester, () => inSettings(find.text('Current plan')).evaluate().isNotEmpty);
    expect(router.state.uri.path, '/settings/license');
    expect(inSettings(find.text('Current plan')), findsOneWidget);
    await settle(tester);
  });

  testWidgets(
    'settings: the web’s sections, Preferences, and the authenticator turned off and set up again',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester);
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      router.go('/settings');
      await wait(tester, () => find.byType(SettingsPage).evaluate().isNotEmpty);
      await wait(tester, () => sections(tester).contains('Security'));
      // The plan first, then Preferences, Security and Members; the app's About last.
      expect(sections(tester), ['Plan & billing', 'Preferences', 'Security', 'Members', 'About']);
      expect(inSettings(find.text('Manage project')), findsOneWidget);

      // Preferences: the web's cards, in its order.
      await tester.tap(inSettings(find.text('Preferences')).first);
      await frames(tester);
      for (final title in ['Appearance', 'Browsing', 'On-device AI', 'Connection']) {
        expect(inSettings(find.text(title)), findsWidgets, reason: title);
      }
      expect(inSettings(find.textContaining('Colours (')), findsOneWidget);
      // Group results by media type: kept with the workspace preferences.
      final group = find.descendant(
        of: find.ancestor(of: find.text('Group results by media type'), matching: find.byType(PrefField)).first,
        matching: find.byType(MamSwitch),
      );
      await tester.tap(group);
      await frames(tester);
      final ws = containerOf(tester).read(settingsProvider).extra['workspace']! as Map;
      expect(ws['group_by_type'], isTrue);

      // Security: on since March; turned off with a current code.
      await tester.tap(inSettings(find.text('Security')).first);
      await wait(tester, () => find.text('Authenticator app').evaluate().isNotEmpty);
      expect(find.text('Actions that need approval'), findsOneWidget);
      expect(find.textContaining('Set up on'), findsOneWidget);
      await tester.tap(find.widgetWithText(MamButton, 'Turn off'));
      await frames(tester);
      expect(find.text('Turn off the authenticator?'), findsOneWidget);
      await tester.enterText(find.descendant(of: find.byType(MamDialog), matching: find.byType(EditableText)), '000000');
      await frames(tester);
      await tester.tap(find.descendant(of: find.byType(MamDialog), matching: find.widgetWithText(MamButton, 'Turn off')));
      await wait(tester, () => find.textContaining('not accepted').evaluate().isNotEmpty);
      expect(cloud.mfaOn, isTrue);
      await tester.enterText(find.descendant(of: find.byType(MamDialog), matching: find.byType(EditableText)), '123456');
      await frames(tester);
      await tester.tap(find.descendant(of: find.byType(MamDialog), matching: find.widgetWithText(MamButton, 'Turn off')));
      await wait(tester, () => !cloud.mfaOn && find.text('Set up authenticator').evaluate().isNotEmpty);
      expect(cloud.mfaOn, isFalse);

      // Set up again: the QR code and key, then the first code confirms it (on the sixth digit).
      await tester.tap(find.text('Set up authenticator'));
      await wait(tester, () => find.text('Setup key').evaluate().isNotEmpty);
      expect(find.byWidgetPredicate((w) => w is SelectableText && (w.data ?? '').startsWith('JBSW')), findsOneWidget);
      expect(find.byType(QrCodeView), findsOneWidget);
      await tester.enterText(find.descendant(of: find.byType(MamDialog), matching: find.byType(EditableText).last), '123456');
      await wait(tester, () => find.text('Authenticator is on').evaluate().isNotEmpty);
      expect(cloud.mfaOn, isTrue);
      await tester.tap(find.widgetWithText(MamButton, 'Done'));
      await wait(tester, () => find.text('Turn off').evaluate().isNotEmpty);
      await settle(tester); // toasts and idle connections go
    },
  );

  testWidgets(
    'settings: no plan, members or security where the server offers none',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(
        tester,
        setUp: (c) => c
          ..invitationEnabled = false
          ..licenseLinkingEnabled = false
          ..mfaMissing = true,
      );
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/settings');
      await wait(tester, () => find.byType(SettingsPage).evaluate().isNotEmpty);
      await wait(tester, () => false, tries: 20);
      expect(sections(tester), ['Preferences', 'About']);
      expect(inSettings(find.text('Appearance')), findsOneWidget);
      await settle(tester);
    },
  );

  testWidgets(
    'Connect AI: a token made, shown once and in the setup, then revoked; Manage has AI & API',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester);
      await wait(tester, () => find.text('Connect AI').evaluate().isNotEmpty);
      openConnectAi(tester.element(find.byType(Scaffold).first));
      await wait(tester, () => find.text('Connect your AI assistant').evaluate().isNotEmpty);
      expect(find.text('1. Your token'), findsOneWidget);
      expect(find.textContaining('claude_desktop_config.json'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is SelectableText && (w.data ?? '').contains('"EASY_MAM_TOKEN": "emam_…"')), findsOneWidget);

      await tester.tap(find.text('Can also change'));
      await tester.tap(find.text('Create token'));
      await wait(tester, () => cloud.apiTokens!.isNotEmpty && find.text('Read only').evaluate().isEmpty);
      await wait(tester, () => find.text('Can change').evaluate().isNotEmpty);
      expect(cloud.apiTokens!.single['scope'], 'write');
      expect(cloud.apiTokens!.single['name'], 'AI tools (Claude)');
      final secret = cloud.apiTokens!.single['token']! as String;
      expect(find.byWidgetPredicate((w) => w is SelectableText && w.data == secret), findsOneWidget); // shown once …
      expect(
        find.byWidgetPredicate((w) => w is SelectableText && (w.data ?? '').contains('"EASY_MAM_TOKEN": "$secret"')),
        findsOneWidget,
      ); // … and in the setup

      // ChatGPT: the MCP server's address, kept on this device.
      await tester.tap(find.text('ChatGPT'));
      await frames(tester);
      expect(find.text('MCP server address'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.ancestor(of: find.text('MCP server address'), matching: find.byType(MamField)).first,
          matching: find.byType(TextField),
        ),
        'http://mcp.local:8765/mcp',
      );
      await frames(tester);
      expect(containerOf(tester).read(settingsProvider).extra[mcpUrlKey], 'http://mcp.local:8765/mcp');
      expect(find.byWidgetPredicate((w) => w is SelectableText && w.data == 'http://mcp.local:8765/openapi.json'), findsOneWidget);

      await tester.tap(find.byTooltip('Revoke AI tools (Claude)'));
      await frames(tester);
      await tester.tap(find.widgetWithText(MamButton, 'Revoke'));
      await wait(tester, () => cloud.apiTokens!.isEmpty);
      expect(cloud.apiTokens, isEmpty);
      Navigator.of(tester.element(find.text('Connect your AI assistant')), rootNavigator: true).pop();
      await frames(tester);

      // Manage: AI & API under Integrations; the Overview has the server's statistics.
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/manage');
      await wait(tester, () => find.text('Space used').evaluate().isNotEmpty);
      expect(find.text('Library totals'), findsOneWidget);
      expect(find.text('Processing jobs'), findsOneWidget);
      expect(find.text('JOB NAME'), findsOneWidget);
      // A job type the server sends as a number reads as its name, not "Job type 5".
      expect(find.text('Visual search index'), findsOneWidget);
      expect(find.text('Storage used'), findsOneWidget);
      expect(find.text('Integrations'), findsOneWidget);
      // Social publishing is off unless the build turns it on.
      expect(find.descendant(of: find.byType(ManagePage), matching: find.text('Social accounts')), findsNothing);
      await tester.tap(find.descendant(of: find.byType(ManagePage), matching: find.text('AI & API')));
      await wait(tester, () => find.text('1. Your token').evaluate().isNotEmpty);
      expect(GoRouter.of(tester.element(find.byType(ManagePage))).state.uri.toString(), '/manage?section=ai');
      await settle(tester);
    },
  );

  testWidgets(
    'Legal policies open from sign-in, Settings About and Help, and Back returns there',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      addTearDown(() => tester.runAsync(cloud.close));
      final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
      h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
      await pumpApp(tester, h, location: '/library');
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      GoRouter router() => GoRouter.of(tester.element(find.byType(Scaffold).first));

      // Signed out: the three policies under Sign in.
      expect(find.text('Terms of Service'), findsOneWidget);
      expect(find.text('Refund Policy'), findsOneWidget);
      await tester.tap(find.text('Privacy Policy'));
      await frames(tester);
      expect(find.byType(LegalPage), findsOneWidget);
      expect(router().state.uri.toString(), '/legal?section=privacy-policy');
      expect(find.text('Last updated: December 2, 2026'), findsNWidgets(3));
      expect(find.textContaining('EMS BROADCAST TECHNOLOGY LLC', findRichText: true), findsWidgets);
      await tester.tap(find.text('Back'));
      await frames(tester);
      expect(router().state.uri.path, '/login');

      // Signed in: Settings → About has the version, deployment and the policies.
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).signedIn);
      router().go('/settings/about');
      await wait(tester, () => inSettings(find.text('Legal policies')).evaluate().isNotEmpty);
      expect(inSettings(find.text('Easy MAM Cloud')), findsOneWidget);
      await tester.tap(inSettings(find.text('Refund Policy')));
      await frames(tester);
      expect(router().state.uri.toString(), '/legal?from=about&section=refund-policy');
      await tester.tap(find.text('Back'));
      await frames(tester);
      expect(router().state.uri.path, '/settings/about');

      // Help: "About Easy MAM", and Back from the policies returns to Help.
      router().go('/help');
      await wait(tester, () => find.text('About Easy MAM').evaluate().isNotEmpty);
      await tester.tap(find.text('Terms of Service'));
      await frames(tester);
      expect(router().state.uri.toString(), '/legal?from=help&section=terms-of-service');
      await tester.tap(find.text('Back'));
      await frames(tester);
      expect(router().state.uri.path, '/help');
      await settle(tester);
    },
  );

  testWidgets(
    'An inactive license offers the Store plan, signing in again, and signing out of both',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      addTearDown(() => tester.runAsync(cloud.close));
      cloud.exchangeStatus = 'license_inactive';
      final opened = <Uri>[];
      final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
      h.platform.onAuthenticate = (url) async {
        opened.add(url);
        return url.path.endsWith('/Login') ? '${CloudSignIn.appCallback}?code=good-code' : 'easymam://auth/signed-out';
      };
      await pumpApp(tester, h, location: '/library');
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.licenseInactive);

      // The 403 is a sign-in outcome, not an error; no session is kept.
      expect(c.read(cloudAccountProvider).session, isNull);
      expect(c.read(cloudAccountProvider).error, isNull);
      expect(find.text('Upgrade your plan'), findsOneWidget);
      expect(find.text('Your subscription may have ended. Choose a plan to get back to your project.'), findsOneWidget);
      expect(find.text('Upgrade plan'), findsOneWidget);
      expect(find.text('Already activated your subscription?'), findsOneWidget);
      expect(find.text('Sign in again'), findsOneWidget);

      // Signing out also ends the identity provider's and the Store's sessions.
      opened.clear();
      await tester.tap(find.text('Sign out of Easy MAM and EMS Store'));
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      expect(cloud.requests.where((r) => r.contains('Login/Logout')), isNotEmpty);
      expect(opened.map((u) => u.toString()), [
        'https://identity.example/end-session',
        'https://store.easymediasuite.com/logout?redirect_uri=easymam%3A%2F%2Fauth%2Fsigned-out',
      ]);

      // Once the plan is active, signing in opens the project.
      cloud.exchangeStatus = 'login_ready';
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).signedIn);
      await settle(tester);
    },
  );

  test('the Store product page, with Easy MAM Cloud where the server names none', () {
    expect(storeUpgradePlanUrl('p-1').toString(), 'https://store.easymediasuite.com/products/p-1');
    expect(
      storeUpgradePlanUrl(null).toString(),
      'https://store.easymediasuite.com/products/4d716ac7-bc39-4f10-ae88-c83047a94732',
    );
  });

  testWidgets(
    'Manage offers Social accounts when the build turns social publishing on',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester, social: true);
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/manage');
      await wait(tester, () => find.text('Space used').evaluate().isNotEmpty);
      expect(find.descendant(of: find.byType(ManagePage), matching: find.text('Social accounts')), findsWidgets);
      await settle(tester);
    },
  );

  testWidgets(
    'Connect AI says when the server cannot issue tokens',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester, setUp: (c) => c.apiTokens = null);
      openConnectAi(tester.element(find.byType(Scaffold).first));
      await wait(tester, () => find.textContaining('cannot issue tokens').evaluate().isNotEmpty);
      expect(find.text('Create token'), findsNothing);
      expect(find.textContaining('claude_desktop_config.json'), findsOneWidget);
      await settle(tester);
    },
  );
}
