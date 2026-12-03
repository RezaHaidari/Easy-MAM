import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_client.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/local_ai.dart';
import '../../shared/ui/lucide_icons.dart';
import '../../shared/ui/mam_menu.dart';
import 'ai_hooks.dart';
import 'ai_run.dart';
import 'logic/text.dart';

/// Where on-device AI is set up.
const aiSettingsRoute = '/settings/preferences';

/// The small ✦ beside anything a model wrote: it was made on this device and may be wrong.
class AiMark extends StatelessWidget {
  const AiMark({super.key, this.label});

  /// The tooltip (the default says it was made on this device).
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Tooltip(
      message: label ?? l10n.aiMarkTip,
      waitDuration: MamMotion.tooltip,
      child: Semantics(
        label: l10n.aiMarkLabel,
        child: Icon(LucideIcons.sparkles, size: 12, color: context.mam.accent),
      ),
    );
  }
}

/// What [kind] is called in an error ("Translation is not available on this device.").
String aiKindName(AppLocalizations l10n, AiKind kind) => switch (kind) {
  AiKind.translator => l10n.aiWhatTranslation,
  AiKind.detector => l10n.aiWhatDetection,
  AiKind.summarizer => l10n.aiWhatSummaries,
  AiKind.model => l10n.aiWhatModel,
};

/// Tells the user why a model could not run, in a toast. Cancelled requests stay silent; a
/// model that is not set up points to Settings.
void aiError(BuildContext context, Object e, [String? what]) {
  if (aiCancelled(e)) return;
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final router = GoRouter.maybeOf(context);
  final c = context.mam;
  switch (e) {
    case NotDownloaded():
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.aiNotSetUp),
          persist: false,
          action: SnackBarAction(label: l10n.aiOpenSettings, onPressed: () => router?.go(aiSettingsRoute)),
        ),
      );
    case AiUnavailable(:final kind):
      messenger.showSnackBar(SnackBar(content: Text(l10n.aiUnavailableWhat(aiKindName(l10n, kind)))));
    default:
      final detail = switch (e) {
        LocalAiException(:final message) => message,
        CloudException(:final message) => message,
        _ => e.toString(),
      };
      messenger.showSnackBar(
        SnackBar(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                what ?? l10n.aiCouldNotFinish,
                style: TextStyle(fontWeight: FontWeight.w600, color: c.danger),
              ),
              if (detail.isNotEmpty) Text(detail),
            ],
          ),
        ),
      );
  }
}

/// Menu entries to pick the reader's language: the device's first, then recent picks, then
/// the common ones by name. [onPick] gets the base code.
List<MamMenuEntry> languageEntries(
  BuildContext context,
  WidgetRef ref,
  String current,
  ValueChanged<String> onPick, {
  String? exclude,
}) {
  final l10n = context.l10n;
  final recent = ref.read(aiLanguageProvider).recent;
  final own = browserLanguage();
  final order = {
    own,
    ...recent,
    ...commonLanguages,
  }.where((l) => exclude == null || baseLanguage(l) != baseLanguage(exclude)).toList();
  MamMenuItem entry(String code) => MamMenuItem(
    label: code == own ? l10n.aiThisDevice(languageName(code)) : languageName(code),
    icon: code == baseLanguage(current) ? LucideIcons.check : LucideIcons.languages,
    onSelect: () => onPick(code),
  );
  final top = order.take(1 + (recent.length < 4 ? recent.length : 4)).toList();
  final rest = order.skip(top.length).toList()..sort((a, b) => languageName(a).compareTo(languageName(b)));
  return [...top.map(entry), const MamMenuSeparator(), ...rest.map(entry)];
}
