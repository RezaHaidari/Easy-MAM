// The pure logic of Activity, Saved, Help and shared links, ported with the web's unit tests
// (tests/unit/ops.test.ts, share-contracts.test.ts, share.test.ts).
import 'package:easy_mam/data/cloud/cloud_api_activity.dart';
import 'package:easy_mam/data/cloud/cloud_api_favorites.dart';
import 'package:easy_mam/data/cloud/cloud_api_share.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_favorites.dart';
import 'package:easy_mam/features/cloud/public_share_page.dart';
import 'package:easy_mam/features/help/help_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('process jobs', () {
    const noDate = '0001-01-01T00:00:00';
    ProcessJob job(Map<String, Object?> over) => ProcessJob.fromJson({
      'id_archive_job': 1,
      'filename': 'a.mxf',
      'archive_server': 'S',
      'job_type': 'Proxy_Genaration',
      'createTime': '2026-11-03T10:00:00Z',
      'startTime': noDate,
      'complateTime': noDate,
      'progress': 0,
      'result': '',
      'active': true,
      ...over,
    });

    test('tell queued, running, done and failed jobs apart', () {
      expect(job({}).state, JobState.pending);
      expect(job({'startTime': '2026-11-03T10:01:00Z', 'progress': 40}).state, JobState.active);
      expect(job({'complateTime': '2026-11-03T10:05:00Z'}).state, JobState.completed);
      expect(job({'result': 'L*FailedL*'}).state, JobState.failed);
      expect(job({'active': false}).paused, isTrue);
      expect(job({'active': false, 'result': 'L*FailedL*'}).paused, isFalse);
    });

    test('know every type by number and by name, whatever the spelling', () {
      expect([for (final j in jobTypes) (j.value, j.name)], [
        (1, 'Thumbnail_Generation'),
        (2, 'Proxy_Genaration'),
        (3, 'Transcoding'),
        (4, 'Quality_Check'),
        (5, 'Vector_Generation'),
        (6, 'Speech_To_Text_Generation'),
        (7, 'Fingerprint_Generation'),
        (8, 'Face_Vector_Generation'),
        (9, 'Ocr_Generation'),
      ]);
      expect(jobType(2)?.name, 'Proxy_Genaration');
      expect(jobType('Proxy_Generation')?.value, 2);
      expect(jobType('8')?.label, 'Face recognition');
      expect(jobType('Ocr_Generation')?.label, 'Text in picture (OCR)');
      expect(jobType('Archive'), isNull);
      expect(job({'job_type': 12}).typeToken, 'Job_12');
      expect(formatJobToken('Proxy_Genaration'), 'Proxy Generation');
    });

    test('read the outcome between markers and the detail after it', () {
      expect(jobResult('L*SuccessedL*'), (outcome: JobOutcome.succeeded, label: 'Succeeded', detail: ''));
      expect(
        jobResult('L*FailedL* The media could not be decoded.'),
        (outcome: JobOutcome.failed, label: 'Failed', detail: 'The media could not be decoded.'),
      );
      expect(jobResult('L*FailedL*: no audio track').detail, 'no audio track');
      expect(jobResult('L*CanceledL*').outcome, JobOutcome.canceled);
      expect(jobResult('L1SuccessedL').outcome, JobOutcome.succeeded);
    });

    test('pass plain text through and give one line for copying', () {
      expect(jobResult('Failed: no speech found'), (outcome: JobOutcome.failed, label: 'Failed', detail: 'no speech found'));
      expect(jobResult('Errors in the log'), (outcome: null, label: 'Errors in the log', detail: ''));
      expect(jobResult(null), (outcome: null, label: '', detail: ''));
      expect(jobResultText('L*FailedL* The media could not be decoded.'), 'Failed: The media could not be decoded.');
      expect(jobResultText('L*SuccessedL*'), 'Succeeded');
    });

    test('read the processing window; 00:00–00:00 is none', () {
      expect(job({'schedule_start': '22:00:00', 'schedule_end': '06:00:00'}).window, (start: 79200, end: 21600));
      expect(job({'schedule_start': {'ticks': 0}, 'schedule_end': {'ticks': 0}}).window, isNull);
      expect(formatWindow((start: 79200, end: 21600)), '22:00–06:00');
      expect(timeOfDay(79200), '22:00:00');
      expect(fromClock('6:30'), 23400);
      expect(fromClock('noon'), isNull);
    });

    test('format elapsed time', () {
      final j = job({'startTime': '2026-11-03T10:00:00Z', 'complateTime': '2026-11-03T11:02:03Z'});
      expect(j.elapsed(DateTime.now()), '01:02:03');
      expect(job({}).elapsed(DateTime.now()), '—');
    });
  });

  group('help', () {
    const releases = [
      Release(version: '3.0.0', date: 'November 17, 2026', features: ['Search-first interface']),
      Release(version: '2.0.0', date: 'May 26, 2024', fixes: ['Upload resumes']),
    ];
    test('release notes match every word of the search', () {
      expect(filterReleases(releases, ''), releases);
      expect(filterReleases(releases, 'upload 2024').map((r) => r.version), ['2.0.0']);
      expect(filterReleases(releases, 'search 2024'), isEmpty);
    });
  });

  group('bookmarks', () {
    CloudAsset asset(int id, String name, String at) =>
        CloudAsset.fromJson({'id_asset': id, 'name': name, 'type': 'Video', 'bookmarkedAt': at});
    final assets = [asset(1, 'b clip', '2026-01-02'), asset(2, 'a clip', '2026-01-03')];
    const pins = [(10, 'News')];

    test('answer the server query from this device', () {
      final all = localBookmarks(assets, pins, const FavoriteQuery());
      expect(all.total, 3);
      expect(all.rows.first.name, 'a clip');
      expect(localBookmarks(assets, pins, const FavoriteQuery(type: 'Bin')).rows.single.folder, isTrue);
      final byName = localBookmarks(assets, pins, const FavoriteQuery(sortBy: 'name', descending: false));
      expect(byName.rows.map((r) => r.name), ['a clip', 'b clip', 'News']);
      expect(localBookmarks(assets, pins, const FavoriteQuery(searchText: 'NEW')).rows.single.key, 'b:10');
      expect(localBookmarks(assets, pins, const FavoriteQuery(pageSize: 2, pageIndex: 1)).rows, hasLength(1));
    });

    test('a toggle made here wins over the row flag', () {
      const s = BookmarksState(mode: BookmarkMode.server, overrides: {'a:1': false});
      expect(s.asset(1, isFavorite: true), isFalse);
      expect(s.asset(2, isFavorite: true), isTrue);
      expect(s.asset(3), isFalse);
    });

    test('server rows name exactly one target', () {
      final folder = BookmarkRow.fromServer(FavoriteItem.fromJson({'id_user_favorite': 1, 'id_bin': 5, 'name': 'F'}));
      final file = BookmarkRow.fromServer(
        FavoriteItem.fromJson({'id_user_favorite': 2, 'id_asset': 7, 'name': 'A', 'type': 'Image'}),
      );
      expect((folder.key, folder.type), ('b:5', 'Bin'));
      expect((file.key, file.type), ('a:7', 'Image'));
      expect(const FavoriteQuery(pageSize: 500, pageIndex: -1).toJson(), containsPair('PageSize', 100));
    });
  });

  group('shared links', () {
    test('read links from before audiences as links for anyone; names fall back', () {
      final l = ShareLink.fromJson({
        'idSharedLink': 3,
        'targetType': 'Asset',
        'idAsset': 9,
        'idBin': null,
        'targetName': null,
        'allowDownload': false,
        'revoked': false,
        'policyVersion': 1,
        'createdAtUtc': '2026-11-01T00:00:00Z',
        'expiresAtUtc': '2099-01-01T00:00:00Z',
      });
      expect(l.access, ShareAccess.public);
      expect(l.targetName, 'Asset 9');
      expect(l.state, LinkState.active);
    });

    test('keep the chosen people, named or not', () {
      final l = ShareLink.fromJson({
        'idSharedLink': 3,
        'targetType': 'Folder',
        'idBin': 2,
        'accessType': 'SelectedUsers',
        'recipientGlobalUserIds': [101, 105],
        'recipients': [
          {'idGlobalUser': 101, 'name': 'Alice', 'lastname': 'Martin'},
        ],
        'expiresAtUtc': '2000-01-01T00:00:00Z',
      });
      expect(l.people.map((r) => r.label), ['Alice Martin', 'User 105']);
      expect(l.state, LinkState.expired);
      expect(const ShareRecipient(id: 4, email: 'e@x.com').label, 'e@x.com');
      expect(const ShareRecipient(id: 4, username: 'sam', email: 'e@x.com').label, 'sam');
    });

    test('need one to a hundred people for a link for chosen people; send the audience explicitly', () {
      final now = DateTime(2026, 12, 2);
      final soon = now.add(const Duration(days: 7));
      expect(ShareLinkPolicy(expiresAt: soon, access: ShareAccess.selectedUsers).validate(now), 'Pick at least one person.');
      expect(ShareLinkPolicy(expiresAt: now.add(const Duration(days: 31))).validate(now), startsWith('Links can expire'));
      expect(ShareLinkPolicy(expiresAt: now).validate(now), 'Choose an expiry in the future.');
      expect(ShareLinkPolicy(expiresAt: soon, maxPlays: 0).validate(now), startsWith('Usage limits'));
      final people = ShareLinkPolicy(expiresAt: soon, access: ShareAccess.selectedUsers, recipientIds: [1, 1, 2]);
      expect(people.validate(now), isNull);
      expect(people.toJson()['recipientGlobalUserIds'], [1, 2]);
      expect(ShareLinkPolicy(expiresAt: soon, recipientIds: [1]).toJson()['recipientGlobalUserIds'], isEmpty);
      expect(ShareLinkPolicy(expiresAt: soon).toJson()['accessType'], 'Public');
    });

    test("follow the server's codes, else the status", () {
      expect(shareFailure(const SharedContentError(401, 'share_sign_in_required')), ShareFailure.signIn);
      expect(shareFailure(const SharedContentError(403, 'share_not_recipient')), ShareFailure.notRecipient);
      expect(shareFailure(const SharedContentError(410)), ShareFailure.expired);
      expect(shareFailure(const SharedContentError(429), ShareAction.download), ShareFailure.downloadLimit);
      expect(shareFailure(const SharedContentError(429), ShareAction.play), ShareFailure.playLimit);
      expect(shareFailure(const SharedContentError(403), ShareAction.download), ShareFailure.downloadNotAllowed);
      expect(shareFailure(const SharedContentError(403)), ShareFailure.notRecipient);
      expect(shareFailure(const SharedContentError(409)), ShareFailure.processing);
      expect(shareFailure(const SharedContentError(404)), ShareFailure.unavailable);
      expect(shareFailure(const SharedContentError()), ShareFailure.error);
      expect(shareFailure(StateError('x')), ShareFailure.error);
    });

    test('accept only a project number and a two-part token', () {
      expect(readShareLocation(Uri.parse('/share?p=1&t=abc.def')), (project: 1, token: 'abc.def'));
      expect(readShareLocation(Uri.parse('/share?p=0&t=abc.def')), isNull);
      expect(readShareLocation(Uri.parse('/share?p=1&t=abc')), isNull);
      expect(readShareLocation(Uri.parse('/share')), isNull);
      expect(shareDuration(3723000), '1:02:03');
      expect(shareDuration(65000), '1:05');
      expect(shareDuration(0), '');
    });
  });
}
