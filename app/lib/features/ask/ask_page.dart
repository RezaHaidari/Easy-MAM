import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/ui/ui.dart';
import 'find_tabs.dart';

/// Find and Work (`/ask`, `components/ask/ask-page.tsx`): search by describing it, and act on
/// what was found.
// TODO(ws1): topics, the conversation, the composer, working set, details and edit preview.
class AskPage extends StatelessWidget {
  const AskPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final work = findModeOf(GoRouterState.of(context).uri) == FindMode.work;
    return Column(
      children: [
        // Phones: the tabs are in the page's own row (the top bar has no room for them).
        if (context.breakpoint == Breakpoint.phone)
          const SizedBox(height: 48, child: Center(child: FindTabs())),
        Expanded(
          child: PaneMessage(
            icon: work ? LucideIcons.wand2 : LucideIcons.sparkles,
            title: work ? l10n.workStartTitle : l10n.findStartTitle,
            body: l10n.pageNotReady,
          ),
        ),
      ],
    );
  }
}
