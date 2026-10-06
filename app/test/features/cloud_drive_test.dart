import 'dart:io';

import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_drive.dart';
import 'package:easy_mam/data/cloud/cloud_sync_engine.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/cloud_sync_host.dart';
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
    expect(h.platform.cloudFolderSignals, everyElement(7)); // (one more may come from showing it at start)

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

  test('on Windows and Linux the app serves the folder: it answers, passes cloud changes on, and goes', () async {
    final native = _FakeSyncRoot();
    final h = harness();
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = ProviderContainer(overrides: [...h.overrides(), syncRootNativeProvider.overrideWithValue(native)]);
    addTearDown(c.dispose);
    final sub = c.listen(cloudDriveProvider, (_, _) {});
    addTearDown(sub.close);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    expect(native.started, isNull);

    await c.read(cloudAccountProvider.notifier).signIn();
    final shown = await eventually(() => c.read(cloudDriveProvider), (d) => d.shown);
    expect(shown.path, endsWith('Easy MAM'));
    expect(native.started, (shown.path, 'Easy MAM', 7));

    // The native side asks; the engine answers from the cloud.
    final top = (await native.ask('list', {'path': ''}))! as List;
    expect(top.map((e) => (e as Map)['name']), unorderedEquals(['Projects', 'Archive']));
    await native.ask('list', {'path': 'Projects'});
    final file = (await native.ask('fetch', {'path': 'Projects/clip2.mp4'}))! as String;
    expect(File(file).readAsStringSync(), 'content-102');
    await expectLater(native.ask('list', {'path': 'Nowhere/else'}), throwsA(anything));

    // A change in the cloud reaches the native side on the next look.
    cloud.assets.add({'id_asset': 700, 'name': 'late.mp4', 'type': 'Video', 'id_parent_bin': 10});
    c.read(cloudDriveProvider.notifier).changed();
    await eventually(() => native.applied, (a) => a.isNotEmpty, tries: 300);
    expect(native.applied.single.$1, 'Projects');
    expect(native.applied.single.$2.added.single.name, 'late.mp4');

    await c.read(cloudAccountProvider.notifier).signOut();
    await eventually(() => native.stopped, (s) => s != null);
    expect(native.stopped, isTrue); // unregistered: gone from the sidebar and the disk
    expect(c.read(cloudDriveProvider).shown, isFalse);
  });
}

class _FakeSyncRoot implements SyncRootNative {
  (String, String, int)? started;
  bool? stopped;
  final applied = <(String, SyncChanges)>[];
  Future<Object?> Function(String, Map<String, Object?>)? _handler;

  Future<Object?> ask(String method, Map<String, Object?> args) => _handler!(method, args);

  @override
  Future<bool> available() async => true;
  @override
  Future<void> start({required String root, required String name, required int project}) async =>
      started = (root, name, project);
  @override
  Future<void> stop({bool unregister = false}) async => stopped = unregister;
  @override
  Future<void> apply(String path, SyncChanges changes) async => applied.add((path, changes));
  @override
  void setHandler(Future<Object?> Function(String method, Map<String, Object?> args)? handler) => _handler = handler;
}
