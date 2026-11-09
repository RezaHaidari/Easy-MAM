import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../domain/services/media_player.dart';
import '../../../shared/ui/ui.dart';
import '../cloud_account.dart';
import 'cloud_widgets.dart';

/// The files that belong with an asset (captions, parts …) and its caption lines, which
/// follow the player and play from a line when clicked.
class CollectionPanel extends ConsumerStatefulWidget {
  const CollectionPanel({super.key, required this.assetId, this.player});

  final int assetId;
  final MediaPlayer? player;

  @override
  ConsumerState<CollectionPanel> createState() => _CollectionPanelState();
}

class _CollectionPanelState extends ConsumerState<CollectionPanel> {
  List<CloudAsset>? _files;
  List<CaptionTrack> _tracks = const [];
  int _track = 0;
  String? _error;
  StreamSubscription<Duration>? _position;
  double _now = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _position = widget.player?.positionStream.listen((p) {
      final t = p.inMilliseconds / 1000;
      if (mounted && (t - _now).abs() > 0.2) setState(() => _now = t);
    });
  }

  @override
  void dispose() {
    unawaited(_position?.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    final api = ref.read(cloudApiProvider);
    String? error;
    Future<T> attempt<T>(Future<T> Function() read, T fallback) async {
      try {
        return await read();
      } on CloudException catch (e) {
        error ??= e.message;
        return fallback;
      }
    }

    final files = await attempt(() => api.collection(widget.assetId), const <CloudAsset>[]);
    final tracks = await attempt(() => api.captions(widget.assetId), const <CaptionTrack>[]);
    if (!mounted) return;
    setState(() {
      _files = files;
      _tracks = tracks;
      _track = _track.clamp(0, tracks.isEmpty ? 0 : tracks.length - 1);
      _error = error;
    });
  }

  Future<void> _setClosedCaption(CloudAsset file, bool on) async {
    try {
      await ref.read(cloudApiProvider).setClosedCaption(file.id, on);
    } on CloudException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final theme = Theme.of(context);
    final files = _files;
    if (files == null) return const Center(child: CircularProgressIndicator());
    final cues = _tracks.isEmpty ? const <({double start, double end, String text})>[] : _tracks[_track].cues;
    return ListView(
      padding: const EdgeInsets.all(Gap.md),
      children: [
        if (_error != null) Text(_error!, style: TextStyle(color: c.danger)),
        if (files.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.lg),
            child: Text(l10n.collectionEmpty, style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint)),
          ),
        for (final f in files)
          ContextMenuRegion<bool>(
            title: f.name,
            items: (_) => [
              NativeMenuItem(value: true, icon: Icons.closed_caption_outlined, label: l10n.collectionMakeCC),
              NativeMenuItem(value: false, icon: Icons.subtitles_outlined, label: l10n.collectionMakeSubtitle),
            ],
            onSelected: (on) => unawaited(_setClosedCaption(f, on)),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(width: 56, height: 32, child: CloudThumbnail(asset: f, width: 120)),
              ),
              title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                [if (f.format.isNotEmpty) f.format, if (f.size > 0) formatBytes(f.size)].join(' · '),
                style: MamType.mono(size: MamType.xs, color: c.fgFaint),
              ),
              onTap: () => unawaited(context.push('/cloud/asset/${f.id}', extra: f)),
            ),
          ),
        if (cues.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Text(l10n.collectionCaptions, style: MamType.label(context)),
              const Spacer(),
              if (_tracks.length > 1)
                MamSegmented<int>(
                  dense: true,
                  segments: [for (var i = 0; i < _tracks.length; i++) MamSegment(value: i, label: '${i + 1}')],
                  selected: _track,
                  onChanged: (i) => setState(() => _track = i),
                ),
            ],
          ),
          const SizedBox(height: Gap.sm),
          for (final cue in cues)
            Builder(
              builder: (context) {
                final current = _now >= cue.start && _now < cue.end;
                return InkWell(
                  borderRadius: BorderRadius.circular(MamRadius.button),
                  onTap: widget.player == null
                      ? null
                      : () => unawaited(widget.player!.seek(Duration(milliseconds: (cue.start * 1000).round()))),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: current ? c.hit : Colors.transparent,
                      borderRadius: BorderRadius.circular(MamRadius.button),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 64,
                          child: Text(formatClock(cue.start), style: MamType.mono(size: 11, color: c.fgFaint)),
                        ),
                        Expanded(
                          child: Text(
                            cue.text,
                            style: theme.textTheme.bodyMedium?.copyWith(color: current ? c.hitFg : c.fg),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ],
    );
  }
}

/// Earlier and later versions of an asset; one opens it.
class VersionsPanel extends ConsumerStatefulWidget {
  const VersionsPanel({super.key, required this.assetId});

  final int assetId;

  @override
  ConsumerState<VersionsPanel> createState() => _VersionsPanelState();
}

class _VersionsPanelState extends ConsumerState<VersionsPanel> {
  List<CloudAsset>? _versions;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final v = await ref.read(cloudApiProvider).versions(widget.assetId);
      if (mounted) setState(() => _versions = v);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final versions = _versions;
    if (_error != null) {
      return Center(
        child: Text(_error!, style: TextStyle(color: c.danger)),
      );
    }
    if (versions == null) return const Center(child: CircularProgressIndicator());
    if (versions.isEmpty) {
      return Center(
        child: Text(l10n.versionsEmpty, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.fgFaint)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(Gap.md),
      itemCount: versions.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: c.line),
      itemBuilder: (context, i) {
        final v = versions[i];
        final current = v.id == widget.assetId;
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(width: 56, height: 32, child: CloudThumbnail(asset: v, width: 120)),
          ),
          title: Text(v.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [
              if (current) l10n.versionCurrent,
              if (v.created != null) MaterialLocalizations.of(context).formatMediumDate(v.created!.toLocal()),
              'ID ${v.id}',
            ].join(' · '),
            style: MamType.mono(size: MamType.xs, color: c.fgFaint),
          ),
          onTap: current ? null : () => unawaited(context.push('/cloud/asset/${v.id}', extra: v)),
        );
      },
    );
  }
}
