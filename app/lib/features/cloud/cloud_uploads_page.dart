import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/widgets/context_menu.dart';
import '../../shared/widgets/page_header.dart';
import 'cloud_downloads.dart';
import 'cloud_uploads.dart';
import '../../shared/widgets/native_menu.dart';

/// Everything going to (and coming from) the cloud: each file's progress, speed and time
/// left, what the server is doing with it, and pause, resume, cancel and retry.
class CloudUploadsPage extends ConsumerWidget {
  const CloudUploadsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(cloudUploadsProvider);
    final downloads = ref.watch(cloudDownloadsProvider);
    final uploads = ref.read(cloudUploadsProvider.notifier);
    final (sent, size) = state.totals;
    final finished = state.uploads.any((u) => u.finished) || downloads.any((d) => d.stage != DownloadStage.running);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              leading: IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => context.canPop() ? context.pop() : context.go('/cloud'),
              ),
              title: l10n.cloudUploadsTitle,
              subtitle: state.activeCount > 0
                  ? l10n.cloudUploadsSummary(state.activeCount, formatBytes(sent), formatBytes(size))
                  : l10n.cloudUploadsIdle,
              actions: [
                if (state.failedCount > 0)
                  OutlinedButton.icon(
                    onPressed: uploads.retryFailed,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l10n.cloudRetryFailed(state.failedCount)),
                  ),
                if (finished)
                  TextButton(
                    onPressed: () {
                      uploads.clearFinished();
                      ref.read(cloudDownloadsProvider.notifier).clearFinished();
                    },
                    child: Text(l10n.cloudClearFinished),
                  ),
              ],
            ),
            if (state.activeCount > 0 && size > 0)
              Padding(
                padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.md),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: sent / size, minHeight: 6),
                ),
              ),
            Expanded(
              child: state.uploads.isEmpty && downloads.isEmpty
                  ? _Empty()
                  : ListView(
                      padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.xl),
                      children: [
                        for (final u in state.uploads.reversed) _UploadRow(upload: u),
                        if (downloads.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.lg, 0, Gap.sm),
                            child: Text(l10n.cloudDownloadsTitle, style: Theme.of(context).textTheme.titleSmall),
                          ),
                          for (final d in downloads.reversed) _DownloadRow(download: d),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_done_outlined, size: 48, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)),
            const SizedBox(height: Gap.md),
            Text(context.l10n.cloudUploadsEmpty, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

enum _UploadAction { pause, resume, cancel, retry, open }

class _UploadRow extends ConsumerWidget {
  const _UploadRow({required this.upload});
  final CloudUpload upload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final u = upload;
    final uploads = ref.read(cloudUploadsProvider.notifier);
    final scheme = theme.colorScheme;
    final (icon, color) = switch (u.stage) {
      UploadStage.done => (Icons.cloud_done_rounded, const Color(0xFF10B981)),
      UploadStage.failed => (Icons.error_outline_rounded, scheme.error),
      UploadStage.cancelled => (Icons.block_rounded, scheme.onSurfaceVariant),
      UploadStage.paused => (Icons.pause_circle_outline_rounded, scheme.onSurfaceVariant),
      UploadStage.checking => (Icons.verified_user_outlined, scheme.primary),
      _ => (Icons.cloud_upload_outlined, scheme.primary),
    };
    final status = switch (u.stage) {
      UploadStage.queued => l10n.uploadWaiting,
      UploadStage.preparing => l10n.uploadPreparing,
      UploadStage.sending => [
        l10n.uploadProgress(formatBytes(u.sent), formatBytes(u.size)),
        if (u.speed > 0) '${formatBytes(u.speed.round())}/s',
        if (u.remaining case final r?) l10n.uploadTimeLeft(formatDuration(r)),
      ].join(' · '),
      UploadStage.paused => l10n.uploadPaused(formatPercent(u.fraction)),
      UploadStage.checking => _checkLabel(context, u.check),
      UploadStage.done => l10n.uploadDone(u.binName),
      UploadStage.failed => u.error ?? l10n.uploadFailed,
      UploadStage.cancelled => l10n.uploadCancelled,
    };
    final actions = <(_UploadAction, IconData, String)>[
      if (u.stage == UploadStage.sending || u.stage == UploadStage.queued)
        (_UploadAction.pause, Icons.pause_rounded, l10n.uploadPause),
      if (u.stage == UploadStage.paused) (_UploadAction.resume, Icons.play_arrow_rounded, l10n.uploadResume),
      if (u.canRetry) (_UploadAction.retry, Icons.refresh_rounded, l10n.retry),
      if (!u.finished && u.stage != UploadStage.checking) (_UploadAction.cancel, Icons.close_rounded, l10n.cancel),
      if (u.stage == UploadStage.done && u.assetId != null) (_UploadAction.open, Icons.open_in_new_rounded, l10n.open),
    ];
    void run(_UploadAction a) => switch (a) {
      _UploadAction.pause => uploads.pause(u.id),
      _UploadAction.resume || _UploadAction.retry => uploads.resume(u.id),
      _UploadAction.cancel => uploads.cancel(u.id),
      _UploadAction.open => unawaited(context.push('/cloud/asset/${u.assetId}')),
    };
    final compact = WindowSize.of(context).isCompact;
    return ContextMenuRegion<_UploadAction>(
      items: (context) => [for (final (a, _, label) in actions) NativeMenuItem(value: a, label: label)],
      onSelected: run,
      child: Card(
        margin: const EdgeInsets.only(bottom: Gap.sm),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.sm, Gap.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, color: color),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          status,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: u.stage == UploadStage.failed ? scheme.error : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!compact && u.binName.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                      child: Chip(
                        avatar: const Icon(Icons.folder_outlined, size: 16),
                        label: Text(u.binName),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  for (final (a, icon, label) in actions)
                    IconButton(tooltip: label, icon: Icon(icon), onPressed: () => run(a)),
                ],
              ),
              if (u.stage == UploadStage.sending || u.stage == UploadStage.preparing || u.stage == UploadStage.paused)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.sm, left: 36, right: Gap.sm),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: u.stage == UploadStage.preparing ? null : u.fraction,
                      minHeight: 4,
                    ),
                  ),
                )
              else if (u.stage == UploadStage.checking)
                const Padding(
                  padding: EdgeInsets.only(top: Gap.sm, left: 36, right: Gap.sm),
                  child: LinearProgressIndicator(minHeight: 4),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The server's checks in plain words.
  static String _checkLabel(BuildContext context, String? state) {
    final l10n = context.l10n;
    return switch (state) {
      'PendingValidation' || 'Validating' => l10n.uploadCheckingType,
      'PendingVirusScan' || 'Scanning' => l10n.uploadScanning,
      'Clean' || 'Finalizing' => l10n.uploadFinishing,
      _ => l10n.uploadChecking,
    };
  }
}

