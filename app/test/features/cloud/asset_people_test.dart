import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_asset_people.dart';
import 'package:easy_mam/features/cloud/cloud_asset_vision.dart';
import 'package:easy_mam/features/cloud/cloud_capabilities.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A cloud client that records calls and answers from a script.
class _Server extends CloudClient {
  _Server() : super('https://example.invalid');

  final calls = <(String, String, Object?)>[];

  @override
  Future<Object?> send(
    String method,
    String endpoint, {
    Map<String, Object?> query = const {},
    Object? body,
    bool auth = true,
    void Function(int sent)? onProgress,
    Duration timeout = const Duration(seconds: 30),
    bool retried = false,
    int? attempts,
    Map<String, String> headers = const {},
    bool signInStep = false,
  }) async {
    calls.add((method, endpoint, body));
    if (endpoint == 'Face/persons') {
      return {
        'total': 1,
        'items': [
          {'id_person': 1, 'name': 'Maya', 'is_labelled': true, 'media_count': 3, 'thumbnail_face_id': 2},
        ],
      };
    }
    if (endpoint == 'Face/faces/assign') return {'person_id': 1};
    return null;
  }
}

const _box = VisionBox(0.43, 0.11, 0.107, 0.251);

/// The web's `card` in tests/unit/face-boxes.test.ts.
AssetFace card(
  int id,
  double start,
  double end, {
  int? personId,
  String? personName,
  String? status,
  VisionBox? box = _box,
  bool noBox = false,
  double quality = 1,
}) => AssetFace(
  id: id,
  fileId: 12,
  assetId: 13,
  start: start,
  end: end,
  at: start,
  quality: quality,
  observations: 1,
  personId: personId,
  personName: personName,
  status: status,
  thumbnailPath: faceThumbPath(id),
  box: noBox ? null : box,
);

