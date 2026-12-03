import 'package:easy_mam/data/cloud/cloud_api_ask.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/ai/ai_hooks.dart';
import 'package:easy_mam/features/ai/clip_source.dart';
import 'package:easy_mam/features/ai/logic/cache.dart';
import 'package:easy_mam/features/cloud/cloud_asset_details.dart';
import 'package:easy_mam/features/cloud/cloud_capabilities.dart';
import 'package:easy_mam/features/models/models_controller.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:easy_mam/platform/local_ai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';

/// A clip that says enough for every helper: a budget story, then a football story.
const clipLines = [
  'Good evening, the city council met today to vote on the new budget for Ankara.',
  'Mayor Elif Demir said the budget puts money into schools and public transport.',
  'The opposition argued that the budget raises taxes for small businesses in Ankara.',
  'After a long debate the council approved the budget with a narrow majority.',
  'Elif Demir thanked the council members and promised a review in the spring.',
  'In sport, Galatasaray won the derby against Fenerbahce in Istanbul last night.',
  'The only goal came from a penalty in the second half of the derby.',
  'Galatasaray fans celebrated in the streets of Istanbul until the morning.',
  'The coach of Fenerbahce said the penalty decision was wrong and unfair.',
  'Galatasaray now leads the league by four points before the winter break.',
];

List<AskTranscriptLine> transcriptOf(List<String> lines) => [
  for (final (i, t) in lines.indexed) AskTranscriptLine(id: i + 1, start: i * 5.0, end: i * 5.0 + 4, text: t),
];

const clip = CloudAsset(id: 7, name: 'evening_news.mp4', kind: CloudMediaKind.video);

class _Settings extends SettingsController {
  _Settings(this.on);
  final bool on;
  @override
  AppSettings build() => AppSettings(localAi: on);
}

class _Models extends ModelsController {
  @override
  ModelsState build() => const ModelsState(catalog: [], installed: {});
}

class _Details extends CloudAssetDetailsController {
  _Details(super.assetId, this.tags);
  final List<CloudTag> tags;
  @override
  CloudAssetDetails build() => CloudAssetDetails(
    tags: Loaded(value: tags, loading: false),
    marks: const Loaded(value: [], loading: false),
    metadata: const Loaded(value: [], loading: false),
  );
  @override
  Future<void> loadTags() async {}
}

/// Pumps [child] with on-device AI from [ai] (on unless [on] is false), the clip's
/// transcript [transcript] and its [tags].
Future<void> pumpAi(
  WidgetTester tester,
  Widget child, {
  required FakeLocalAi ai,
  bool on = true,
  List<String> transcript = clipLines,
  List<CloudTag> tags = const [],
  Map<String, Object?>? prefs,
}) async {
  clearAiCache();
  tester.view.physicalSize = const Size(1000, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = prefs ?? <String, Object?>{};
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsProvider.overrideWith(() => _Settings(on)),
        modelsProvider.overrideWith(_Models.new),
        localAiProvider.overrideWithValue(ai),
        aiPrefsProvider.overrideWithValue(AiPrefs(read: (k) => store[k], write: (k, v) => store[k] = v)),
        cloudCapabilitiesProvider.overrideWith((ref) async => null),
        clipTranscriptProvider(clip.id).overrideWith((ref) async => transcriptOf(transcript)),
        cloudAssetDetailsProvider(clip.id).overrideWith(() => _Details(clip.id, tags)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A fake that is on but not set up.
FakeLocalAi notSetUp() => FakeLocalAi(state: LocalAiAvailability.downloadable);
