import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_api.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/data/cloud/shared_session.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/domain/entities/library_source.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_auto_upload.dart';
import 'package:easy_mam/features/cloud/cloud_folder.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/cloud_uploads.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';

void main() {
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

  test('server addresses are normalised', () {
    expect(CloudClient.normalizeServer('mam.example.com/api/'), 'https://mam.example.com');
    expect(CloudClient.normalizeServer('http://10.0.0.2:8080'), 'http://10.0.0.2:8080');
    expect(() => CloudClient.normalizeServer('ftp://x'), throwsA(isA<CloudException>()));
  });

  test('signing in through the app address keeps the session in the Keychain', () async {
    final h = harness();
    h.platform.onAuthenticate = (url) async {
      expect(url.queryParameters['callbackUrl'], CloudSignIn.appCallback);
      return '${CloudSignIn.appCallback}?code=good-code';
    };
    final c = containerFor(h);
    final account = c.read(cloudAccountProvider.notifier);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    await account.signIn();
    final state = c.read(cloudAccountProvider);
    expect(state.phase, CloudPhase.signedIn);
    expect(state.user?.displayName, 'Reza H');
    expect(state.project?.name, 'Newsroom');
    expect(h.platform.secrets['cloud.session'], contains('access-1'));
    // Plan and storage come next.
    final quota = await eventually(() => c.read(cloudAccountProvider).quota, (q) => q != null);
    expect(quota!.usedBytes, 25 << 30);

    // The next start is signed in already.
    final next = harness();
    next.platform.secrets.addAll(h.platform.secrets);
    final again = containerFor(next);
    final restored = await eventually(() => again.read(cloudAccountProvider).phase, (p) => p != CloudPhase.starting);
    expect(restored, CloudPhase.signedIn);
    expect(again.read(cloudAccountProvider).project?.name, 'Newsroom');

    // Signing out forgets it.
    await again.read(cloudAccountProvider.notifier).signOut();
    expect(next.platform.secrets, isEmpty);
    expect(again.read(cloudAccountProvider).phase, CloudPhase.signedOut);
  });

  test('a server that does not allow the app address returns to a local one', () async {
    cloud.acceptAppCallback = false;
    final h = harness();
    final client = CloudClient(cloud.url);
    addTearDown(client.close);
    final port = await _freePort();
    h.platform.onAuthenticate = (url) async {
      final callback = Uri.parse(url.queryParameters['callbackUrl']!);
      expect(callback.port, port);
      // The browser, after the identity provider: back to the app's local address.
      final http = HttpClient();
      final r = await (await http.getUrl(callback.replace(queryParameters: {'code': 'good-code'}))).close();
      expect(await r.transform(const SystemEncoding().decoder).join(), contains('signed in'));
      http.close();
      return Completer<String?>().future; // the sheet stays open until closed by the app
    };
    final code = await CloudSignIn(client, h.platform, loopbackPorts: [port]).code('/api/Login/Login');
    expect(code, 'good-code');
  });

  test('an account in several projects chooses one', () async {
    cloud.exchangeStatus = 'requires_project_selection';
    final h = harness();
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = containerFor(h);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    await c.read(cloudAccountProvider.notifier).signIn();
    expect(c.read(cloudAccountProvider).phase, CloudPhase.chooseProject);
    expect(c.read(cloudAccountProvider).pending!.projects.map((p) => p.name), ['Newsroom', 'Studio']);
    await c.read(cloudAccountProvider.notifier).chooseProject(8);
    expect(c.read(cloudAccountProvider).project?.name, 'Studio');
  });

  test('a closed sign-in sheet or a bad code leaves the person signed out with a reason', () async {
    final h = harness();
    final c = containerFor(h);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    h.platform.onAuthenticate = (_) async => null;
    await c.read(cloudAccountProvider.notifier).signIn();
    expect(c.read(cloudAccountProvider).phase, CloudPhase.signedOut);
    expect(c.read(cloudAccountProvider).error, isNull);
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=old';
    await c.read(cloudAccountProvider.notifier).signIn();
    expect(c.read(cloudAccountProvider).error, contains('expired'));
  });

  test('an expiring token is renewed with the refresh cookie; a refused one ends the session', () async {
    cloud.accessLifetime = 5; // within the client's 30 s margin: renewed before each call
    final client = CloudClient(cloud.url);
    addTearDown(client.close);
    final api = CloudApi(client);
    client.pendingCookies['EasyMamRefresh'] = 'cookie-1';
    cloud.refreshCookie = 'cookie-1';
    final token = (await api.exchangeCode('/api/Login/ExchangeCode', 'good-code')).token!;
    client.begin(token);
    final bins = await api.bins();
    expect(bins.map((b) => b.name), ['Projects', 'Archive']);
    expect(cloud.refreshes, 1);
    expect(client.session!.cookies['EasyMamRefresh'], cloud.refreshCookie);

    // The server forgets the session: the next call ends it here too.
    CloudSession? ended = client.session;
    client.onSession = (s) => ended = s;
    cloud.refreshCookie = 'revoked';
    await expectLater(api.bins(), throwsA(isA<CloudException>().having((e) => e.status, 'status', 401)));
    expect(ended, isNull);
  });

  test('a session shared with the Finder extension is renewed once, and each side uses the other\'s renewal', () async {
    final dir = Directory.systemTemp.createTempSync('emai_shared');
    addTearDown(() => dir.deleteSync(recursive: true));
    final app = CloudClient(cloud.url)..shared = SharedSessionFile(dir);
    addTearDown(app.close);
    app.pendingCookies['EasyMamRefresh'] = 'cookie-1';
    cloud.refreshCookie = 'cookie-1';
    final token = (await CloudApi(app).exchangeCode('/api/Login/ExchangeCode', 'good-code')).token!;
    app.begin(token);
    // Both hold a token that has run out (the refresh cookie works once).
    final expired = app.session!.copyWith(
      token: CloudToken.fromJson({...token.toJson(), 'accessTokenExpiration': '2020-01-01T00:00:00.000Z'}),
    );
    app.session = expired;
    await app.shared!.write(app.server, expired);
    // The extension: another process with its own reader of the same file.
    final extension = CloudClient(cloud.url)..shared = SharedSessionFile(dir);
    addTearDown(extension.close);
    extension.session = await extension.shared!.read(cloud.url);
    expect(extension.session, isNotNull);

    final results = await Future.wait([CloudApi(app).bins(), CloudApi(extension).bins()]);
    expect(results.map((r) => r.length), [2, 2]);
    expect(cloud.refreshes, 1); // the second one used the first one's new tokens
    expect(app.session!.token.accessToken, extension.session!.token.accessToken);
    final stored = await SharedSessionFile(dir).read(cloud.url);
    expect(stored!.token.accessToken, app.session!.token.accessToken);
    expect(stored.cookies['EasyMamRefresh'], cloud.refreshCookie);

    // The extension renews again later; the app picks that up instead of using its spent cookie.
    final later = extension.session!.copyWith(
      token: CloudToken.fromJson({
        ...extension.session!.token.toJson(),
        'accessTokenExpiration': '2020-01-01T00:00:00.000Z',
      }),
    );
    extension.session = later;
    await CloudApi(extension).bins();
    expect(cloud.refreshes, 2);
    await Future<void>.delayed(const Duration(milliseconds: 1100)); // file times have 1 s steps on some systems
    await CloudApi(app).bins();
    expect(cloud.refreshes, 2);
    expect(app.session!.token.accessToken, extension.session!.token.accessToken);
  });

  test('folders and pages of files are read from the cloud', () async {
    final h = harness();
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = containerFor(h);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    await c.read(cloudAccountProvider.notifier).signIn();
    const key = (id: 10, name: 'Projects');
    final sub = c.listen(cloudFolderProvider(key), (_, _) {});
    addTearDown(sub.close);
    final first = await eventually(() => c.read(cloudFolderProvider(key)), (s) => !s.loading);
    expect(first.assets, hasLength(CloudApi.pageSize));
    expect(first.total, 75);
    await c.read(cloudFolderProvider(key).notifier).loadMore();
    final all = c.read(cloudFolderProvider(key));
    expect(all.assets, hasLength(75));
    expect(all.hasMore, isFalse);
    expect(all.assets.first.thumbnailUrl, startsWith('/api/'));
  });

  test('a service down for a moment is read again; changes are not repeated; what failed is named', () async {
    final h = harness();
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = containerFor(h);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    await c.read(cloudAccountProvider.notifier).signIn();
    final api = c.read(cloudApiProvider);

    // Two 503s, then an answer: the reader never sees them.
    cloud.unavailable['/api/Bin/getSubBinList'] = 2;
    expect((await api.bins()).map((b) => b.name), containsAll(['Projects', 'Archive']));
    expect(cloud.requests.where((r) => r == 'GET /api/Bin/getSubBinList'), hasLength(3));

    // Down for longer than the retries: the error names the call and its status.
    cloud.unavailable['/api/Bin/getSubBinList'] = 10;
    final failure = await api.bins().then<CloudException?>((_) => null, onError: (Object e) => e as CloudException);
    expect(failure?.status, 503);
    expect(failure?.temporary, isTrue);
    expect(failure?.details, 'GET Bin/getSubBinList · HTTP 503');
    cloud.unavailable.clear();

    // A change is sent once, even when the answer is a 503.
    cloud.unavailable['/api/Bin/createBin'] = 1;
    await expectLater(api.createBin('New'), throwsA(isA<CloudException>()));
    expect(cloud.requests.where((r) => r == 'POST /api/Bin/createBin'), hasLength(1));
  });

  test('an open folder that failed for a moment is read again by itself', () async {
    final h = harness();
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = containerFor(h);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    await c.read(cloudAccountProvider.notifier).signIn();
    cloud.unavailable['/api/Bin/getSubBinList'] = 4; // more than the client's own retries
    const key = (id: null, name: '');
    final sub = c.listen(cloudFolderProvider(key), (_, _) {});
    addTearDown(sub.close);
    final failed = await eventually(() => c.read(cloudFolderProvider(key)), (s) => s.failure != null);
    expect(failed.retrying, isTrue);
    expect(failed.failure?.details, 'GET Bin/getSubBinList · HTTP 503');
    final back = await eventually(
      () => c.read(cloudFolderProvider(key)),
      (s) => s.bins.isNotEmpty,
      tries: 400, // the first retry waits 5 s
    );
    expect(back.error, isNull);
    expect(back.bins.map((b) => b.name), ['Archive', 'Projects']);
  });

  test('a library item is uploaded in parts, checked, and linked to its cloud copy', () async {
    final dir = Directory.systemTemp.createTempSync('emai_upload');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/beach.mp4')..writeAsBytesSync(List.filled(2600, 7));
    final h = TestHarness(
      settings: AppSettings(cloudServer: cloud.url),
      videos: [VideoItem(id: 'v1', path: file.path, name: 'beach.mp4', addedAt: DateTime(2026), size: 2600)],
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = containerFor(h);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    await c.read(cloudAccountProvider.notifier).signIn();
    final uploads = c.read(cloudUploadsProvider.notifier);
    final item = c.read(libraryProvider).store.get('v1')!;
    await uploads.uploadItems([item]);
    final done = await eventually(
      () => c.read(cloudUploadsProvider).uploads.single,
      (u) => u.stage == UploadStage.done || u.stage == UploadStage.failed,
    );
    expect(done.error, isNull);
    expect(done.stage, UploadStage.done);
    expect(done.binName, CloudUploads.defaultBin);
    expect(cloud.sessions.values.single['completed'], 3); // 2600 bytes in parts of 1024
    expect(cloud.stored.values.fold<int>(0, (n, b) => n + b.length), 2600);
    final link = c.read(libraryProvider).store.cloudLink('v1');
    expect(link?.asset, done.assetId);
    expect(link?.project, 7);
  });

  test('a watched folder set to upload automatically follows into folders of its name', () async {
    final dir = Directory.systemTemp.createTempSync('emai_auto');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/Holiday/Day 1').createSync(recursive: true);
    final top = File('${dir.path}/Holiday/sea.mp4')..writeAsBytesSync(List.filled(900, 1));
    final inner = File('${dir.path}/Holiday/Day 1/boat.mp4')..writeAsBytesSync(List.filled(700, 2));
    final source = LibrarySource(
      id: 's1',
      kind: SourceKind.folder,
      name: 'Holiday',
      path: '${dir.path}/Holiday',
      addedAt: DateTime(2026),
      autoUpload: true,
    );
    expect(folderPathFor(source, top.path), ['Holiday']);
    expect(folderPathFor(source, inner.path), ['Holiday', 'Day 1']);

    final h = TestHarness(
      settings: AppSettings(cloudServer: cloud.url),
      videos: [
        VideoItem(id: 'a', path: top.path, name: 'sea.mp4', addedAt: DateTime(2026), size: 900),
        VideoItem(id: 'b', path: inner.path, name: 'boat.mp4', addedAt: DateTime(2026), size: 700),
      ],
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    final c = containerFor(h);
    await eventually(() => c.read(cloudAccountProvider).phase, (p) => p == CloudPhase.signedOut);
    await c.read(cloudAccountProvider.notifier).signIn();
    final store = c.read(libraryProvider).store;
    c.read(cloudUploadsProvider.notifier).uploadToFolders([
      for (final id in ['a', 'b']) (store.get(id)!, folderPathFor(source, store.get(id)!.path)),
    ]);
    final done = await eventually(
      () => c.read(cloudUploadsProvider).uploads,
      (u) => u.length == 2 && u.every((x) => x.stage == UploadStage.done || x.stage == UploadStage.failed),
    );
    expect(done.map((u) => u.error), [null, null]);
    expect(
      {for (final u in done) u.name: u.binName},
      {
        'sea.mp4': '${AppSettings.defaultUploadFolder} / Holiday',
        'boat.mp4': '${AppSettings.defaultUploadFolder} / Holiday / Day 1',
      },
    );
    // One folder each, nested as on disk.
    int bin(String name, int? parent) =>
        cloud.bins.singleWhere((b) => b['name'] == name && b['id_parent_bin'] == parent)['id_bin']! as int;
    final root = bin(AppSettings.defaultUploadFolder, null);
    final holiday = bin('Holiday', root);
    bin('Day 1', holiday);
    // Already on its way or uploaded: not queued again.
    c.read(cloudUploadsProvider.notifier).uploadToFolders([
      (store.get('a')!, ['Holiday']),
    ]);
    expect(c.read(cloudUploadsProvider).uploads, hasLength(2));
  });
}

Future<int> _freePort() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = s.port;
  await s.close();
  return port;
}
