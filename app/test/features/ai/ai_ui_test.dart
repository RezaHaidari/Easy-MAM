import 'package:easy_mam/features/ai/ai_hooks.dart';
import 'package:easy_mam/features/ai/ai_run.dart';
import 'package:easy_mam/features/ai/ai_ui.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:easy_mam/shared/ui/lucide_icons.dart';
import 'package:easy_mam/shared/ui/mam_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';
import 'ai_test_app.dart';

/// Runs [onTap] with a context and ref when the button is pressed.
class _Probe extends ConsumerWidget {
  const _Probe(this.onTap);
  final void Function(BuildContext context, WidgetRef ref) onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      TextButton(onPressed: () => onTap(context, ref), child: const Text('go'));
}

void main() {
  testWidgets('aiError: not set up points to Settings, unavailable names it, cancelled is silent', (tester) async {
    Object error = const NotDownloaded();
    await pumpAi(tester, _Probe((context, _) => aiError(context, error, 'Could not translate')), ai: FakeLocalAi());
    await tester.tap(find.text('go'));
    await tester.pump();
    expect(find.textContaining('not set up on this device'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    ScaffoldMessenger.of(tester.element(find.text('go'))).clearSnackBars();
    error = const AiUnavailable(AiKind.translator);
    await tester.tap(find.text('go'));
    await tester.pump();
    expect(find.text('Translation is not available on this device.'), findsOneWidget);

    ScaffoldMessenger.of(tester.element(find.text('go'))).clearSnackBars();
    await tester.pumpAndSettle();
    error = const LocalAiException('cancelled', 'cancelled');
    await tester.tap(find.text('go'));
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('AiMark explains itself', (tester) async {
    await pumpAi(tester, const AiMark(), ai: FakeLocalAi());
    expect(find.byIcon(LucideIcons.sparkles), findsOneWidget);
    expect(find.byTooltip('Made on this device by on-device AI. Check it before you use it.'), findsOneWidget);
  });

  testWidgets('languageEntries: the device\'s, recent picks, then the rest by name', (tester) async {
    List<MamMenuEntry>? entries;
    final own = browserLanguage();
    await pumpAi(
      tester,
      _Probe((context, ref) => entries = languageEntries(context, ref, 'ko', (_) {})),
      ai: FakeLocalAi(),
      prefs: {
        'ai.language': {
          'target': 'ko',
          'recent': ['ko', 'fa'],
        },
      },
    );
    await tester.tap(find.text('go'));
    final items = entries!.whereType<MamMenuItem>().toList();
    expect(items.first.label, '${languageName(own)} (this device)');
    final top = entries!.takeWhile((e) => e is MamMenuItem).cast<MamMenuItem>().map((e) => e.label).toList();
    expect(top, containsAll(['Korean', 'Persian']));
    expect(items.firstWhere((i) => i.label == 'Korean').icon, LucideIcons.check);
    final rest = entries!.skipWhile((e) => e is MamMenuItem).whereType<MamMenuItem>().map((e) => e.label).toList();
    expect(rest, [...rest]..sort());
  });

  testWidgets('the reader\'s language is remembered with the recent picks', (tester) async {
    final prefs = <String, Object?>{};
    late WidgetRef r;
    await pumpAi(tester, _Probe((_, ref) => r = ref), ai: FakeLocalAi(), prefs: prefs);
    await tester.tap(find.text('go'));
    r.read(aiLanguageProvider.notifier).set('fr-FR');
    r.read(aiLanguageProvider.notifier).set('de');
    expect(r.read(targetLanguageProvider), 'de');
    expect((prefs['ai.language']! as Map)['recent'], ['de', 'fr']);
  });
}
