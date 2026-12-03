import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../shared/ui/feedback.dart';
import '../../shared/ui/lucide_icons.dart';
import '../../shared/ui/mam_button.dart';
import '../../shared/ui/mam_field.dart';
import '../../shared/ui/mam_form.dart';
import '../../shared/ui/mam_menu.dart';
import '../models/models_controller.dart';
import '../settings/settings_controller.dart';
import '../setup/setup_controller.dart';
import 'ai_hooks.dart';
import 'ai_run.dart';
import 'ai_ui.dart';

/// Settings → Preferences: on-device AI, the reader's language, and what is ready. Models
/// are set up by the app's own setup (started here when one is missing), never from a
/// feature.
class AiSettingsCard extends ConsumerWidget {
  const AiSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final on = ref.watch(aiEnabledProvider);
    final target = ref.watch(targetLanguageProvider);
    const kinds = [AiKind.translator, AiKind.detector, AiKind.summarizer];
    final statuses = [for (final k in kinds) ref.watch(aiStatusProvider(k))];
    final supported =
        !on || statuses.any((s) => s != AiStatus.absent && s != AiStatus.unavailable && s != AiStatus.checking);
    final own = browserLanguage();
    return MamCard(
      title: l10n.aiCardTitle,
      icon: LucideIcons.sparkles,
      children: [
        Text(
          l10n.aiPrivacy,
          key: const ValueKey('ai-privacy'),
          style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
        ),
        MamField(
          label: l10n.aiUseOnDevice,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: MamSwitch(
              value: on,
              onChanged: (v) => unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(localAi: v))),
            ),
          ),
        ),
        if (on && !supported && statuses.every((s) => s != AiStatus.checking))
          Text(
            l10n.aiUnsupported,
            key: const ValueKey('ai-unsupported'),
            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
          ),
        if (on && supported) ...[
          MamField(
            label: l10n.aiTranslateIntoLabel,
            hint: l10n.aiTranslateIntoHint,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: MamSelect<String>(
                key: const ValueKey('set-ai-lang'),
                value: target,
                width: 224,
                tooltip: l10n.aiTranslateIntoLabel,
                options: [
                  for (final code in {own, ...commonLanguages})
                    (code, code == own ? l10n.aiThisDevice(languageName(code)) : languageName(code)),
                ],
                onChanged: ref.read(aiLanguageProvider.notifier).set,
              ),
            ),
          ),
          for (final (i, kind) in kinds.indexed) _Ability(kind: kind, status: statuses[i]),
        ],
      ],
    );
  }
}

class _Ability extends ConsumerStatefulWidget {
  const _Ability({required this.kind, required this.status});
  final AiKind kind;
  final AiStatus status;

  @override
  ConsumerState<_Ability> createState() => _AbilityState();
}

class _AbilityState extends ConsumerState<_Ability> {
  bool _busy = false;

  Future<void> _get() async {
    setState(() => _busy = true);
    try {
      await ref.read(setupProvider.notifier).retry();
      if (mounted) recheckAi(ref);
    } on Object catch (e) {
      if (mounted) aiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final (label, hint) = switch (widget.kind) {
      AiKind.translator => (l10n.aiAbilityTranslate, l10n.aiAbilityTranslateHint),
      AiKind.detector => (l10n.aiAbilityDetect, l10n.aiAbilityDetectHint),
      _ => (l10n.aiAbilityModel, l10n.aiAbilityModelHint),
    };
    final status = widget.status;
    final fetching = status == AiStatus.downloading || _busy;
    final pct = fetching
        ? ref.watch(modelsProvider.select((m) => ((m.downloads.values.firstOrNull?.fraction ?? 0) * 100).round()))
        : 0;
    final Widget state = switch (status) {
      AiStatus.available => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.check, size: 14, color: c.ready),
          const SizedBox(width: 4),
          Text(
            l10n.aiReady,
            style: TextStyle(fontSize: MamType.xs, color: c.ready),
          ),
        ],
      ),
      AiStatus.downloadable || AiStatus.downloading => MamButton(
        key: ValueKey('ai-download-${widget.kind.name}'),
        size: MamButtonSize.sm,
        icon: fetching ? LucideIcons.loader2 : LucideIcons.download,
        label: fetching ? (pct > 0 ? l10n.aiDownloadingPct(pct) : l10n.aiWaitingForDownload) : l10n.aiDownload,
        onPressed: fetching ? null : () => unawaited(_get()),
      ),
      AiStatus.checking => MamSpinner(color: c.fgFaint),
      _ => Text(
        l10n.aiNotAvailableHere,
        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
      ),
    };
    return MamField(
      label: label,
      hint: hint,
      child: SizedBox(
        key: ValueKey('ai-ability-${widget.kind.name}'),
        height: usesDesktopSizes ? 24 : 32,
        child: Align(alignment: AlignmentDirectional.centerStart, child: state),
      ),
    );
  }
}
