import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/pending_page.dart';

/// Face recognition's people (`/people`): People, To identify and Analyse media.
// TODO(ws4): components/face/people-page.tsx.
class PeoplePage extends StatelessWidget {
  const PeoplePage({super.key});

  @override
  Widget build(BuildContext context) => PendingPage(title: context.l10n.navPeople, icon: LucideIcons.users2);
}
