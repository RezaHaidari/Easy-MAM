import 'dart:async';
import 'dart:io';

import '../../shared/ui/strings.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../domain/services/media_player.dart';
import '../../shared/ui/results/result_asset.dart' show smpte;
import '../../shared/ui/ui.dart';
import 'cloud_account.dart';
import 'cloud_asset_details.dart';
import 'cloud_asset_viewers.dart' show isPublicMediaUrl;
import 'cloud_downloads.dart';
import 'cloud_results.dart' show CloudPicture;
import 'widgets/cloud_marks.dart' show MarkBar;
import 'widgets/mark_owner.dart';

/// The player of the asset on screen in a preview, so its Trims tab adds marks at the
/// playhead.
final cloudPreviewPlayerProvider = NotifierProvider<_PreviewPlayer, (int, MediaPlayer)?>(_PreviewPlayer.new);

class _PreviewPlayer extends Notifier<(int, MediaPlayer)?> {
  @override
  (int, MediaPlayer)? build() => null;
  VoidCallback register(int assetId, MediaPlayer player) {
    final scope = ref;
    state = (assetId, player);
    return () => scheduleMicrotask(() {
      if (scope.mounted && state?.$2 == player) state = null;
    });
  }
}

/// The one place the result views show a cloud asset's media (the web's `AssetMedia`): the
/// player with its control bar for video and audio, a zoomable picture for photos, the
/// system's Quick Look for documents. The player itself is the app's current one.
class CloudAssetMedia extends ConsumerStatefulWidget {
  const CloudAssetMedia({super.key, required this.asset, this.autoPlay = false, this.startAt});

  final CloudAsset asset;
  final bool autoPlay;
  final double? startAt;

  @override
  ConsumerState<CloudAssetMedia> createState() => _CloudAssetMediaState();
}

class _CloudAssetMediaState extends ConsumerState<CloudAssetMedia> {
  MediaPlayer? _player;
  VoidCallback? _unregister;
  var _busy = false;

  String? _source(CloudAsset asset) {
    final client = ref.read(cloudClientProvider);
    if (asset.hlsUrls.isNotEmpty) return client.absolute(asset.hlsUrls.first);
    final proxy = asset.proxyUrl;
    if (proxy == null) return null;
    final url = client.absolute(proxy);
    return isPublicMediaUrl(url, client.server) ? url : null;
  }

  @override
  void initState() {
    super.initState();
    final a = widget.asset;
    final url = a.ready && (a.isVideo || a.kind == CloudMediaKind.audio) ? _source(a) : null;
    if (url != null) {
      final client = ref.read(cloudClientProvider);
      final player = _player = ref.read(mediaPlayerFactoryProvider)();
      unawaited(() async {
        await player.openUrl(url, headers: client.mediaHeaders(url));
        if (!mounted) return;
        if (widget.startAt != null) await player.seek(Duration(milliseconds: (widget.startAt! * 1000).round()));
        if (mounted && widget.autoPlay) await player.play();
      }());
      if (!widget.autoPlay) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _unregister = ref.read(cloudPreviewPlayerProvider.notifier).register(widget.asset.id, player);
        });
      }
    }
  }

  @override
  void dispose() {
    final player = _player;
    _unregister?.call();
    if (player != null) unawaited(player.dispose());
    super.dispose();
  }

  Future<void> _quickLook() async {
    setState(() => _busy = true);
    try {
      final path = await ref.read(cloudDownloadsProvider.notifier).fetchForPreview(widget.asset);
      await ref.read(platformServicesProvider).quickLook([path]);
    } on CloudException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } on FileSystemException {
      // Nothing to show.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.asset;
    final player = _player;
    if (!a.ready) {
      return Center(
        child: Text(
          tr.libProcessing,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: MamType.sm),
        ),
      );
    }
    if (player != null) {
      return MarkBar(
        owner: CloudMarkOwner(a.id),
        player: player,
        fps: a.fps,
        duration: a.durationSec,
        audio: a.kind == CloudMediaKind.audio,
        fileName: a.name,
        onRetry: () async {
          final asset = await ref.read(cloudApiProvider).asset(a.id);
          if (!mounted) return;
          final url = _source(asset);
          if (url == null) throw CloudException(tr.assetPreviewUnavailable);
          await player.openUrl(url, headers: ref.read(cloudClientProvider).mediaHeaders(url));
        },
      );
    }
    if (a.kind == CloudMediaKind.other) {
      return Stack(
        fit: StackFit.expand,
        children: [
          CloudPicture(asset: a, fit: BoxFit.contain, width: 1200),
          Positioned(
            right: 12,
            bottom: 12,
            child: MamButton(
              icon: LucideIcons.eye,
              label: tr.libQuickLook2,
              size: MamButtonSize.sm,
              onPressed: _busy ? null : () => unawaited(_quickLook()),
            ),
          ),
        ],
      );
    }
    return InteractiveViewer(
      maxScale: 8,
      child: CloudPicture(asset: a, fit: BoxFit.contain, width: 2048),
    );
  }
}

/// Markers and trims in the preview (`preview/preview-marks.tsx`): click one to play from
/// it; right-click (or …) for its actions. Adding takes the time at the playhead.
class CloudPreviewMarks extends ConsumerStatefulWidget {
  const CloudPreviewMarks({super.key, required this.asset});
  final CloudAsset asset;

  @override
  ConsumerState<CloudPreviewMarks> createState() => _CloudPreviewMarksState();
}

class _CloudPreviewMarksState extends ConsumerState<CloudPreviewMarks> {
  double? _in;

  MediaPlayer? get _player {
    final p = ref.read(cloudPreviewPlayerProvider);
    return p != null && p.$1 == widget.asset.id ? p.$2 : null;
  }