void main() {
  // tests/unit/face-boxes.test.ts, against the Dart port.
  group('face boxes', () {
    test('keeps only faces with a box, in start order, clipped to the picture', () {
      final index = FaceIndex.of([
        card(3, 38, 43),
        card(1, 0, 0),
        card(2, 5, 6, noBox: true),
        card(4, 9, 9, box: const VisionBox(0.95, -0.1, 0.2, 0.3)),
      ]);
      expect(index.tracks.map((t) => t.id), [1, 4, 3]);
      final b = index.tracks[1].box;
      expect([b.x, b.y], [0.95, 0]);
      expect(b.w, closeTo(0.05, 1e-6));
      expect(b.h, closeTo(0.2, 1e-6));
      expect(index.longest, 5);
    });

    test('finds the faces on screen at a time, a single sample included', () {
      final index = FaceIndex.of([card(1, 0, 0), card(25, 38, 43), card(17, 26, 42), card(69, 123, 123)]);
      List<int> at(double t) => index.at(t).map((x) => x.id).toList();
      expect(at(0.5), [1]);
      expect(at(1.5), isEmpty);
      expect(at(40), [17, 25]);
      expect(at(42.8), [17, 25]);
      expect(at(43.5), [25]);
      expect(at(44), isEmpty);
      expect(at(122.95), [69]);
      expect(FaceIndex.of(const []).at(3), isEmpty);
    });

    test('names confirmed people, marks suggestions, and treats rejected matches as unknown', () {
      final index = FaceIndex.of([
        card(1, 0, 1, personId: 2, personName: 'scott bessent', status: 'confirmed'),
        card(2, 0, 1, personId: 1, personName: 'trump', status: 'suggested'),
        card(3, 0, 1, personId: 1, personName: 'trump', status: 'rejected'),
      ]);
      expect(index.tracks.map((t) => (t.name, t.suggested)), [
        ('scott bessent', false),
        ('trump', true),
        (null, false),
      ]);
    });
  });

  // tests/unit/face.test.ts ("people in a clip").
  group('people in a clip', () {
    AssetFace face(int id, int? personId, double start, {String status = 'confirmed'}) => card(
      id,
      start,
      start + 1,
      personId: personId,
      personName: personId == 1 ? 'Maya' : null,
      status: status,
      quality: id.toDouble(),
    );

    test('groups faces by person, named first, and keeps unnamed faces apart', () {
      final (:rows, :loose) = groupFaces([
        face(1, 2, 0),
        face(2, 1, 1),
        face(3, 2, 3),
        face(4, null, 2),
        face(5, 1, 4, status: 'rejected'),
      ]);
      expect(rows.map((r) => (r.personId, r.name, r.faces.length, r.best.id)), [
        (1, 'Maya', 1, 2),
        (2, null, 2, 3),
      ]);
      expect(loose.map((f) => f.id), [4]);
    });

    test('orders unnamed people by time on screen, ties as first seen', () {
      final (:rows, loose: _) = groupFaces([
        card(1, 0, 1, personId: 7),
        card(2, 0, 5, personId: 8),
        card(3, 10, 11, personId: 9),
      ]);
      expect(rows.map((r) => r.personId), [8, 7, 9]);
    });
  });

  group('AssetPeoplePanel', () {
    late ValueNotifier<double> time;
    late _Server server;
    final seeks = <double>[];

    final faces = [
      card(11, 2, 4, personId: 1, personName: 'Maya', status: 'confirmed', quality: 5),
      card(12, 8, 9, personId: 1, personName: 'Maya', status: 'confirmed', quality: 9),
      card(13, 20, 22, personId: 2, status: 'suggested'),
      card(14, 30, 31),
      card(15, 40, 41),
    ];

    Future<void> pump(
      WidgetTester tester, {
      List<AssetFace>? list,
      List<AssetJob> jobs = const [],
      bool canEdit = true,
      ({int id, int n})? focus,
      bool settle = true,
    }) async {
      tester.view.physicalSize = const Size(900, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            cloudClientProvider.overrideWithValue(server),
            faceAvailableProvider.overrideWith((ref) async => true),
            fileFacesProvider(5).overrideWith((ref) async => list ?? faces),
            faceJobsOfAssetProvider(1).overrideWith((ref) async => jobs),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 420,
                height: 700,
                child: AssetPeoplePanel(
                  asset: const CloudAsset(id: 1, name: 'news.mp4', kind: CloudMediaKind.video, raw: {'id_file': 5}),
                  fps: 25,
                  duration: 60,
                  time: time,
                  onSeek: seeks.add,
                  canEdit: canEdit,
                  focus: focus,
                ),
              ),
            ),
          ),
        ),
      );
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        // A spinner turns for as long as an analysis runs.
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }
    }

    setUp(() {
      time = ValueNotifier(0);
      server = _Server();
      seeks.clear();
    });

    testWidgets('lists people named first, with their appearances, and the faces to name', (tester) async {
      await pump(tester);
      expect(find.text('2 people'), findsOneWidget);
      expect(find.text('· some to name'), findsOneWidget);
      expect(find.text('Maya'), findsOneWidget);
      expect(find.text('2 appearances · 3 s'), findsOneWidget);
      expect(find.text('Unknown person'), findsOneWidget);
      expect(find.text('Not identified yet'), findsOneWidget);
      expect(find.text('2 faces'), findsOneWidget);
      // Named people come before unknown ones.
      expect(tester.getTopLeft(find.text('Maya')).dy, lessThan(tester.getTopLeft(find.text('Unknown person')).dy));

      // The next appearance of Maya after 0 s is at 2 s; after 2 s, at 8 s.
      await tester.tap(find.byTooltip('Next appearance').first);
      expect(seeks.last, 2);
      time.value = 2;
      await tester.tap(find.byTooltip('Next appearance').first);
      expect(seeks.last, 8);
    });

    testWidgets('picks faces nobody named and names them', (tester) async {
      await pump(tester);
      expect(find.byKey(const ValueKey('who-is-this-bar')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('face-14')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('who-is-this-bar')), findsOneWidget);
      expect(find.text('1 face selected'), findsOneWidget);

      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('2 faces selected'), findsOneWidget);

      final input = find.descendant(
        of: find.byKey(const ValueKey('who-is-this-bar')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(input, 'Leila');
      await tester.pumpAndSettle();
      expect(find.text('New person “Leila”'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      // The first suggestion (Maya, from the search) was active: the faces go to her card.
      final assign = server.calls.firstWhere((c) => c.$2 == 'Face/faces/assign');
      expect(assign.$3, {
        'faceIds': [14, 15],
        'personId': 1,
      });
      expect(find.text('Named Maya'), findsOneWidget);
      expect(find.byKey(const ValueKey('who-is-this-bar')), findsNothing);
    });

    testWidgets('a face picked on the timeline is picked here, ready to name', (tester) async {
      await pump(tester, focus: (id: 15, n: 1));
      expect(find.text('1 face selected'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('offers to find people in a clip not analysed yet', (tester) async {
      await pump(tester, list: const []);
      expect(find.text('Find who is in this clip'), findsOneWidget);
      await tester.tap(find.text('Find people'));
      await tester.pumpAndSettle();
      expect(server.calls.any((c) => c.$1 == 'POST' && c.$2 == 'Face/jobs'), isTrue);
      expect(find.text('Finding faces'), findsOneWidget);
    });

    testWidgets('shows the progress of an analysis', (tester) async {
      await pump(
        tester,
        list: const [],
        jobs: const [AssetJob(id: 9, state: AssetJobState.active, progress: 40)],
        settle: false,
      );
      expect(find.text('Finding faces… 40%'), findsOneWidget);
      expect(find.text('Find who is in this clip'), findsNothing);
    });

    testWidgets('says why an analysis failed, with Retry', (tester) async {
      await pump(
        tester,
        list: const [],
        jobs: const [AssetJob(id: 9, state: AssetJobState.failed, progress: 0, result: 'L*FailedL*: no decoder')],
      );
      expect(find.text('Finding faces did not finish.'), findsOneWidget);
      expect(find.text('no decoder'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(server.calls.any((c) => c.$2 == 'Face/jobs/9/retry'), isTrue);
    });

    testWidgets('a clip analysed without faces says so', (tester) async {
      await pump(tester, list: const [], jobs: const [AssetJob(id: 9, state: AssetJobState.completed, progress: 100)]);
      expect(find.text('No faces found in this clip'), findsOneWidget);
    });
  });

  group('FaceBoxesOverlay', () {
    testWidgets('frames the faces on screen and names them; a tag picks the face', (tester) async {
      final picked = <int>[];
      final index = FaceIndex.of([
        card(1, 0, 2, personId: 3, personName: 'Maya', status: 'confirmed'),
        card(2, 0, 2, personId: 4, personName: 'Sam', status: 'suggested', box: const VisionBox(0.1, 0.02, 0.2, 0.2)),
        card(3, 0, 2, box: const VisionBox(0.6, 0.5, 0.2, 0.2)),
        card(4, 10, 12),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SizedBox(
            width: 800,
            height: 450,
            child: FaceBoxesOverlay(
              index: index,
              time: 1,
              picture: const Rect.fromLTWH(0, 0, 800, 450),
              onPick: picked.add,
            ),
          ),
        ),
      );
      expect(find.text('Maya'), findsOneWidget);
      expect(find.text('Unknown'), findsOneWidget);
      expect(find.byKey(const ValueKey('face-box-4')), findsNothing);
      // A face at the top of the picture has its tag below it.
      expect(tester.getTopLeft(find.text('Sam')).dy, greaterThan(0.22 * 450));
      expect(tester.widget<Text>(find.text('Sam')).style?.fontStyle, FontStyle.italic);
      await tester.tap(find.text('Maya'));
      expect(picked, [1]);
    });
  });
}
