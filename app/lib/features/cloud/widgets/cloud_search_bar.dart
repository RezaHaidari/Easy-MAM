import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/ui/ui.dart';
import '../cloud_search.dart';
import '../search/filter_panel.dart';
import '../search/omnibox.dart';

/// The cloud's search box (the web's omnibox) where a page has its own.
class CloudSearchField extends StatelessWidget {
  const CloudSearchField({super.key});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: WindowSize.of(context).isCompact ? 260 : 360, child: const Omnibox());
}

/// The search's filter panel on its own: a sheet on phones, a dialog elsewhere.
Future<void> showCloudFilters(BuildContext context) {
  final l10n = context.l10n;
  Widget panel(BuildContext context, {Widget? footer}) => Consumer(
    builder: (context, ref, _) => CloudFilterPanel(
      search: ref.watch(cloudSearchProvider.select((s) => s.search)),
      onChange: (f) => unawaited(ref.read(cloudSearchProvider.notifier).update(f)),
      footer: footer,
    ),
  );
  if (WindowSize.of(context).isCompact) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SizedBox(height: MediaQuery.sizeOf(sheet).height * 0.85, child: panel(sheet)),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360, maxHeight: 640),
        child: panel(
          dialog,
          footer: Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: MamButton.primary(label: l10n.done, expand: true, onPressed: () => Navigator.pop(dialog)),
          ),
        ),
      ),
    ),
  );
}
