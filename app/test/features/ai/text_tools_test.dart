import 'package:easy_mam/features/ai/text_tools.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';
import 'ai_test_app.dart';

const _german = [
  'Der Bürgermeister hat heute den neuen Haushalt für die Stadt vorgestellt.',
  'Die Opposition kritisierte die höheren Steuern für kleine Unternehmen.',
  'Nach einer langen Debatte wurde der Haushalt knapp angenommen.',
];

Widget _tools(List<String> lines) => TextTools(
  lines: lines,
  summaryContext: 'The transcript of a clip.',
  minChars: 100,
  builder: (context, tools) => Column(
    children: [
      TextToolButtons(tools: tools),
      TextToolNotes(tools: tools),
      for (final l in lines) Text(tools.show(l)),
    ],
  ),
);

void main() {
  testWidgets('translates text in another language line by line, and back', (tester) async {
    final ai = FakeLocalAi()..detect = (_) => 'de';
    await pumpAi(
      tester,
      _tools(_german),
      ai: ai,
      prefs: {
        'ai.language': {'target': 'en', 'recent': <String>[]},
      },
    );
    expect(find.byKey(const ValueKey('text-translate')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('text-translate')));
    await tester.pumpAndSettle();
    for (final l in _german) {
      expect(find.text('[en] $l'), findsOneWidget);
    }
    expect(find.text('Translated into English'), findsOneWidget);
    expect(ai.translations.map((t) => t.$2).toSet(), {'de'});

    await tester.tap(find.text('Show original'));
    await tester.pumpAndSettle();
    expect(find.text(_german.first), findsOneWidget);
    expect(find.byKey(const ValueKey('text-translated')), findsNothing);
  });

  testWidgets('offers no translation for text in the reader\'s language', (tester) async {
    await pumpAi(
      tester,
      _tools(clipLines),
      ai: FakeLocalAi(),
      prefs: {
        'ai.language': {'target': 'en'},
      },
    );
    expect(find.byKey(const ValueKey('text-translate')), findsNothing);
    expect(find.byKey(const ValueKey('text-summarize')), findsOneWidget);
  });

  testWidgets('summarizes on request in the reader\'s language, and hides it again', (tester) async {
    final ai = FakeLocalAi();
    await pumpAi(
      tester,
      _tools(clipLines),
      ai: ai,
      prefs: {
        'ai.language': {'target': 'tr'},
      },
    );
    await tester.tap(find.byKey(const ValueKey('text-summarize')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('text-summary')), findsOneWidget);
    expect(find.textContaining('A short summary.'), findsOneWidget);
    expect(ai.summaries.single.outputLanguage, 'tr');
    expect(ai.summaries.single.context, 'The transcript of a clip.');
    expect(ai.summaries.single.type, SummaryType.tldr);
    await tester.tap(find.byTooltip('Hide the summary').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('text-summary')), findsNothing);
    // A second look comes from the cache.
    await tester.tap(find.byKey(const ValueKey('text-summarize')));
    await tester.pumpAndSettle();
    expect(ai.summaries, hasLength(1));
    expect(find.textContaining('A short summary.'), findsOneWidget);
  });

  testWidgets('shows neither tool when the models are not set up', (tester) async {
    await pumpAi(tester, _tools(_german), ai: notSetUp());
    expect(find.byKey(const ValueKey('text-translate')), findsNothing);
    expect(find.byKey(const ValueKey('text-summarize')), findsNothing);
  });

  testWidgets('shows neither tool when on-device AI is off', (tester) async {
    await pumpAi(tester, _tools(_german), ai: FakeLocalAi()..detect = (_) => 'de', on: false);
    expect(find.byKey(const ValueKey('text-translate')), findsNothing);
    expect(find.byKey(const ValueKey('text-summarize')), findsNothing);
  });
}
