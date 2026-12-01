import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/pending_page.dart';

/// About, Get around and the release notes (`/help`).
// TODO(ws6): components/pages/help-page.tsx.
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) => PendingPage(title: context.l10n.navHelp, icon: LucideIcons.helpCircle);
}
