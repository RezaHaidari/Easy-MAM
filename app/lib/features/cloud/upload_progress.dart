import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../shared/ui/ui.dart';
import 'cloud_uploads.dart';

/// Upload progress where the user is (the web's `upload-progress.tsx`): in the folder the
/// files go to, as cards above its contents ([UploadStrip]); anywhere else, in a tray at the
/// bottom right ([UploadTray]).

bool isUploadActive(CloudUpload u) =>
    const {UploadStage.queued, UploadStage.preparing, UploadStage.sending, UploadStage.checking}.contains(u.stage);

int uploadPercent(CloudUpload u) => u.stage == UploadStage.done ? 100 : (u.fraction * 100).round();

/// The icon of a file's kind, in its type colour.
Widget uploadKindIcon(BuildContext context, String name, {double size = 16}) {
  final c = context.mam;
  final ext = p.extension(name).replaceFirst('.', '').toLowerCase();
  final (icon, color) = switch (ext) {
    'mp4' ||
    'mov' ||
    'mxf' ||
    'mkv' ||
    'avi' ||
    'webm' ||
    'm4v' ||
    'mts' ||
    'mpg' ||
    'mpeg' => (LucideIcons.film, c.typeVideo),
    'jpg' ||
    'jpeg' ||
    'png' ||
    'gif' ||
    'tif' ||
    'tiff' ||
    'webp' ||
    'heic' ||
    'bmp' ||
    'psd' ||
    'raw' ||
    'cr2' ||
    'nef' => (LucideIcons.image, c.typeImage),
    'wav' || 'mp3' || 'aac' || 'flac' || 'm4a' || 'ogg' || 'aif' || 'aiff' => (LucideIcons.music, c.typeAudio),
    _ => (LucideIcons.fileText, c.typeDoc),
  };
  return Icon(icon, size: size, color: color);
}

String _duration(BuildContext context, Duration d) {
  final l10n = context.l10n;
  final s = d.inSeconds;
  if (s < 60) return l10n.pgUpSeconds(s < 1 ? 1 : s);
  if (s < 3600) return l10n.pgUpMinutes((s / 60).round());
  return l10n.pgUpHours(s ~/ 3600, ((s % 3600) / 60).round());
}

/// What an upload is doing, in a few words (the web's `statusText`).
String uploadStatusText(BuildContext context, CloudUpload u) {
  final l10n = context.l10n;
  return switch (u.stage) {
    UploadStage.queued => l10n.pgUpWaiting,
    UploadStage.preparing => l10n.pgUpPreparing,
    UploadStage.sending =>
      u.error ??
          (u.remaining == null
              ? '${uploadPercent(u)}%'
              : l10n.pgUpPercentLeft(uploadPercent(u), _duration(context, u.remaining!))),
    UploadStage.checking => uploadCheckText(context, u.check),
    UploadStage.paused => l10n.pgUpPausedAt(uploadPercent(u)),
    UploadStage.done => l10n.pgUpUploaded,
    UploadStage.failed => u.error ?? l10n.pgUpFailed,
    UploadStage.cancelled => l10n.pgUpCancelled,
  };
}

/// The server's checks in plain words.
String uploadCheckText(BuildContext context, String? state) {
  final l10n = context.l10n;
  return switch (state) {
    'PendingValidation' || 'Validating' => l10n.uploadCheckingType,
    'PendingVirusScan' || 'Scanning' => l10n.uploadScanning,
    'Clean' || 'Finalizing' => l10n.uploadFinishing,
    _ => l10n.pgUpCheckingFile,
  };
}

/// A 4-pt rounded progress bar: indeterminate while the server checks, red when failed,
/// green when done, amber when paused.
class UploadBar extends StatelessWidget {
  const UploadBar({super.key, required this.upload, this.height = 4, this.rounded = true});

  final CloudUpload upload;
  final double height;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final u = upload;
    final radius = BorderRadius.circular(rounded ? height : 0);
    final busy = u.stage == UploadStage.checking || u.stage == UploadStage.preparing;
    final color = switch (u.stage) {
      UploadStage.failed => c.danger,
      UploadStage.done => c.ready,
      UploadStage.paused => c.warn,
      _ => c.accent,
    };
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: height,
        child: busy
            ? LinearProgressIndicator(minHeight: height, color: c.info, backgroundColor: c.surface4)
            : Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: c.surface4)),
                  FractionallySizedBox(
                    widthFactor: uploadPercent(u) / 100,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: color, borderRadius: radius),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Pause / resume / retry / cancel / remove for one upload (the web's `RowActions`).
class UploadRowActions extends ConsumerWidget {
  const UploadRowActions({super.key, required this.upload});
  final CloudUpload upload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final u = upload;
    final uploads = ref.read(cloudUploadsProvider.notifier);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (u.stage == UploadStage.sending)
          _SmallIcon(icon: LucideIcons.pause, tooltip: l10n.pgUpPause, onTap: () => uploads.pause(u.id)),
        if (u.stage == UploadStage.paused || u.stage == UploadStage.failed)
          _SmallIcon(
            icon: u.stage == UploadStage.failed ? LucideIcons.rotateCcw : LucideIcons.play,
            tooltip: u.stage == UploadStage.failed ? l10n.pgUpRetry : l10n.pgUpResume,
            onTap: () => uploads.resume(u.id),
          ),
        if (isUploadActive(u) || u.stage == UploadStage.paused)
          _SmallIcon(icon: LucideIcons.x, tooltip: l10n.pgUpCancel, onTap: () => uploads.cancel(u.id))
        else
          _SmallIcon(icon: LucideIcons.x, tooltip: l10n.pgUpRemoveFromList, onTap: () => uploads.remove(u.id)),
      ],
    );
  }
}

