import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_api_features.dart';
import 'package:easy_mam/data/cloud/cloud_api_more.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';

void main() {
  late FakeCloud cloud;
  late ProviderContainer c;

  setUp(() async {
    cloud = await FakeCloud.start();
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url));
    h.platform.onAuthenticate = (_) async => 'easymam://auth?code=good-code';
    c = ProviderContainer(overrides: h.overrides());
    for (var i = 0; i < 200 && c.read(cloudAccountProvider).phase != CloudPhase.signedOut; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await c.read(cloudAccountProvider.notifier).signIn();
  });
  tearDown(() async {
    c.dispose();
    await cloud.close();
  });

  test('the recycle bin restores, and deletes for good once approved with a code', () async {
    final api = c.read(cloudApiProvider);
    await api.deleteAssets([101, 102, 103]);
    expect((await api.recycleBin()).map((a) => a.id), [101, 102, 103]);

    await api.restore([101]);
    expect((await api.recycleBin()).map((a) => a.id), [102, 103]);

    // Approval: the first try is refused with the operation's scope.
    final refused = await api
        .purge([102])
        .then<CloudException?>((_) => null, onError: (Object e) => e as CloudException);
    expect(refused?.mfaRequired, isTrue);
    expect(refused?.scope, 'recycle-delete');
    await expectLater(api.mfaVerify('000000', 'recycle-delete'), throwsA(isA<CloudException>()));
    final proof = await api.mfaVerify('123456', 'recycle-delete');
    await api.purge([102], proof: proof);
    expect(cloud.purged, [102]);
    expect((await api.recycleBin()).map((a) => a.id), [103]);
  });

  test('copying, folder colours, versions, collections and captions', () async {
    final api = c.read(cloudApiProvider);
    await api.copyAssets([101], 11);
    expect(cloud.copies, [(101, 11)]);

    await api.setFolderColor(10, '#e5484d');
    expect(cloud.folderColors[10], '#e5484d');
    expect((await api.folderGeneral(10))['color'], '#e5484d');
    await api.setFolderColor(10, null);
    expect(cloud.folderColors[10], isNull);

    expect((await api.versions(101)).single.name, 'v1 of 101');
    expect((await api.collection(101)).single.name, 'captions.srt');
    final track = (await api.captions(101)).single;
    expect(track.cues.map((c) => c.text), ['Hello there', 'General Kenobi']);
    expect(track.cues.last.start, 1.5);
  });

  test('find by media sends the file as a form and reads the matches', () async {
    final api = c.read(cloudApiProvider);
    final file = File('${Directory.systemTemp.createTempSync('media').path}/look.jpg')
      ..writeAsStringSync('not really a jpeg');
    final hits = await api.searchVisualByMedia(file);
    expect(cloud.mediaSearches.single, contains('filename="look.jpg"'));
    expect(cloud.mediaSearches.single, contains('not really a jpeg'));
    expect(hits.single.asset.id, 101);
    expect(hits.single.segments.single, (1.0, 3.0));
  });

  test('publishing to a connected social account', () async {
    final api = c.read(cloudApiProvider);
    final account = (await api.socialAccounts()).single;
    expect(account.platform, 'youtube');
    final id = await api.publish(
      asset: 101,
      account: account.id,
      platform: account.platform,
      type: 'short',
      title: ' Goal ',
      description: 'The winner',
      privacy: 'unlisted',
      start: 2,
      end: 7.5,
    );
    expect(id, 41);
    final sent = cloud.publications.single;
    expect(sent['title'], 'Goal');
    expect(sent['publicationType'], 'short');
    expect(sent['segments'], [
      {'startMilliseconds': 2000, 'durationMilliseconds': 5500},
    ]);
    expect(sent.containsKey('scheduledAtUtc'), isFalse);
    final post = await api.publication(id);
    expect(post.finished, isTrue);
    expect(post.url, 'https://youtu.be/x');
    expect((await api.publicationsOf(101)).single.title, 'Goal');
  });

  test('processing jobs and the history', () async {
    final api = c.read(cloudApiProvider);
    final running = await api.jobs(from: DateTime.utc(2026, 11, 1));
    expect(running.first.type, CloudJobType.proxy);
    expect(running.first.progress, 40);
    expect(running.first.typeToken, 'Proxy_Generation');
    expect(running.first.server, 'proc-1');
    expect(running.map((j) => j.state), [CloudJobState.active, CloudJobState.pending, CloudJobState.failed]);
    expect(running.first.elapsed(DateTime.utc(2026, 11, 1, 10, 1, 10)), '00:01:00');
    expect(cloud.taskQueries.first['minCreateTime'], '2026-11-01T00:00:00.000Z');
    expect(cloud.taskQueries.first.containsKey('maxCreateTime'), isFalse);
    final finished = await api.jobs(finished: true);
    expect(finished.single.done, isTrue);
    expect(finished.single.state, CloudJobState.completed);
    expect(formatToken('Proxy_Genaration'), 'Proxy Generation');

    await api.setJobsActive([1], false);
    expect(cloud.jobActive[false], [1]);
    await api.retryJob(5);
    expect(cloud.retried, [5]);

    await api.createJobs([101, 103], CloudJobType.speechToText, priority: 1);
    expect(cloud.createdJobs.single['job_type'], 6);
    expect(cloud.createdJobs.single['id_file_list'], [101, 103]);

    final (entries, more) = await api.history();
    expect(entries.first.actionLabel, 'Rename asset');
    expect(entries.first.user, 'Reza H');
    expect(entries.first.assetId, 101);
    expect(entries[1].user, 'sam');
    final parsed = entries[1].parsed;
    expect((parsed.kind, parsed.subject, parsed.detail), ('Asset', 'clip3.mp4', 'Trimpoint: Goal'));
    expect(entries[1].reference, (label: 'Asset', value: '103'));
    expect(entries[2].ok, isFalse);
    expect(entries[2].assetId, isNull);
    expect(more, isFalse);
  });
}
