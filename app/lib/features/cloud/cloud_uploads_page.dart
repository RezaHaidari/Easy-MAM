import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../shared/ui/ui.dart';
import '../../shared/layout/compact_panel.dart';
import 'cloud_downloads.dart';
import 'cloud_uploads.dart';
import 'upload_dialog.dart';
import 'upload_progress.dart';

/// The upload queue of this run of the app (the web's Uploads page): progress, pause /
/// resume, cancel and retry, in a data grid. Downloads of this run follow under it.
class CloudUploadsPage extends ConsumerStatefulWidget {
  const CloudUploadsPage({super.key});

  @override
  ConsumerState<CloudUploadsPage> createState() => _CloudUploadsPageState();
}

class _CloudUploadsPageState extends ConsumerState<CloudUploadsPage> {
  Timer? _tick;
  bool _tableInPanel = false;

  @override
  void initState() {
    super.initState();
    // Speeds and times read again every second.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ref.read(cloudUploadsProvider).uploads.any((u) => u.stage == UploadStage.sending)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  (Tone, String) _status(CloudUpload u) {
    final l10n = context.l10n;
    return switch (u.stage) {
      UploadStage.queued => (Tone.neutral, l10n.pgStQueued),
      UploadStage.preparing => (Tone.cued, l10n.pgStChecking),
      UploadStage.sending => (Tone.cued, l10n.pgStUploading),
      UploadStage.paused => (Tone.warn, l10n.pgStPaused),
      UploadStage.checking => (Tone.info, l10n.pgStCheckingFile),
      UploadStage.done => (Tone.ready, l10n.pgStDone),
      UploadStage.failed => (Tone.danger, l10n.pgStFailed),
      UploadStage.cancelled => (Tone.muted, l10n.pgStCancelled),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final panel = CompactPanelHost.active(context);
    final state = ref.watch(cloudUploadsProvider);
    final downloads = ref.watch(cloudDownloadsProvider);
    final notifier = ref.read(cloudUploadsProvider.notifier);
    final uploads = state.uploads.reversed.toList();
    final active = uploads.where((u) => isUploadActive(u) || u.stage == UploadStage.paused).toList();
    final total = active.fold<int>(0, (n, u) => n + u.size);
    final loaded = active.fold<int>(0, (n, u) => n + (u.stage == UploadStage.checking ? u.size : u.sent));
    final fraction = total > 0 ? loaded / total : 0.0;

    final columns = <MamGridColumn<CloudUpload>>[
      MamGridColumn(
        id: 'name',
        header: l10n.pgColFile,
        width: 300,
        value: (u) => u.name,
        cell: (context, u) => Text(
          u.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ),
      MamGridColumn(
        id: 'status',
        header: l10n.pgColStatus,
        width: 150,
        value: (u) => _status(u).$2,
        cell: (context, u) {
          final (tone, label) = _status(u);
          return ToneBadge(label, tone: tone, dot: u.stage == UploadStage.sending || u.stage == UploadStage.checking);
        },
      ),
      MamGridColumn(
        id: 'progress',
        header: l10n.pgColProgress,
        width: 170,
        value: uploadPercent,
        cell: (context, u) => Row(
          children: [
            Expanded(
              child: MamMeter(
                value: uploadPercent(u).toDouble(),
                max: 100,
                tone: switch (u.stage) {
                  UploadStage.failed => Tone.danger,
                  UploadStage.done => Tone.ready,
                  UploadStage.paused => Tone.warn,
                  _ => Tone.info,
                },
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 36,
              child: Text(
                '${uploadPercent(u)}%',
                textAlign: TextAlign.end,
                style: MamType.mono(size: MamType.xs, color: c.fg),
              ),
            ),
          ],
        ),
      ),
      MamGridColumn(
        id: 'size',
        header: l10n.pgColSize,
        width: 90,
        mono: true,
        align: TextAlign.right,
        value: (u) => u.size,
        cell: (context, u) => Text(
          formatBytes(u.size),
          style: MamType.mono(size: MamType.sm, color: c.fg),
        ),
      ),
      MamGridColumn(
        id: 'speed',
        header: l10n.pgColSpeed,
        width: 90,
        mono: true,
        align: TextAlign.right,
        value: (u) => u.stage == UploadStage.sending ? u.speed : 0,
        cell: (context, u) => Text(
          u.stage == UploadStage.sending && u.speed > 0 ? '${formatBytes(u.speed.round())}/s' : '',
          style: MamType.mono(size: MamType.sm, color: c.fg),
        ),
      ),
      MamGridColumn(id: 'target', header: l10n.pgColDestination, width: 180, value: (u) => u.binName),
      MamGridColumn(
        id: 'started',
        header: l10n.pgColStarted,
        width: 140,
        mono: true,
        value: (u) => u.added,
        cell: (context, u) => Text(
          u.added == null ? '' : formatDateTime(u.added, date: false),
          style: MamType.mono(size: MamType.sm, color: c.fg),
        ),
      ),
      MamGridColumn(
        id: 'note',
        header: l10n.pgColDetails,
        width: 300,
        value: (u) => u.error ?? (u.stage == UploadStage.checking ? uploadCheckText(context, u.check) : ''),
        cell: (context, u) => u.stage == UploadStage.checking
            ? Text(
                uploadCheckText(context, u.check),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
              )
            : Text(
                u.error ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.xs, color: c.danger),
              ),
      ),
    ];

    List<MamMenuEntry> rowMenu(CloudUpload u, List<CloudUpload> sel) {
      final list = sel.length > 1 ? sel : [u];
      VoidCallback? each(void Function(String id) fn, bool Function(CloudUpload x) when) => list.any(when)
          ? () {
              for (final x in list.where(when)) {
                fn(x.id);
              }
            }
          : null;
      return [
        MamMenuItem(
          label: l10n.pgUpPause,
          icon: LucideIcons.pause,
          onSelect: each(notifier.pause, (x) => x.stage == UploadStage.sending || x.stage == UploadStage.queued),
        ),
        MamMenuItem(
          label: l10n.pgUpResumeRetry,
          icon: LucideIcons.play,
          onSelect: each(notifier.resume, (x) => x.stage == UploadStage.paused || x.canRetry),
        ),
        MamMenuItem(label: l10n.pgUpAnyway, icon: LucideIcons.rotateCcw),
        const MamMenuSeparator(),
        MamMenuItem(
          label: l10n.pgUpCancel,
          icon: LucideIcons.x,
          onSelect: each(notifier.cancel, (x) => isUploadActive(x) || x.stage == UploadStage.paused),
        ),
        MamMenuItem(
          label: l10n.pgUpRemoveList,
          icon: LucideIcons.trash2,
          danger: true,
          onSelect: () {
            for (final x in list) {
              notifier.remove(x.id);
            }
          },
        ),
      ];
    }

    final finished = uploads.any((u) => u.finished) || downloads.any((d) => d.stage != DownloadStage.running);
    final empty = MamEmpty(
      title: l10n.pgUploadsEmptyTitle,
      body: l10n.pgUploadsEmptyBody,
      action: MamButton(
        label: l10n.pgUploadTitle,
        icon: LucideIcons.upload,
        onPressed: () => unawaited(showUploadDialog(context)),
      ),
    );
    return ColoredBox(
      color: c.surface0,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MamPageBar(
              title: l10n.pgUploadsTitle,
              icon: LucideIcons.upload,
              iconColor: c.accent,
              middle: active.isEmpty
                  ? null
                  : SizedBox(
                      width: 256,
                      child: Row(
                        children: [
                          Text(
                            l10n.pgUploadsUploadingN(active.length),
                            style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: MamMeter(value: fraction)),
                          const SizedBox(width: 8),
                          Text(
                            '${(fraction * 100).round()}%',
                            style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                          ),
                        ],
                      ),
                    ),
              actions: [
                if (panel)
                  MamButton.icon(
                    icon: _tableInPanel ? LucideIcons.list : LucideIcons.table,
                    tooltip: _tableInPanel ? l10n.layoutList : l10n.pgGridTable,
                    onPressed: () => setState(() => _tableInPanel = !_tableInPanel),
                  ),
                MamButton(
                  label: l10n.pgUpClearFinished,
                  onPressed: finished
                      ? () {
                          notifier.clearFinished();
                          ref.read(cloudDownloadsProvider.notifier).clearFinished();
                        }
                      : null,
                ),
                if (!panel)
                  MamButton.primary(
                    label: l10n.pgUploadTitle,
                    icon: LucideIcons.upload,
                    onPressed: () => unawaited(showUploadDialog(context)),
                  ),
              ],
            ),
            if (active.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Text(
                  l10n.pgUploadsKeepOpen,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
              ),
            Expanded(
              child: panel && !_tableInPanel
                  ? uploads.isEmpty
                        ? empty
                        : ListView.separated(
                            itemCount: uploads.length,
                            separatorBuilder: (_, _) => Divider(height: 1, color: c.hairline),
                            itemBuilder: (_, index) => UploadProgressRow(upload: uploads[index]),
                          )
                  : MamPageGrid<CloudUpload>(
                      storageKey: 'uploads',
                      exportName: 'uploads',
                      data: uploads,
                      columns: columns,
                      rowHeight: 32,
                      rowId: (u) => u.id,
                      rowMenu: rowMenu,
                      onDeleteKey: (list) {
                        for (final u in list) {
                          notifier.remove(u.id);
                        }
                      },
                      empty: empty,
                    ),
            ),
            if (downloads.isNotEmpty) _Downloads(downloads: downloads.reversed.toList()),
          ],
        ),
      ),
    );
  }
}

