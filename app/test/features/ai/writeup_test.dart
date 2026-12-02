import 'dart:convert';

import 'package:easy_mam/features/ai/clip_source.dart';
import 'package:easy_mam/features/ai/writeup.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';
import 'ai_test_app.dart';

/// Builds [child] with the test clip's [ClipSource].
class _WithSource extends ConsumerWidget {
  const _WithSource(this.child);
  final Widget Function(ClipSource source) child;
  @override
  Widget build(BuildContext context, WidgetRef ref) => child(watchClipSource(ref, clip));
}

void main() {
  group('DescriptionAssist', () {
    testWidgets('drafts from the key lines, then Use takes it', (tester) async {
      String? used;
      await pumpAi(
        tester,
        _WithSource((s) => DescriptionAssist(source: s, current: '', onUse: (t) => used = t)),
        ai: notSetUp(),
      );
      expect(find.text('Suggest a description'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('describe-suggest')));
      await tester.pumpAndSettle();
      expect(find.text("The clip's key lines, in its own words."), findsOneWidget);
      expect(find.byKey(const ValueKey('describe-rewrite')), findsNothing);
      expect(find.text('Add to it'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('describe-use')));
      await tester.pumpAndSettle();
      expect(used, isNotEmpty);
      expect(clipLines.any((l) => used!.contains(l.substring(0, 20))), isTrue);
      expect(find.byKey(const ValueKey('describe-suggestion')), findsNothing);
    });

    testWidgets('rewrites as prose with the model, and adds to the current text', (tester) async {
      String? used;
      final ai = FakeLocalAi()..summary = (_) => 'The council approved the budget.';
      await pumpAi(
        tester,
        _WithSource((s) => DescriptionAssist(source: s, current: 'Old text', onUse: (t) => used = t, auto: true)),
        ai: ai,
      );
      expect(find.text('Replace'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('describe-rewrite')));
      await tester.pumpAndSettle();
      expect(ai.summaries.single.type, SummaryType.teaser);
      expect(find.text('The council approved the budget.'), findsOneWidget);
      expect(find.text('Written by on-device AI from what the clip says. Check it before saving.'), findsOneWidget);
      await tester.tap(find.text('Add to it'));
      await tester.pumpAndSettle();
      expect(used, 'Old text\n\nThe council approved the budget.');
    });
  });

  group('TitleAssist', () {
    testWidgets('offers key terms at once and better ones from the model', (tester) async {
      String? picked;
      final ai = FakeLocalAi()
        ..reply = (_) => jsonEncode({
          'titles': ['Council approves the Ankara budget'],
        });
      await pumpAi(tester, _WithSource((s) => TitleAssist(source: s, onPick: (t) => picked = t)), ai: ai);
      await tester.tap(find.byKey(const ValueKey('title-suggest')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('title-suggestions')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('title-ai')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Council approves the Ankara budget'));
      expect(picked, 'Council approves the Ankara budget');
      expect(find.byKey(const ValueKey('title-ai')), findsNothing);
    });

    testWidgets('has no model button when the model is not set up', (tester) async {
      await pumpAi(tester, _WithSource((s) => TitleAssist(source: s, onPick: (_) {})), ai: notSetUp());
      await tester.tap(find.byKey(const ValueKey('title-suggest')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('title-ai')), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('title-suggest')), findsOneWidget);
    });
  });
}
