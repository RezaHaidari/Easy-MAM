import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'ask_state.dart';
import 'logic/topics.dart';

/// The two views of the Find page (the web's `AskMode`).
enum FindMode { find, work }

/// The Find page ("/" or /ask): the top bar shows the Find | Work tabs there instead of the
/// search box (the web's `isFindPath`).
bool isFindPath(String path) => path == '/' || path.startsWith('/ask');

/// Find or Work (the web's `useFindMode`): the open topic's own tab, else `?mode=work`.
FindMode findModeOf(Uri uri, [AskTopicsState? topics]) {
  final topic = topics?.byId(uri.queryParameters['topic']);
  if (topic != null) return topic.mode == AskMode.work ? FindMode.work : FindMode.find;
  return uri.queryParameters['mode'] == 'work' ? FindMode.work : FindMode.find;
}

/// Switches the Find page to [mode]. An open topic keeps its results and changes its own tab
/// (so "tag these" still works); an empty page just changes the address.
void setFindMode(BuildContext context, WidgetRef ref, FindMode mode) {
  final uri = GoRouterState.of(context).uri;
  final topicId = uri.queryParameters['topic'];
  final store = ref.read(askTopicsProvider.notifier);
  if (topicId != null && ref.read(askTopicsProvider).byId(topicId) != null) {
    return store.setMode(topicId, mode == FindMode.work ? AskMode.work : AskMode.find);
  }
  context.replace(mode == FindMode.work ? '/ask?mode=work' : '/ask');
}

/// Find | Work: the two views of the Find page, in the top bar where the search box is on other
/// pages (`components/ask/find-tabs.tsx`): a 36 px capsule track, the chosen tab raised; 32 px in
/// the phone's row ([compact]).
class FindTabs extends ConsumerWidget {
  const FindTabs({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final mode = findModeOf(GoRouterState.of(context).uri, ref.watch(askTopicsProvider));
    Widget tab(FindMode value, String label, String hint) {
      final on = mode == value;
      return Tooltip(
        message: hint,
        child: Semantics(
          selected: on,
          button: true,
          child: GestureDetector(
            onTap: () => setFindMode(context, ref, value),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: AnimatedContainer(
                duration: MamMotion.of(context, MamMotion.fast),
                height: double.infinity,
                constraints: const BoxConstraints(minWidth: 84),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? c.surface1 : Colors.transparent,
                  borderRadius: BorderRadius.circular(MamRadius.capsule),
                  border: on ? Border.all(color: c.line) : null,
                  boxShadow: on
                      ? const [BoxShadow(color: Color(0x2E000000), offset: Offset(0, 1), blurRadius: 3)]
                      : null,
                ),
                child: Text(
                  label,
                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: on ? c.fg : c.fgMuted),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: l10n.findOrWork,
      container: true,
      child: Container(
        height: compact ? 32 : 36,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(MamRadius.capsule)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            tab(FindMode.find, l10n.findTab, l10n.findTabHint),
            tab(FindMode.work, l10n.workTab, l10n.workTabHint),
          ],
        ),
      ),
    );
  }
}
