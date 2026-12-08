import 'dart:async';
import 'dart:io';

import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/bulk/batch_edit.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_results.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/metadata_copy.dart';
import 'package:easy_mam/features/cloud/widgets/cloud_details_panels.dart';
import 'package:easy_mam/features/manage/manage_page.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:easy_mam/shared/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';

/// The web's tests/e2e/metadata-scope.spec.ts (and the paste part of library-menus.spec.ts):
/// metadata groups per media type, the Paste metadata dialog and batch edit of several fields.
/// The fake server gets "Crew [Video, Audio]" (Director, Camera) and "Document info
/// [Document]" (Author, Pages) besides its "Story" (Reporter).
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
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  // Relation ids are the fake's places in its relations, from 1: Reporter 1, Director 2,
  // Camera 3, Author 4, Pages 5.
  const reporter = 1, director = 2, author = 4;
  const video = 101, photo = 102, doc = 900, doc2 = 901;

  void seed(FakeCloud cloud) {
    cloud.metaFields.addAll([
      {'id_metadata': 71, 'name': 'Director', 'metatype': 4},
      {'id_metadata': 72, 'name': 'Camera', 'metatype': 4},
      {'id_metadata': 81, 'name': 'Author', 'metatype': 4},
      {'id_metadata': 82, 'name': 'Pages', 'metatype': 1},
    ]);
    cloud.metaGroups.addAll([
      {'id_metadata_group': 3, 'name': 'Crew [Video, Audio]'},
      {'id_metadata_group': 4, 'name': 'Document info [Document]'},
    ]);
    cloud.metaRelations.addAll([(3, 71), (3, 72), (4, 81), (4, 82)]);
    cloud.assets.addAll([
      {'id_asset': doc, 'name': 'brief.pdf', 'type': 'Document', 'id_parent_bin': 10, 'security_status': 'Completed'},
      {'id_asset': doc2, 'name': 'notes.docx', 'type': 'Document', 'id_parent_bin': 10, 'security_status': 'Completed'},
    ]);
  }

  CloudAsset asset(int id) => CloudAsset.fromJson(cloud.assets.firstWhere((a) => a['id_asset'] == id));

  /// A signed-in window showing [body] (with the providers and toasts of the app).
  Future<ProviderContainer> pump(WidgetTester tester, Widget Function(BuildContext context, WidgetRef ref) body) async {
    MamLayout.phone = false;
    addTearDown(() => MamLayout.phone = !isDesktopPlatform);
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(
      () => tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1)); // requests in flight end
        await cloud.close();
      }),
    );
    seed(cloud);
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await tester.pumpWidget(
      ProviderScope(
        overrides: h.overrides(),
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: Consumer(builder: (context, ref, _) => body(context, ref))),
        ),
      ),
    );
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.runAsync(() => c.read(cloudAccountProvider.notifier).signIn());
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    expect(c.read(cloudAccountProvider).signedIn, isTrue);
    return c;
  }

  testWidgets(
    'manage: a group\'s Used for saves the media types in its name',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await pump(tester, (_, _) => const ManagePage(initial: ManageSection.metadata));
      await tester.tap(find.text('Groups').last);
      await wait(tester, () => find.text('Crew').evaluate().isNotEmpty);
      // The list shows the name without its tag, and the types apart.
      expect(find.text('Crew [Video, Audio]'), findsNothing);
      expect(find.text('Used for'), findsOneWidget);
      expect(find.text('Documents'), findsOneWidget); // Document info's pill
      await tester.tap(find.text('Crew'));
      await frames(tester);
      expect(find.bySemanticsLabel('Video'), findsWidgets);
      expect(tester.getSemantics(find.bySemanticsLabel('Photos')), isSemantics(label: 'Photos', isChecked: false));
      expect(
        find.text('Only videos, audio files show this group. Other assets keep any values they already have, folded away at the bottom.'),
        findsOneWidget,
      );

      // Add Photos: saved as "Crew [Video, Photo, Audio]".
      await tester.tap(find.bySemanticsLabel('Photos'));
      await wait(tester, () => cloud.metaGroups.any((g) => g['name'] == 'Crew [Video, Photo, Audio]'));
      final crew = cloud.metaGroups.singleWhere((g) => g['id_metadata_group'] == 3);
      expect(crew['name'], 'Crew [Video, Photo, Audio]');
      expect(crew['media_types'], ['video', 'image', 'audio']);
      await wait(tester, () => find.text('Crew is used for Video · Photos · Audio').evaluate().isNotEmpty);
      expect(find.text('Crew is used for Video · Photos · Audio'), findsOneWidget);

      // All media types: the tag goes.
      await tester.tap(find.bySemanticsLabel('All media types'));
      await wait(tester, () => cloud.metaGroups.any((g) => g['name'] == 'Crew'));
      expect(cloud.metaGroups.singleWhere((g) => g['id_metadata_group'] == 3)['media_types'], isNull);
      await tester.pump(const Duration(seconds: 10)); // the toasts go
    },
  );

  testWidgets(
    'a photo and a document only show the groups made for them; values elsewhere fold away',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      final shown = ValueNotifier(video);
      await pump(
        tester,
        (_, _) => ValueListenableBuilder(
          valueListenable: shown,
          builder: (_, id, _) => MetadataPanel(key: ValueKey(id), assetId: id, asset: asset(id)),
        ),
      );
      cloud.bulk.values[doc] = {director: 'Old value'};

      // A video: Story and Crew; no Document info.
      await wait(tester, () => find.text('Crew').evaluate().isNotEmpty);
      expect(find.text('Story'), findsOneWidget);
      expect(find.text('Document info'), findsNothing);
      expect(find.text('Copy metadata'), findsOneWidget);

      // A photo: Story only.
      shown.value = photo;
      await tester.pump();
      await wait(tester, () => find.text('Story').evaluate().isNotEmpty);
      expect(find.text('Groups for photos'), findsOneWidget);
      expect(find.text('Crew'), findsNothing);
      expect(find.text('Director'), findsNothing);
      expect(find.text('Document info'), findsNothing);

      // A document with a Director already keeps it, folded away at the bottom.
      shown.value = doc;
      await wait(tester, () => find.text('Document info').evaluate().isNotEmpty);
      expect(find.text('Not usually used for documents (1)'), findsOneWidget);
      expect(find.text('Director'), findsNothing);
      await tester.tap(find.text('Not usually used for documents (1)'));
      await frames(tester);
      expect(find.text('Director'), findsOneWidget);
      expect(find.text('These groups are for other media types, but this asset has values in them.'), findsOneWidget);

      // Without a value it is not there at all.
      shown.value = doc2;
      await tester.pump();
      await wait(tester, () => find.text('Document info').evaluate().isNotEmpty);
      expect(find.textContaining('Not usually used for'), findsNothing);
      expect(find.text('Crew'), findsNothing);
    },
  );

  testWidgets(
    'paste metadata: pick fields, see which assets a group skips, only fill empty fields, Undo',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      late BuildContext launcher;
      late WidgetRef launcherRef;
      await pump(tester, (context, ref) {
        launcher = context;
        launcherRef = ref;
        return const SizedBox.expand();
      });
      // Copy from a video with a Director and a Reporter.
      cloud.bulk.values[video] = {reporter: 'Sam', director: 'Ana'};
      await tester.runAsync(() => copyMetadataOf(ScaffoldMessenger.of(launcher), launcherRef, asset(video)));
      await frames(tester);
      final c = ProviderScope.containerOf(launcher);
      expect(c.read(copiedMetadataProvider)!.fieldCount, 2);
      expect(find.text('Metadata of “clip1.mp4” copied'), findsOneWidget);
      // The menu entry says what it holds.
      final entry = pasteMetadataEntry(c.read(copiedMetadataProvider), () {}, count: 2) as MamMenuItem;
      expect(entry.title, '2 fields from “clip1.mp4”');
      await tester.pump(const Duration(seconds: 10)); // the toast goes

      // Onto a document whose Reporter is set: Crew is for video and audio, so it is greyed out.
      cloud.bulk.values[doc] = {reporter: 'Keep me'};
      unawaited(CloudResultActions(launcher, launcherRef).pasteMetadata([asset(doc)]));
      await frames(tester);
      expect(find.text('Paste metadata'), findsOneWidget);
      expect(find.text('Onto “brief.pdf”'), findsOneWidget);
      expect(find.text('Not used for these assets'), findsOneWidget);
      final directorBox = find.ancestor(of: find.text('Director'), matching: find.byType(MamCheckbox));
      expect(tester.widget<MamCheckbox>(directorBox).onChanged, isNull);
      expect(tester.widget<MamCheckbox>(directorBox).value, isFalse);
      expect(find.text('Sam'), findsOneWidget); // the copied value, shown
      expect(find.widgetWithText(MamButton, 'Paste 1 field'), findsOneWidget);

      // Only fill empty fields: the document's Reporter is kept, and nothing else applies.
      await tester.tap(find.text('Only fill empty fields'));
      await tester.pump();
      expect(find.text('Fields that already have a value are kept. You can undo the paste afterwards.'), findsOneWidget);
      await tester.tap(find.widgetWithText(MamButton, 'Paste 1 field'));
      await wait(tester, () => find.textContaining('1 skipped').evaluate().isNotEmpty);
      expect(find.textContaining('its fields already have values'), findsOneWidget);
      expect(cloud.bulk.values[doc], {reporter: 'Keep me'});
      // The toast goes (a progress toast waits behind one still on screen).
      ScaffoldMessenger.of(launcher)
        ..clearSnackBars()
        ..removeCurrentSnackBar();
      await frames(tester);

      // Onto a video and a document, replacing: the document skips Crew; Undo puts both back.
      cloud.bulk.values[103] = {reporter: 'Kim'};
      unawaited(CloudResultActions(launcher, launcherRef).pasteMetadata([asset(103), asset(doc)]));
      await frames(tester);
      expect(find.text('Onto 2 assets'), findsOneWidget);
      expect(find.text('(1 videos, 1 documents)'), findsOneWidget);
      expect(find.text('1 of 2 assets · skips documents'), findsOneWidget);
      // Untick Reporter: only the Director goes.
      await tester.tap(find.text('Reporter'));
      await tester.pump();
      expect(find.text('Fields you don\'t tick are kept as they are. You can undo the paste afterwards.'), findsOneWidget);
      await tester.tap(find.widgetWithText(MamButton, 'Paste 1 field onto 2 assets'));
      await wait(tester, () => find.textContaining('Pasted metadata onto 1 assets').evaluate().isNotEmpty);
      expect(find.textContaining('“Crew” is not used for documents'), findsOneWidget);
      expect(cloud.bulk.values[103], {reporter: 'Kim', director: 'Ana', 3: null});
      expect(cloud.bulk.values[doc], {reporter: 'Keep me'});
      await frames(tester);
      await tester.tap(find.text('Undo'));
      await frames(tester);
      await wait(tester, () => find.text('Undone').evaluate().isNotEmpty);
      expect(find.text('Undone'), findsOneWidget);
      expect(cloud.bulk.values[103]?[director], isNull);
      expect(cloud.bulk.values[103]?[reporter], 'Kim');
      await tester.pump(const Duration(seconds: 30));
    },
  );

  testWidgets(
    'batch edit: several fields at once; documents skip the video-only group',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await pump(
        tester,
        (context, ref) => Center(
          child: TextButton(
            onPressed: () => unawaited(showBatchEdit(context, ref, [asset(doc), asset(doc2)])),
            child: const Text('Open'),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await frames(tester);
      await tester.tap(find.text('Metadata'));
      await wait(tester, () => find.text('Choose a field').evaluate().isNotEmpty);
      await tester.tap(find.text('Choose a field'));
      await frames(tester);
      await tester.tap(find.text('Crew · Director (Video · Audio)').last);
      await frames(tester);
      expect(find.text('“Crew” is not used for documents: none of these assets gets it.'), findsOneWidget);
      final update = find.widgetWithText(MamButton, 'Update 2 assets');
      expect(tester.widget<MamButton>(update).onPressed, isNull);

      // A second field that does apply.
      await tester.tap(find.text('Add another field'));
      await frames(tester);
      await tester.tap(find.text('Choose a field'));
      await frames(tester);
      await tester.tap(find.text('Document info · Author (Documents)').last);
      await frames(tester);
      final authorBox = find.descendant(of: find.bySemanticsLabel('Author'), matching: find.byType(EditableText));
      await tester.enterText(authorBox.first, 'Lee');
      final directorText = find.descendant(of: find.bySemanticsLabel('Director'), matching: find.byType(EditableText));
      await tester.enterText(directorText.first, 'Nobody');
      await tester.pump();
      expect(
        find.text('Changes 2 fields on 2 assets. Fields you don\'t list stay as they are.'),
        findsOneWidget,
      );
      expect(tester.widget<MamButton>(update).onPressed, isNotNull);
      await tester.tap(update);
      await wait(tester, () => find.textContaining('Set 2 fields on 2 assets').evaluate().isNotEmpty);
      expect(cloud.bulk.values[doc], {author: 'Lee', 5: null});
      expect(cloud.bulk.values[doc2], {author: 'Lee', 5: null});
      await tester.pump(const Duration(seconds: 30));
    },
  );
}