  double get _now => (_player?.position.inMilliseconds ?? 0) / 1000;
  double get _fps => widget.asset.fps;

  void _seek(CloudMark m) => unawaited(_player?.seek(Duration(milliseconds: (m.start * 1000).round())));

  Future<void> _add({required bool marker}) async {
    final at = _now;
    if (!marker && _in == null) {
      setState(() => _in = at);
      return;
    }
    final name = await promptText(
      context,
      title: marker ? tr.libAddMarker : tr.libNameTheTrim,
      hint: tr.libName,
      confirmLabel: tr.libAdd,
    );
    if (name == null || !mounted) return;
    final mark = marker
        ? CloudMark(id: 0, name: name.isEmpty ? tr.libMarker : name, start: at, marker: true)
        : CloudMark(
            id: 0,
            name: name.isEmpty ? tr.libTrim : name,
            start: _in! < at ? _in! : at,
            end: _in! < at ? at : _in!,
          );
    setState(() => _in = null);
    final error = await ref.read(cloudAssetDetailsProvider(widget.asset.id).notifier).saveMark(mark);
    if (error != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }

  List<MamMenuEntry> _menu(CloudMark m) => [
    MamMenuItem(label: tr.libPlayFromHere, icon: LucideIcons.play, onSelect: () => _seek(m)),
    MamMenuItem(
      label: tr.libRename,
      icon: LucideIcons.pencil,
      onSelect: () async {
        final name = await promptText(context, title: tr.libRename, initial: m.name, confirmLabel: tr.libRename);
        if (name == null || name.isEmpty || !mounted) return;
        await ref
            .read(cloudAssetDetailsProvider(widget.asset.id).notifier)
            .saveMark(
              CloudMark(id: m.id, name: name, start: m.start, end: m.end, description: m.description, marker: m.marker),
            );
      },
    ),
    MamMenuItem(
      label: tr.libCopyTimecode,
      icon: LucideIcons.copy,
      onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: smpte(m.start, _fps)))),
    ),
    const MamMenuSeparator(),
    MamMenuItem(
      label: tr.libDelete,
      icon: LucideIcons.trash2,
      danger: true,
      onSelect: () => unawaited(ref.read(cloudAssetDetailsProvider(widget.asset.id).notifier).deleteMark(m)),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final marks = ref.watch(cloudAssetDetailsProvider(widget.asset.id).select((d) => d.marks));
    final sorted = [...?marks.value]..sort((a, b) => a.start.compareTo(b.start));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: c.surface1,
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: tr.libAddAMarkerAtThePlayhead,
                  child: _IconLabelButton(
                    icon: LucideIcons.bookmark,
                    iconColor: c.warn,
                    label: tr.libAddMarker,
                    onTap: () => unawaited(_add(marker: true)),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Tooltip(
                  message: _in == null ? tr.libSetTheInPointHereI : tr.libSetTheOutPointHereAnd,
                  child: _IconLabelButton(
                    icon: LucideIcons.scissors,
                    iconColor: c.typeVideo,
                    label: _in == null ? tr.libStartTrim : tr.libEndTrim,
                    onTap: () => unawaited(_add(marker: false)),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: marks.loading && sorted.isEmpty
              ? const Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 1.5)))
              : sorted.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
                  child: Text(
                    tr.libNoMarkersOrTrimsYetUse,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                  ),
                )
              : ListView.separated(
                  itemCount: sorted.length,
                  separatorBuilder: (_, _) => Divider(height: 1, color: c.line.withValues(alpha: 0.6)),
                  itemBuilder: (context, i) => _MarkRow(
                    mark: sorted[i],
                    fps: _fps,
                    onPlay: () => _seek(sorted[i]),
                    menu: () => _menu(sorted[i]),
                  ),
                ),
        ),
      ],
    );
  }
}

class _IconLabelButton extends StatelessWidget {
  const _IconLabelButton({required this.icon, required this.iconColor, required this.label, required this.onTap});
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 24,
        decoration: BoxDecoration(color: c.controlBg, borderRadius: BorderRadius.circular(6), boxShadow: c.controlEdge),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.controlFg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarkRow extends StatefulWidget {
  const _MarkRow({required this.mark, required this.fps, required this.onPlay, required this.menu});
  final CloudMark mark;
  final double fps;
  final VoidCallback onPlay;
  final List<MamMenuEntry> Function() menu;

  @override
  State<_MarkRow> createState() => _MarkRowState();
}

class _MarkRowState extends State<_MarkRow> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final m = widget.mark;
    return MamContextMenu(
      items: widget.menu,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPlay,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 6, 6),
            color: _hover ? c.surface4 : null,
            child: Row(
              children: [
                Icon(
                  m.marker ? LucideIcons.bookmark : LucideIcons.scissors,
                  size: 14,
                  color: m.marker ? c.warn : c.typeVideo,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, color: c.fg),
                      ),
                      if (m.description.isNotEmpty)
                        Text(
                          m.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      smpte(m.start, widget.fps),
                      style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                    ),
                    if (!m.marker)
                      Text(
                        smpte(m.duration, widget.fps),
                        style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                      ),
                  ],
                ),
                const SizedBox(width: 10),
                Opacity(
                  opacity: _hover ? 1 : 0,
                  child: Icon(LucideIcons.play, size: 14, color: c.fgFaint),
                ),
                const SizedBox(width: 4),
                Opacity(
                  opacity: _hover ? 1 : 0,
                  child: Builder(
                    builder: (b) => GestureDetector(
                      onTap: () => unawaited(showMamMenuAt(b, entries: widget.menu(), alignEnd: true)),
                      child: SizedBox.square(
                        dimension: 24,
                        child: Icon(LucideIcons.moreHorizontal, size: 16, color: c.fgFaint),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
