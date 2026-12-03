import 'package:easy_mam/features/ai/about_clip.dart';
import 'package:easy_mam/features/ai/ai_ui.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';
import 'ai_test_app.dart';

void main() {
  testWidgets('shows two playable key lines, and writes a summary on request', (tester) async {
    final ai = FakeLocalAi();
    double? played;
    await pumpAi(tester, AboutClip(asset: clip, onPlay: (s) => played = s), ai: ai);
    expect(find.text('About this clip'), findsOneWidget);
    final quotes = find.textContaining('“');
    expect(quotes, findsNWidgets(2));
    expect(find.byKey(const ValueKey('about-clip-summary')), findsNothing);

    await tester.tap(find.textContaining(':00:').first);
    expect(played, isNotNull);

    await tester.tap(find.byKey(const ValueKey('about-clip-run')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('about-clip-summary')), findsOneWidget);
    expect(find.textContaining('A short summary.'), findsOneWidget);
    expect(find.byType(AiMark), findsOneWidget);
    expect(ai.summaries.single.type, SummaryType.tldr);
    expect(ai.summaries.single.length, SummaryLength.short);
    expect(ai.summaries.single.context, 'The transcript of a clip in a broadcast archive.');
    expect(find.byKey(const ValueKey('about-clip-run')), findsNothing);
  });

  testWidgets('without the model set up there is no summary button, only the key lines', (tester) async {
    await pumpAi(tester, const AboutClip(asset: clip), ai: notSetUp());
    expect(find.textContaining('“'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('about-clip-run')), findsNothing);
  });

  testWidgets('shows nothing for a clip with little speech', (tester) async {
    await pumpAi(tester, const AboutClip(asset: clip), ai: FakeLocalAi(), transcript: clipLines.take(2).toList());
    expect(find.byKey(const ValueKey('about-clip')), findsNothing);
  });

  testWidgets('a failed summary says so in a toast', (tester) async {
    final ai = FakeLocalAi()..summary = (_) => throw const LocalAiException('internal', 'out of memory');
    await pumpAi(tester, const AboutClip(asset: clip), ai: ai);
    await tester.tap(find.byKey(const ValueKey('about-clip-run')));
    await tester.pumpAndSettle();
    expect(find.text('Could not summarize'), findsOneWidget);
    expect(find.text('out of memory'), findsOneWidget);
  });
}
