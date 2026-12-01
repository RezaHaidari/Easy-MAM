import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/pending_page.dart';

/// The library by the day things were added, with a date scrubber (`/timeline`).
// TODO(ws4): components/timeline/timeline-page.tsx and date-scrubber.tsx.
class TimelinePage extends StatelessWidget {
  const TimelinePage({super.key});

  @override
  Widget build(BuildContext context) => PendingPage(title: context.l10n.navTimeline, icon: LucideIcons.calendarClock);
}
