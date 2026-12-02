import 'dart:convert';

import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/ai/ai_run.dart';
import 'package:easy_mam/features/ai/tag_suggestions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';
import 'ai_test_app.dart';

void main() {
  String chipText(Element e) =>
      (find.descendant(of: find.byWidget(e.widget), matching: find.byType(Text)).evaluate().first.widget as Text)
          .data!;

  testWidgets('suggests the clip\'s own terms at once, without what is already tagged', (tester) async {
    final ai = FakeLocalAi();
    await pumpAi(tester, const TagSuggestions(asset: clip), ai: ai, tags: const [CloudTag(id: 1, value: 'galatasaray')]);
    await tester.tap(find.byKey(const ValueKey('tags-suggest')));
    await tester.pumpAndSettle();
    expect(find.text('Suggested'), findsOneWidget);
    final chips = find.byKey(const ValueKey('tag-suggestion')).evaluate().map(chipText).toList();
    expect(chips, isNotEmpty);
    expect(chips.map((c) => c.toLowerCase()), isNot(contains('galatasaray')));
    expect(chips.any((c) => c.contains('Elif Demir') || c.contains('budget') || c.contains('Ankara')), isTrue);
    expect(ai.prompts, isEmpty);
    expect(find.byKey(const ValueKey('tags-add-all')), findsOneWidget);
  });

  testWidgets('More asks the language model and keeps only tags the clip says', (tester) async {
    final ai = FakeLocalAi()
      ..reply = (_) => jsonEncode({
        'tags': ['Derby', 'Moon landing', 'public transport'],
      });
    await pumpAi(tester, const TagSuggestions(asset: clip), ai: ai);
    await tester.tap(find.byKey(const ValueKey('tags-suggest')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tags-ai')));
    await tester.pumpAndSettle();
    expect(ai.prompts.single.system, tagsSystem);
    final chips = find.byKey(const ValueKey('tag-suggestion')).evaluate().map(chipText).toList();
    expect(chips.map((c) => c.toLowerCase()), containsAll(['derby', 'public transport']));
    expect(chips, isNot(contains('Moon landing')));
    expect(find.byKey(const ValueKey('tags-ai')), findsNothing);
  });

  testWidgets('without the model there is no More, and closing hides the list', (tester) async {
    await pumpAi(tester, const TagSuggestions(asset: clip), ai: notSetUp());
    await tester.tap(find.byKey(const ValueKey('tags-suggest')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tags-ai')), findsNothing);
    await tester.tap(find.byTooltip('Close the suggestions'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tags-suggest')), findsOneWidget);
  });

  testWidgets('a clip that says too little gets no suggestions', (tester) async {
    await pumpAi(tester, const TagSuggestions(asset: clip), ai: FakeLocalAi(), transcript: const ['Hello.']);
    expect(find.byKey(const ValueKey('tags-suggest')), findsNothing);
  });
}
