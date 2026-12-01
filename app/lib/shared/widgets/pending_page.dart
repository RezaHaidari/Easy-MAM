import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../ui/ui.dart';

/// A page of the web app whose port has not landed yet: its title and a line saying so.
class PendingPage extends StatelessWidget {
  const PendingPage({super.key, required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => PaneMessage(icon: icon, title: title, body: context.l10n.pageNotReady);
}
