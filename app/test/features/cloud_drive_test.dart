import 'dart:io';

import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_drive.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';

void main() {
  // The folder follows the app's lifecycle (a binding); the fake server needs real HTTP.
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  late FakeCloud cloud;
  setUp(() async => cloud = await FakeCloud.start());
  tearDown(() => cloud.close());

  Future<T> eventually<T>(T Function() read, bool Function(T) done, {int tries = 200}) async {
    for (var i = 0; i < tries; i++) {
      final value = read();
      if (done(value)) return value;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    return read();
  }

  ProviderContainer containerFor(TestHarness h) {
    final c = ProviderContainer(overrides: h.overrides());
    addTearDown(c.dispose);
    return c;
  }

  TestHarness harness() => TestHarness(settings: AppSettings(cloudServer: cloud.url));

  test('Easy MAM Cloud shows in Finder while signed in, follows the setting, and goes on sign-out', () async {
    final dir = Directory.systemTemp.createTempSync('emai_drive');
    addTearDown(() => dir.deleteSync(recursive: true));
    final h = harness();
    h.platform.sessionDirectory = dir.path;
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = containerFor(h);
    final sub = c.listen(cloudDriveProvider, (_, _) {});
    addTearDown(sub.close);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    expect(h.platform.cloudFolderProject, isNull);

    await c.read(cloudAccountProvider.notifier).signIn();
    final shown = await eventually(() => c.read(cloudDriveProvider), (d) => d.shown);
    expect(shown.path, isNotNull);
    expect(h.platform.cloudFolderProject, 7);
    // The session is in the shared folder (for the extension), not in the app's own store.
    expect(File('${dir.path}/cloud.session').existsSync(), isTrue);
    expect(h.platform.secrets, isEmpty);

    expect(shown.enabled, isTrue);

    // A Mac keeps a new folder off until it is turned on in System Settings.
    h.platform.cloudFolderOn = false;
    await c.read(settingsProvider.notifier).update((s) => s.copyWith(cloudFolder: false));
    await c.read(settingsProvider.notifier).update((s) => s.copyWith(cloudFolder: true));
    final off = await eventually(() => c.read(cloudDriveProvider), (d) => d.shown && !d.enabled);
    expect(off.enabled, isFalse);
    await c.read(cloudDriveProvider.notifier).open(); // goes to where it is turned on
    expect(h.platform.launched, contains('cloud-folder-settings'));
    h.platform.cloudFolderOn = true;

    // In-app changes make the folder look again shortly.
    c.read(cloudDriveProvider.notifier).changed();
    await eventually(() => h.platform.cloudFolderSignals, (s) => s.isNotEmpty, tries: 200);
    expect(h.platform.cloudFolderSignals, [7]);

    await c.read(settingsProvider.notifier).update((s) => s.copyWith(cloudFolder: false));
    await eventually(() => c.read(cloudDriveProvider), (d) => !d.shown);
    expect(h.platform.cloudFolderProject, isNull);
    await c.read(settingsProvider.notifier).update((s) => s.copyWith(cloudFolder: true));
    await eventually(() => c.read(cloudDriveProvider), (d) => d.shown);

    await c.read(cloudAccountProvider.notifier).signOut();
    await eventually(() => c.read(cloudDriveProvider), (d) => !d.shown);
    expect(h.platform.cloudFolderProject, isNull);
    expect(File('${dir.path}/cloud.session').existsSync(), isFalse);
  });
}
