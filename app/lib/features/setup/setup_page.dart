import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../l10n/app_localizations.dart';
import '../settings/settings_controller.dart';
import 'setup_controller.dart';

(String, String, IconData) setupPart(AppLocalizations l10n, ModelRole role) => switch (role) {
  ModelRole.frameEncoder => (l10n.setupPartVisual, l10n.setupPartVisualHint, Icons.image_search_rounded),
  ModelRole.verifier => (l10n.setupPartScenes, l10n.setupPartScenesHint, Icons.auto_awesome_rounded),
  ModelRole.transcriber => (l10n.setupPartSpeech, l10n.setupPartSpeechHint, Icons.graphic_eq_rounded),
  ModelRole.segmenter => (l10n.setupPartOutlines, l10n.setupPartOutlinesHint, Icons.gesture_rounded),
  ModelRole.shotDetector => (l10n.setupPartVisual, l10n.setupPartVisualHint, Icons.movie_filter_outlined),
};

String setupRemaining(AppLocalizations l10n, Duration d) =>
    d.inSeconds < 60 ? l10n.setupUnderAMinute : l10n.setupMinutesLeft((d.inSeconds / 60).round());

/// First run (and after a device or catalog change): the app downloads the best models
/// for this device, with overall progress and the time left. Models are named by what
/// they do, never by name.
class SetupPage extends ConsumerWidget {
  const SetupPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final setup = ref.watch(setupProvider);
    final ctrl = ref.read(setupProvider.notifier);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final remaining = setup.remaining;
    final done = !setup.active;

    final String status = switch (setup.phase) {
      _ when done => l10n.setupDone,
      SetupPhase.downloading => [
        l10n.setupProgress(formatBytes(setup.receivedBytes), formatBytes(setup.totalBytes)),
        if (remaining != null) setupRemaining(l10n, remaining),
      ].join(' · '),
      _ => l10n.setupPreparing,
    };
    final String? notice = switch (setup.phase) {
      SetupPhase.offline => l10n.setupOffline,
      SetupPhase.waitingForWifi => l10n.setupWaitingForWifi,
      SetupPhase.notEnoughSpace => l10n.setupNotEnoughSpace(
        formatBytes(setup.neededBytes),
        formatBytes(setup.freeBytes),
      ),
      SetupPhase.failed => l10n.setupFailed,
      _ => null,
    };

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Image.asset(
                      'assets/brand/logo.png',
                      width: 72,
                      height: 72,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                  const SizedBox(height: Gap.xl),
                  Text(
                    done ? l10n.setupDone : l10n.setupTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: Gap.sm),
                  Text(l10n.setupSubtitle, textAlign: TextAlign.center, style: muted),
                  const SizedBox(height: Gap.xl),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: done ? 1 : (setup.phase == SetupPhase.downloading ? setup.fraction : null),
                    ),
                  ),
                  const SizedBox(height: Gap.sm),
                  Text(
                    status,
                    textAlign: TextAlign.center,
                    style: muted?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  const SizedBox(height: Gap.xl),
                  Card(
                    child: Column(
                      children: [
                        for (final (i, item) in setup.items.indexed) ...[
                          if (i > 0) const Divider(indent: Gap.lg, endIndent: Gap.lg),
                          _PartRow(item: item),
                        ],
                      ],
                    ),
                  ),
                  if (notice != null) ...[
                    const SizedBox(height: Gap.lg),
                    Text(notice, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: Gap.md),
                    if (setup.phase == SetupPhase.waitingForWifi)
                      FilledButton.tonal(
                        onPressed: () => unawaited(ctrl.useMobileData()),
                        child: Text(l10n.setupUseMobileData(formatBytes(setup.totalBytes - setup.receivedBytes))),
                      ),
                    if (setup.phase == SetupPhase.failed)
                      FilledButton.tonal(onPressed: () => unawaited(ctrl.retry()), child: Text(l10n.setupRetry)),
                  ],
                  const SizedBox(height: Gap.xl),
                  FilledButton(
                    onPressed: done || setup.canContinue ? ctrl.dismiss : null,
                    child: Text(l10n.setupContinue),
                  ),
                  if (!done) ...[
                    const SizedBox(height: Gap.sm),
                    Text(l10n.setupContinueHint, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PartRow extends StatelessWidget {
  const _PartRow({required this.item});
  final SetupItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, hint, icon) = setupPart(context.l10n, item.role);
    final Widget trailing = switch (item.status) {
      SetupItemStatus.done => const Icon(Icons.check_circle_rounded, color: StatusPalette.success),
      SetupItemStatus.downloading => const SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2.4),
      ),
      SetupItemStatus.failed => const Icon(Icons.error_outline_rounded, color: StatusPalette.error),
      SetupItemStatus.waiting => Icon(Icons.schedule_rounded, color: theme.colorScheme.outline),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
                Text(hint, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: Gap.md),
          trailing,
        ],
      ),
    );
  }
}

/// Where "set up the models" leads: the Models page in developer mode, else the setup screen.
void openModelSetup(BuildContext context, WidgetRef ref) {
  if (ref.read(settingsProvider).developerMode) {
    context.go('/local/models');
  } else {
    ref.read(setupProvider.notifier).reopen();
    context.go('/setup');
  }
}

/// "Getting ready · 45%" while downloads continue behind the app; opens the setup screen.
class SetupProgressChip extends ConsumerWidget {
  const SetupProgressChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setup = ref.watch(setupProvider);
    if (!setup.active || setup.showSplash) return const SizedBox.shrink();
    final fraction = setup.fraction ?? 0;
    return ActionChip(
      avatar: SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2, value: fraction > 0 ? fraction : null),
      ),
      label: Text(context.l10n.setupChip(formatPercent(fraction))),
      onPressed: () => openModelSetup(context, ref),
    );
  }
}
