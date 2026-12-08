import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/layout/compact_panel.dart';
import '../../../shared/ui/lucide_icons.dart';
import '../../../shared/ui/results/asset_card.dart' show MediaChip;
import '../../../shared/ui/results/library_options.dart' show CardDisplayScope;
import '../../../shared/ui/results/result_cards.dart' show cardLabelHeight, cardLabelHeightShort, formatBytesWeb;
import '../../../shared/ui/strings.dart';
import '../cloud_uploads.dart';

/// Files on their way into [bin] that still show as cards: sending, waiting, paused or failed
/// (`useIncomingUploads`); once sent, the asset itself is listed.
List<CloudUpload> uploadsInto(CloudUploadsState s, int bin) => [
  for (final u in s.uploads)
    if (u.binId == bin &&
        const {
          UploadStage.queued,
          UploadStage.preparing,
          UploadStage.sending,
          UploadStage.paused,
          UploadStage.failed,
        }.contains(u.stage))
      u,
];

/// A file uploading into the open folder, as a card at the start of its grid (`UploadCard`):
/// the percentage over the picture, pause / resume and cancel, the bar along the bottom.
class UploadGridCard extends ConsumerWidget {
  const UploadGridCard({super.key, required this.upload, required this.showLabel});

  final CloudUpload upload;
  final bool showLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final u = upload;
    final uploads = ref.read(cloudUploadsProvider.notifier);
    final failed = u.stage == UploadStage.failed;
    final paused = u.stage == UploadStage.paused;
    final pct = (u.fraction * 100).round();
    final kind = _kindIcon(u.name);
    final details = CardDisplayScope.of(context).details;
    final sizeLabel = Text(
      u.stage == UploadStage.sending || paused
          ? '${formatBytesWeb(u.sent)} / ${formatBytesWeb(u.size)}'
          : formatBytesWeb(u.size),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: MamType.mono(size: MamType.xs, color: c.fgFaint),
    );
    Widget chip(IconData icon, String tip, VoidCallback onTap) => Tooltip(
      message: tip,
      child: GestureDetector(
        onTap: onTap,
        child: MediaChip(child: SizedBox.square(dimension: 18, child: Icon(icon, size: 14, color: Colors.white))),
      ),
    );
    const white = TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500);
    final Widget middle = failed
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.alertCircle, size: 20, color: c.danger),
              const SizedBox(height: 4),
              Text(tr.browseUploadFailed, style: white.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              GestureDetector(
                onTap: () => uploads.resume(u.id),
                child: Container(
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.rotateCcw, size: 12, color: Colors.black),
                      const SizedBox(width: 4),
                      Text(l10n.retry, style: const TextStyle(color: Colors.black, fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ],
          )
        : paused
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.pause, size: 20, color: Colors.white),
              const SizedBox(height: 4),
              Text(tr.browsePaused, style: white),
            ],
          )
        : u.stage == UploadStage.sending
        ? Text(
            '$pct%',
            style: MamType.mono(size: 24, color: Colors.white, weight: FontWeight.w600),
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(tr.browseWaiting, style: white),
            ],
          );
    return Semantics(
      label: u.name,
      child: Container(
        decoration: BoxDecoration(
          color: c.cardBg,
          borderRadius: BorderRadius.circular(MamRadius.card),
          border: Border.all(color: failed ? c.danger.withValues(alpha: 0.6) : c.line),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(MamRadius.card - 1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: c.surface3,
                      child: Center(child: Icon(kind, size: 32, color: c.fg.withValues(alpha: 0.5))),
                    ),
                    ColoredBox(color: Colors.black.withValues(alpha: failed ? 0.65 : 0.45)),
                    Center(child: FittedBox(fit: BoxFit.scaleDown, child: middle)),
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: Row(
                        children: [
                          if (u.stage == UploadStage.sending) ...[
                            chip(LucideIcons.pause, tr.browsePause, () => uploads.pause(u.id)),
                            const SizedBox(width: 4),
                          ],
                          if (paused) ...[
                            chip(LucideIcons.play, tr.browseResume, () => uploads.resume(u.id)),
                            const SizedBox(width: 4),
                          ],
                          failed
                              ? chip(LucideIcons.x, tr.browseRemoveFromTheList, () => uploads.remove(u.id))
                              : chip(LucideIcons.x, l10n.cancel, () => uploads.cancel(u.id)),
                        ],
                      ),
                    ),
                    PositionedDirectional(
                      start: 6,
                      bottom: 10,
                      child: MediaChip(child: Icon(kind, size: 12, color: Colors.white)),
                    ),
                    // Progress along the bottom edge of the picture.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 4,
                      child: u.stage == UploadStage.sending || paused || failed
                          ? LinearProgressIndicator(
                              value: failed ? 1 : u.fraction,
                              minHeight: 4,
                              color: failed ? c.danger : (paused ? c.warn : c.accent),
                              backgroundColor: Colors.black.withValues(alpha: 0.4),
                            )
                          : LinearProgressIndicator(
                              minHeight: 4,
                              color: c.info,
                              backgroundColor: Colors.black.withValues(alpha: 0.4),
                            ),
                    ),
                  ],
                ),
              ),
              if (showLabel)
                SizedBox(
                  // The grid's row height: without the facts line under Library options.
                  height: details ? cardLabelHeight : cardLabelHeightShort,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: failed ? c.danger : (paused ? c.warn : c.accent),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                u.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: MamType.sm,
                                  fontWeight: FontWeight.w500,
                                  color: c.fg,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (details) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  failed ? (u.error ?? tr.browseUploadFailed) : _status(u),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: MamType.xs, color: failed ? c.danger : c.fgFaint),
                                ),
                              ),
                              if (CompactPanelHost.active(context)) Flexible(child: sizeLabel) else sizeLabel,
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String _status(CloudUpload u) => switch (u.stage) {
    UploadStage.sending => u.remaining == null ? tr.browseUploading : tr.browseUploadingLeft(_left(u.remaining!)),
    UploadStage.paused => tr.browsePaused,
    _ => tr.browseWaiting,
  };

  static String _left(Duration d) =>
      d.inMinutes >= 1 ? '${d.inMinutes} min' : '${d.inSeconds.clamp(1, 59)} s';

  static IconData _kindIcon(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    if (const {'mp4', 'mov', 'mxf', 'avi', 'mkv', 'm4v', 'webm', 'mts'}.contains(ext)) return LucideIcons.film;
    if (const {'jpg', 'jpeg', 'png', 'gif', 'tif', 'tiff', 'heic', 'webp', 'raw', 'dng'}.contains(ext)) {
      return LucideIcons.image;
    }
    if (const {'wav', 'mp3', 'aac', 'm4a', 'flac', 'aif', 'aiff'}.contains(ext)) return LucideIcons.music;
    return LucideIcons.fileText;
  }
}
