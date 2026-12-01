import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/pending_page.dart';

/// The public viewer of a share link (`/share`, outside the app frame): an asset or a folder,
/// or why it cannot be shown (expired, no access, sign-in needed).
// TODO(ws6): components/share/public-share-page.tsx.
class PublicSharePage extends StatelessWidget {
  const PublicSharePage({super.key});

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: PendingPage(title: context.l10n.publicShareTitle, icon: LucideIcons.share2));
}