class _SmallIcon extends StatefulWidget {
  const _SmallIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 24,
    this.iconSize = 14,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;
  final double iconSize;

  @override
  State<_SmallIcon> createState() => _SmallIconState();
}

class _SmallIconState extends State<_SmallIcon> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hover ? c.surface4 : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.button),
            ),
            child: Icon(widget.icon, size: widget.iconSize, color: _hover ? c.fg : c.fgMuted),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- In the folder

/// Files uploading into the folder [binId] on screen, as cards above its contents.
class UploadStrip extends ConsumerStatefulWidget {
  const UploadStrip({super.key, required this.binId});
  final int binId;

  @override
  ConsumerState<UploadStrip> createState() => _UploadStripState();
}

class _UploadStripState extends ConsumerState<UploadStrip> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final here = [
      for (final u in ref.watch(cloudUploadsProvider).uploads)
        if (u.binId == widget.binId &&
            (isUploadActive(u) || u.stage == UploadStage.paused || u.stage == UploadStage.failed))
          u,
    ];
    if (here.isEmpty) return const SizedBox.shrink();
    final total = here.fold<int>(0, (n, u) => n + u.size);
    final loaded = here.fold<int>(0, (n, u) => n + (u.stage == UploadStage.done ? u.size : u.sent));
    final shown = _all ? here : here.take(8).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: c.surface1,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.uploadCloud, size: 14, color: c.accent),
              const SizedBox(width: 8),
              Text(
                here.length == 1 ? l10n.pgUpHereOne : l10n.pgUpHereN(here.length),
                style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.fg),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatBytes(loaded)} / ${formatBytes(total)}',
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => unawaited(context.push('/uploads')),
                child: Text(
                  l10n.pgUpAll,
                  style: TextStyle(fontSize: MamType.xs, color: c.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              final columns = (box.maxWidth / 228).floor().clamp(1, 12);
              final width = (box.maxWidth - (columns - 1) * 8) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final u in shown)
                    SizedBox(
                      width: width,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: c.cardBg,
                          borderRadius: BorderRadius.circular(MamRadius.card),
                          border: Border.all(
                            color: u.stage == UploadStage.failed ? c.danger.withValues(alpha: 0.5) : c.line,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                if (u.stage == UploadStage.checking)
                                  Icon(LucideIcons.shieldCheck, size: 16, color: c.info)
                                else
                                  uploadKindIcon(context, u.name),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    u.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                                  ),
                                ),
                                UploadRowActions(upload: u),
                              ],
                            ),
                            const SizedBox(height: 6),
                            UploadBar(upload: u),
                            const SizedBox(height: 6),
                            Text(
                              '${uploadStatusText(context, u)} · ${formatBytes(u.size)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                color: u.stage == UploadStage.failed ? c.danger : c.fgFaint,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          if (here.length > 8)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GestureDetector(
                onTap: () => setState(() => _all = !_all),
                child: Text(
                  _all ? l10n.pgUpShowFewer : l10n.pgUpShowAll(here.length),
                  style: TextStyle(fontSize: MamType.xs, color: c.accent),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Tray

/// Upload progress at the bottom right, wherever the user is (except the Uploads page):
/// overall progress, each file with pause / resume / cancel / retry and where it goes. It
/// folds to one line; closing it hides what is listed (running uploads go on).
class UploadTray extends ConsumerStatefulWidget {
  const UploadTray({super.key, required this.location, this.bottom = 36});

  /// The page shown (the tray stays off the Uploads page).
  final String location;
  final double bottom;

  @override
  ConsumerState<UploadTray> createState() => _UploadTrayState();
}

class _UploadTrayState extends ConsumerState<UploadTray> {
  var _collapsed = false;
  final _hidden = <String>{};

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final uploads = ref.watch(cloudUploadsProvider).uploads;
    final listed = [
      for (final u in uploads)
        if (!_hidden.contains(u.id)) u,
    ];
    if (listed.isEmpty || widget.location.startsWith('/uploads')) return const SizedBox.shrink();
    final active = [
      for (final u in listed)
        if (isUploadActive(u) || u.stage == UploadStage.paused) u,
    ];
    final failed = listed.where((u) => u.stage == UploadStage.failed).length;
    final done = listed.where((u) => u.stage == UploadStage.done).length;
    final total = active.fold<int>(0, (n, u) => n + u.size);
    final loaded = active.fold<int>(0, (n, u) => n + (u.stage == UploadStage.checking ? u.size : u.sent));
    final fraction = total > 0 ? loaded / total : 1.0;
    final title = active.isNotEmpty
        ? (active.length == 1 ? l10n.pgUpUploadingOne : l10n.pgUpUploadingN(active.length))
        : failed > 0
        ? (failed == 1 ? l10n.pgUpFailedOne : l10n.pgUpFailedN(failed))
        : (done == 1 ? l10n.pgUpCompleteOne : l10n.pgUpCompleteN(done));
    int order(CloudUpload u) => u.stage == UploadStage.failed
        ? 0
        : isUploadActive(u)
        ? 1
        : u.stage == UploadStage.paused
        ? 2
        : 3;
    final rows = [...listed]..sort((a, b) => order(a).compareTo(order(b)));
    final notifier = ref.read(cloudUploadsProvider.notifier);
    void close() => setState(() {
      _hidden.addAll(uploads.map((u) => u.id));
      if (active.isEmpty) notifier.clearFinished();
    });

    final width = (MediaQuery.sizeOf(context).width - 32).clamp(0.0, 380.0);
    return Positioned(
      right: 16,
      bottom: isDesktopPlatform ? widget.bottom : 80,
      width: width,
      child: Material(
        color: c.surface2,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: 0.5),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MamRadius.card),
          side: BorderSide(color: c.lineStrong),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  if (active.isNotEmpty)
                    MamSpinner(size: 16, color: c.accent)
                  else if (failed > 0)
                    Icon(LucideIcons.alertCircle, size: 16, color: c.danger)
                  else
                    Icon(LucideIcons.checkCircle2, size: 16, color: c.ready),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                        ),
                        if (active.isNotEmpty)
                          Text(
                            '${formatBytes(loaded)} / ${formatBytes(total)} · ${(fraction * 100).round()}%',
                            style: MamType.mono(size: 10, color: c.fgFaint),
                          ),
                      ],
                    ),
                  ),
                  _SmallIcon(
                    icon: _collapsed ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    tooltip: _collapsed ? l10n.pgUpShowList : l10n.pgUpHideList,
                    size: 28,
                    iconSize: 16,
                    onTap: () => setState(() => _collapsed = !_collapsed),
                  ),
                  _SmallIcon(
                    icon: LucideIcons.x,
                    tooltip: active.isNotEmpty ? l10n.pgUpHideContinue : l10n.pgUpClose,
                    size: 28,
                    iconSize: 16,
                    onTap: close,
                  ),
                ],
              ),
            ),
            if (active.isNotEmpty)
              SizedBox(
                height: 2,
                child: Stack(
                  children: [
                    Positioned.fill(child: ColoredBox(color: c.surface4)),
                    FractionallySizedBox(
                      widthFactor: fraction,
                      heightFactor: 1,
                      child: ColoredBox(color: c.accent),
                    ),
                  ],
                ),
              ),
            if (!_collapsed) ...[
              Container(
                constraints: const BoxConstraints(maxHeight: 288),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  children: [for (final u in rows) UploadProgressRow(upload: u)],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: GestureDetector(
                        onTap: () => unawaited(context.push('/uploads')),
                        child: Text(
                          l10n.pgUpViewAll,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.xs, color: c.accent),
                        ),
                      ),
                    ),
                    if (listed.any((u) => !isUploadActive(u) && u.stage != UploadStage.paused))
                      Flexible(
                        child: GestureDetector(
                          onTap: notifier.clearFinished,
                          child: Text(
                            l10n.pgUpClearFinished,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class UploadProgressRow extends StatelessWidget {
  const UploadProgressRow({super.key, required this.upload});
  final CloudUpload upload;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final u = upload;
    final icon = switch (u.stage) {
      UploadStage.done => Icon(LucideIcons.checkCircle2, size: 16, color: c.ready),
      UploadStage.failed => Icon(LucideIcons.alertCircle, size: 16, color: c.danger),
      UploadStage.checking => Icon(LucideIcons.shieldCheck, size: 16, color: c.info),
      _ => uploadKindIcon(context, u.name),
    };
    final note = TextStyle(fontSize: 10, color: u.stage == UploadStage.failed ? c.danger : c.fgFaint);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          icon,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  u.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.sm, color: c.fg),
                ),
                if (isUploadActive(u) || u.stage == UploadStage.paused) ...[
                  const SizedBox(height: 4),
                  UploadBar(upload: u),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        uploadStatusText(context, u),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: note,
                      ),
                    ),
                    if (u.binId != 0) ...[
                      Text('  ·  ', style: note),
                      Flexible(
                        child: GestureDetector(
                          onTap: () => context.go('/library'),
                          child: Tooltip(
                            message: context.l10n.pgUpOpenFolder(u.binName),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.folderOpen, size: 12, color: note.color),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(u.binName, maxLines: 1, overflow: TextOverflow.ellipsis, style: note),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          UploadRowActions(upload: u),
        ],
      ),
    );
  }
}
