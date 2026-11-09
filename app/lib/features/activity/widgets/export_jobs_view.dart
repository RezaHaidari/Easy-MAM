import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';
import '../../cloud/cloud_exports.dart';

/// Exports started in this run (the web's `ExportJobs`): renders of trims, as a file or a
/// new asset.
class ExportJobsView extends ConsumerWidget {
  const ExportJobsView({super.key});

  static bool _running(String s) => const {'Queued', 'Probing', 'Processing', 'Uploading'}.contains(s);

  static (Tone, String) _status(BuildContext context, String s) {
    final l10n = context.l10n;
    return switch (s) {
      'Queued' => (Tone.neutral, l10n.pgExpQueued),
      'Probing' => (Tone.cued, l10n.pgExpReading),
      'Processing' => (Tone.cued, l10n.pgExpRendering),
      'Uploading' => (Tone.cued, l10n.pgExpSaving),
      'Completed' => (Tone.ready, l10n.pgExpReady),
      'Failed' => (Tone.danger, l10n.pgExpFailed),
      _ => (Tone.muted, l10n.pgExpExpired),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final rows = ref.watch(cloudExportsProvider);
    final exports = ref.read(cloudExportsProvider.notifier);

    Future<void> download(TrackedExport e) async {
      try {
        final url = await ref.read(cloudApiProvider).exportDownloadUrl(e.job);
        if (url.isNotEmpty) await launchUrl(Uri.parse(url));
      } on CloudException catch (error) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }

    return MamPageGrid<TrackedExport>(
      storageKey: 'exports',
      exportName: 'exports',
      data: rows,
      rowHeight: 32,
      rowId: (e) => '${e.job.id}',
      columns: [
        MamGridColumn(
          id: 'status',
          header: l10n.pgColStatus,
          width: 140,
          value: (e) => e.job.status,
          cell: (context, e) {
            final (tone, label) = _status(context, e.job.status);
            return ToneBadge(label, tone: tone, dot: _running(e.job.status));
          },
        ),
        MamGridColumn(
          id: 'name',
          header: l10n.pgColExport,
          width: 320,
          value: (e) => e.label,
          cell: (context, e) => Text(
            e.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
        MamGridColumn(
          id: 'kind',
          header: l10n.pgColResult,
          width: 140,
          value: (e) => e.asAsset ? l10n.pgExpNewAsset : l10n.pgExpFile,
        ),
        MamGridColumn(
          id: 'progress',
          header: l10n.pgColProgress,
          width: 180,
          value: (e) => e.job.progress ?? 0,
          cell: (context, e) {
            final p = e.job.status == 'Completed' ? 100 : (e.job.progress ?? 0).clamp(0, 100).round();
            return Row(
              children: [
                Expanded(
                  child: MamMeter(
                    value: p.toDouble(),
                    max: 100,
                    tone: e.job.status == 'Failed'
                        ? Tone.danger
                        : (e.job.status == 'Completed' ? Tone.ready : Tone.info),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 36,
                  child: Text(
                    '$p%',
                    textAlign: TextAlign.end,
                    style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                  ),
                ),
              ],
            );
          },
        ),
        MamGridColumn(
          id: 'note',
          header: l10n.pgColDetails,
          width: 300,
          value: (e) => e.error ?? e.job.error ?? '',
          cell: (context, e) => Text(
            e.error ?? e.job.error ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: MamType.xs, color: c.danger),
          ),
        ),
      ],
      rowMenu: (e, _) => [
        MamMenuItem(
          label: l10n.pgExpDownload,
          icon: LucideIcons.download,
          onSelect: e.job.status != 'Completed' || !e.job.downloadAvailable ? null : () => unawaited(download(e)),
        ),
        if (e.savedAssetId != null && e.savedAssetId! > 0)
          MamMenuItem(
            label: l10n.pgExpOpenAsset,
            icon: LucideIcons.externalLink,
            onSelect: () => unawaited(context.push('/cloud/asset/${e.savedAssetId}')),
          ),
        MamMenuItem(
          label: l10n.pgExpRefresh,
          icon: LucideIcons.rotateCcw,
          onSelect: () => unawaited(exports.refresh(e.job.id).catchError((Object _) {})),
        ),
        const MamMenuSeparator(),
        MamMenuItem(label: l10n.pgExpRemove, icon: LucideIcons.x, onSelect: () => exports.dismiss(e.job.id)),
      ],
      empty: MamEmpty(title: l10n.pgExpEmpty, body: l10n.pgExpEmptyBody),
    );
  }
}