/// Downloads of this run (a native addition: files the app saved from the cloud).
class _Downloads extends ConsumerWidget {
  const _Downloads({required this.downloads});
  final List<CloudDownload> downloads;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    return Container(
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          Text(l10n.pgDownloadsTitle, style: MamType.label(context)),
          const SizedBox(height: 4),
          for (final d in downloads)
            SizedBox(
              height: 32,
              child: Row(
                children: [
                  Icon(
                    switch (d.stage) {
                      DownloadStage.running => LucideIcons.download,
                      DownloadStage.done => LucideIcons.checkCircle2,
                      DownloadStage.failed => LucideIcons.alertCircle,
                    },
                    size: 14,
                    color: switch (d.stage) {
                      DownloadStage.running => c.accent,
                      DownloadStage.done => c.ready,
                      DownloadStage.failed => c.danger,
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      d.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, color: c.fg),
                    ),
                  ),
                  if (d.stage == DownloadStage.running)
                    SizedBox(width: 120, child: MamMeter(value: d.fraction ?? 0))
                  else if (d.stage == DownloadStage.failed)
                    Text(
                      d.error ?? '',
                      style: TextStyle(fontSize: MamType.xs, color: c.danger),
                    )
                  else if (d.path != null)
                    MamButton(
                      label: l10n.showInFolder,
                      size: MamButtonSize.xs,
                      variant: MamButtonVariant.ghost,
                      onPressed: () => unawaited(ref.read(platformServicesProvider).reveal(d.path!)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
