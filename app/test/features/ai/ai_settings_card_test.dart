import 'package:easy_mam/features/ai/ai_settings_card.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';
import 'ai_test_app.dart';

void main() {
  Finder ability(String kind) => find.byKey(ValueKey('ai-ability-$kind'));

  testWidgets('says what is ready and keeps the chosen language', (tester) async {
    final prefs = <String, Object?>{};
    await pumpAi(tester, const AiSettingsCard(), ai: FakeLocalAi(), prefs: prefs);
    expect(find.text('On-device AI'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-privacy')), findsOneWidget);
    for (final kind in ['translator', 'detector', 'summarizer']) {
      expect(find.descendant(of: ability(kind), matching: find.text('Ready')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('set-ai-lang')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('German').last);
    await tester.pumpAndSettle();
    expect((prefs['ai.language']! as Map)['target'], 'de');
    expect(find.text('German'), findsOneWidget);
  });

  testWidgets('models not set up offer a download', (tester) async {
    await pumpAi(tester, const AiSettingsCard(), ai: notSetUp());
    expect(find.byKey(const ValueKey('ai-download-summarizer')), findsOneWidget);
  });

  testWidgets('an unsupported device says so', (tester) async {
    await pumpAi(tester, const AiSettingsCard(), ai: FakeLocalAi(state: LocalAiAvailability.unavailable));
    expect(find.byKey(const ValueKey('ai-unsupported')), findsOneWidget);
    expect(ability('translator'), findsNothing);
  });

  testWidgets('switched off, only the switch shows', (tester) async {
    await pumpAi(tester, const AiSettingsCard(), ai: FakeLocalAi(), on: false);
    expect(find.text('Use on-device AI'), findsOneWidget);
    expect(ability('translator'), findsNothing);
    expect(find.byKey(const ValueKey('ai-unsupported')), findsNothing);
  });
}
