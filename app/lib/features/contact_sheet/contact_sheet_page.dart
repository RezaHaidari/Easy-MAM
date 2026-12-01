import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/pending_page.dart';

/// A printable contact sheet of the chosen assets (`/contact-sheet`).
// TODO(ws4): components/contact-sheet/contact-sheet.tsx.
class ContactSheetPage extends StatelessWidget {
  const ContactSheetPage({super.key});

  @override
  Widget build(BuildContext context) =>
      PendingPage(title: context.l10n.contactSheetTitle, icon: LucideIcons.layoutGrid);
}