class _DownloadRow extends ConsumerWidget {
  const _DownloadRow({required this.download});
  final CloudDownload download;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final d = download;
    final status = switch (d.stage) {
      DownloadStage.running =>
        d.total == null ? formatBytes(d.received) : l10n.uploadProgress(formatBytes(d.received), formatBytes(d.total!)),
      DownloadStage.done => d.toLibrary ? l10n.cloudDownloadedToLibrary(d.name) : l10n.cloudDownloaded(d.name),
      DownloadStage.failed => d.error ?? l10n.cloudDownloadFailed,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: Gap.sm),
      child: ListTile(
        leading: Icon(switch (d.stage) {
          DownloadStage.running => Icons.download_rounded,
          DownloadStage.done => Icons.download_done_rounded,
          DownloadStage.failed => Icons.error_outline_rounded,
        }, color: d.stage == DownloadStage.failed ? theme.colorScheme.error : theme.colorScheme.primary),
        title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(status, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (d.stage == DownloadStage.running) ...[
              const SizedBox(height: Gap.xs),
              LinearProgressIndicator(value: d.fraction, minHeight: 4),
            ],
          ],
        ),
        trailing: d.stage == DownloadStage.done && d.path != null
            ? IconButton(
                tooltip: l10n.showInFolder,
                icon: const Icon(Icons.folder_open_rounded),
                onPressed: () => unawaited(ref.read(platformServicesProvider).reveal(d.path!)),
              )
            : null,
      ),
    );
  }
}
