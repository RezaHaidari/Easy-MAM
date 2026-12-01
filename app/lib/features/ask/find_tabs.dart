import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';

/// The two views of the Find page (the web's `AskMode`).
enum FindMode { find, work }

/// The Find page ("/" or /ask): the top bar shows the Find | Work tabs there instead of the
/// search box (the web's `isFindPath`).
bool isFindPath(String path) => path == '/' || path.startsWith('/ask');

/// Find or Work from the address (`?mode=work`), as the web's `useFindMode` reads it when no
/// topic is open.
FindMode findModeOf(Uri uri) => uri.queryParameters['mode'] == 'work' ? FindMode.work : FindMode.find;

/// Switches the Find page to [mode] (the address only; an open topic keeps its own mode).
void setFindMode(BuildContext context, FindMode mode) =>
    context.replace(mode == FindMode.work ? '/ask?mode=work' : '/ask');

/// Find | Work: the two views of the Find page, in the top bar where the search box is on other
/// pages (`components/ask/find-tabs.tsx`): a 36 px capsule track, the chosen tab raised.
class FindTabs extends StatelessWidget {
  const FindTabs({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final mode = findModeOf(GoRouterState.of(context).uri);
    Widget tab(FindMode value, String label, String hint) {
      final on = mode == value;
      return Tooltip(
        message: hint,
        child: Semantics(
          selected: on,
          button: true,
          child: GestureDetector(
            onTap: () => setFindMode(context, value),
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
                  boxShadow: on ? const [BoxShadow(color: Color(0x2E000000), offset: Offset(0, 1), blurRadius: 3)] : null,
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
        height: 36,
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
