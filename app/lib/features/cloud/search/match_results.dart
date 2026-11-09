import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../domain/services/media_player.dart';
import '../../../platform/export_file.dart';
import '../../../shared/ui/ui.dart';
import '../cloud_account.dart';
import '../widgets/cloud_widgets.dart';
import 'compare_timeline.dart';
import 'media_search.dart';

const _thresholds = [50, 60, 70, 80, 90];

String _clock(double s) {
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = (s % 60).round();
  String two(int v) => '$v'.padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
}

/// A score as a short bar and a number, coloured by strength.
class _Score extends StatelessWidget {
  const _Score({required this.value});
  final int value;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 6,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: c.surface4, borderRadius: BorderRadius.circular(3)),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: (value / 100).clamp(0, 1),
            child: Container(color: qualityColor(context, value)),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '$value%',
          style: MamType.mono(size: MamType.xs, weight: FontWeight.w600, color: c.fg),
        ),
      ],
    );
  }
}

/// One side's player: the library asset or a searched clip, cued at a moment.
class _SidePlayer {
  _SidePlayer(this.player);
  final MediaPlayer player;
  CompareSide get side => CompareSide(
    time: () => player.position.inMilliseconds / 1000,
    seek: (s) => unawaited(player.seek(Duration(milliseconds: (s * 1000).round()))),
    play: () => unawaited(player.play()),
    pause: () => unawaited(player.pause()),
    duration: () => player.duration == Duration.zero ? null : player.duration.inMilliseconds / 1000,
  );
}

/// Results of a find by media: the assets that match, and a side-by-side check of each match.
class MatchResults extends ConsumerStatefulWidget {
  const MatchResults({super.key});

  @override
  ConsumerState<MatchResults> createState() => _MatchResultsState();
}

class _MatchResultsState extends ConsumerState<MatchResults> {
  (int, String)? _pick;
  _SidePlayer? _lib;
  int? _libAsset;
  _SidePlayer? _src;
  Object? _srcOrigin;

  @override
  void dispose() {
    unawaited(_lib?.player.dispose());
    unawaited(_src?.player.dispose());
    super.dispose();
  }

  CloudClient get _client => ref.read(cloudClientProvider);

  /// The library player, opened on [asset] (its preview).
  Future<void> _openLib(CloudAsset asset) async {
    if (_libAsset == asset.id) return;
    _libAsset = asset.id;
    final old = _lib;
    _lib = null;
    unawaited(old?.player.dispose());
    var a = asset;
    if (a.hlsUrls.isEmpty) {
      try {
        a = await ref.read(cloudApiProvider).asset(asset.id);
      } on CloudException {
        return;
      }
    }
    if (!mounted || _libAsset != asset.id || a.hlsUrls.isEmpty) return;
    final url = _client.absolute(a.hlsUrls.first);
    final player = ref.read(mediaPlayerFactoryProvider)();
    await player.openUrl(url, headers: _client.mediaHeaders(url));
    await player.pause();
    if (!mounted || _libAsset != asset.id) {
      unawaited(player.dispose());
      return;
    }
    setState(() => _lib = _SidePlayer(player));
  }

  /// The searched media's player (a clip from disk, or a library asset).
  Future<void> _openSource(MediaOrigin origin) async {
    if (identical(_srcOrigin, origin)) return;
    _srcOrigin = origin;
    final old = _src;
    _src = null;
    unawaited(old?.player.dispose());
    final player = ref.read(mediaPlayerFactoryProvider)();
    switch (origin) {
      case FileOrigin(:final file, :final isImage):
        if (isImage) {
          unawaited(player.dispose());
          return;
        }
        await player.open(file.path);
      case AssetOrigin(:final assetId):
        try {
          final a = await ref.read(cloudApiProvider).asset(assetId);
          if (a.hlsUrls.isEmpty) throw const CloudException('No preview');
          final url = _client.absolute(a.hlsUrls.first);
          await player.openUrl(url, headers: _client.mediaHeaders(url));
        } on CloudException {
          unawaited(player.dispose());
          return;
        }
    }
    await player.pause();
    await player.setVolume(0);
    if (!mounted || !identical(_srcOrigin, origin)) {
      unawaited(player.dispose());
      return;
    }
    setState(() => _src = _SidePlayer(player));
  }

  Future<void> _newSearch() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Media',
          extensions: ['jpg', 'jpeg', 'png', 'heic', 'webp', 'mp4', 'mov', 'm4v', 'mxf', 'mkv', 'wav', 'mp3'],
          uniformTypeIdentifiers: ['public.image', 'public.movie', 'public.audio'],
        ),
      ],
    );
    if (file == null) return;
    setState(() => _pick = null);
    final m = ref.read(mediaSearchProvider);
    unawaited(ref.read(mediaSearchProvider.notifier).byFile(File(file.path), minimumMatch: m.minimumMatch));
  }

  Future<void> _logMatch(MatchedAsset current, MatchSegment segment, String source) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(cloudApiProvider)
          .addMark(
            current.asset.id,
            CloudMark(
              id: 0,
              name: l10n.searchMatchMarkName(source),
              description: l10n.searchMatchPercent(segment.score),
              start: segment.libStart,
              end: segment.libEnd,
              marker: !(segment.libEnd > segment.libStart),
            ),
          );
      messenger.showSnackBar(SnackBar(content: Text(l10n.searchMatchLogged(current.asset.name))));
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.searchCouldNotAddMarker} ${e.message}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final m = ref.watch(mediaSearchProvider);
    final search = ref.read(mediaSearchProvider.notifier);
    final visual = m.engine == MediaEngine.visual;
    final list = m.items;
    final sum = summarizeMatches(list);
    final current = list.where((x) => x.asset.id == _pick?.$1).firstOrNull ?? list.firstOrNull;
    final segment = current?.segments.where((s) => s.key == _pick?.$2).firstOrNull ?? current?.segments.firstOrNull;
    final origin = m.origin;
    final srcAt = segment == null || origin == null
        ? 0.0
        : (origin is AssetOrigin ? origin.start ?? 0.0 : 0.0) + (segment.srcStart ?? 0.0);
    final fps = current?.asset.fps ?? 25;
    if (current != null) unawaited(_openLib(current.asset));
    if (origin != null) unawaited(_openSource(origin));

    final header = Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(visual ? LucideIcons.scanFace : LucideIcons.scanLine, size: 20, color: c.accent),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.source.isEmpty
                                ? l10n.searchFindByMedia
                                : visual
                                ? l10n.searchScenesLike(m.source)
                                : l10n.searchAssetsContaining(m.source),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                          ),
                          Text(
                            visual ? l10n.searchVisualSimilarity : l10n.searchFingerprintMatch,
                            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (m.stage != MediaStage.idle)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.searchMinimumMatch,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                      ),
                      const SizedBox(width: 6),
                      MamMenuButton<int>(
                        tooltip: l10n.searchMinimumMatch,
                        enabled: !m.busy,
                        onSelected: (v) {
                          setState(() => _pick = null);
                          unawaited(search.rerun(v));
                        },
                        itemBuilder: (context) => [
                          for (final v in ({..._thresholds, m.minimumMatch}.toList()..sort()))
                            NativeMenuItem(value: v, checked: v == m.minimumMatch, label: '$v%'),
                        ],
                        child: Container(
                          width: 80,
                          height: 24,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: c.surface3,
                            borderRadius: BorderRadius.circular(MamRadius.control),
                            border: Border.all(color: c.lineStrong),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${m.minimumMatch}%',
                                  style: TextStyle(fontSize: MamType.sm, color: c.fg),
                                ),
                              ),
                              Icon(LucideIcons.chevronDown, size: 12, color: c.fgFaint),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                if (m.busy)
                  MamButton(icon: LucideIcons.x, label: l10n.cancel, onPressed: search.cancel)
                else ...[
                  MamMenuButton<String>(
                    tooltip: l10n.searchExport,
                    enabled: list.isNotEmpty,
                    onSelected: (kind) => unawaited(
                      kind == 'csv'
                          ? exportTextFile(context, 'matches.csv', matchesCsv(list))
                          : exportTextFile(
                              context,
                              'matches.json',
                              const JsonEncoder.withIndent('  ').convert({
                                'source': m.source,
                                'engine': m.engine.name,
                                'minimumMatch': m.minimumMatch,
                                'matches': matchRows(list),
                              }),
                            ),
                    ),
                    itemBuilder: (context) => [
                      NativeMenuItem(value: 'csv', icon: LucideIcons.fileSpreadsheet, label: l10n.searchCsv),
                      NativeMenuItem(value: 'json', icon: LucideIcons.fileJson, label: 'JSON'),
                    ],
                    child: IgnorePointer(
                      child: MamButton(
                        icon: LucideIcons.download,
                        label: l10n.searchExport,
                        onPressed: list.isEmpty ? null : () {},
                      ),
                    ),
                  ),
                  MamButton(
                    icon: LucideIcons.upload,
                    label: l10n.searchNewSearch,
                    onPressed: () => unawaited(_newSearch()),
                  ),
                ],
                MamButton(
                  icon: LucideIcons.arrowLeft,
                  label: l10n.back,
                  variant: MamButtonVariant.ghost,
                  onPressed: () => context.canPop() ? context.pop() : context.go('/search'),
                ),
              ],
            ),
          ),
          if (list.isNotEmpty)
            Container(
              key: const ValueKey('match-summary'),
              decoration: BoxDecoration(
                color: c.surface1,
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final cells = [
                    (l10n.searchAssets, '${sum.assets}'),
                    (l10n.searchMatches, '${sum.segments}'),
                    (l10n.searchMatchedTime, _clock(sum.matchedTime)),
                    (
                      visual ? l10n.searchAverageSimilarity : l10n.searchAverageMatch,
                      '${sum.average.toStringAsFixed(0)}%',
                    ),
                    (l10n.searchStrongMatches, '${sum.strong}'),
                  ];
                  final cols = box.maxWidth >= 640 ? 5 : 2;
                  final w = box.maxWidth / cols;
                  return Wrap(
                    children: [
                      for (final (i, (label, value)) in cells.indexed)
                        Container(
                          width: w,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            border: i > 0 && cols == 5 ? Border(left: BorderSide(color: c.line)) : null,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(label, style: MamType.label(context)),
                              Text(
                                value,
                                style: MamType.mono(size: MamType.md, weight: FontWeight.w600, color: c.fg),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );

    Widget page(Widget body) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(child: body),
      ],
    );

    if (m.busy) {
      return page(
        Center(
          child: Container(
            width: 384,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: c.surface1,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.accent)),
                const SizedBox(height: 12),
                Text(
                  m.stage == MediaStage.uploading
                      ? l10n.searchUploadingClip
                      : visual
                      ? l10n.searchComparingPictures
                      : l10n.searchListeningLooking,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.searchKeepWorking,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (m.stage == MediaStage.failed) {
      return page(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.alertTriangle, size: 32, color: c.danger),
                const SizedBox(height: 12),
                Text(
                  l10n.searchMediaSearchFailed,
                  style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                ),
                const SizedBox(height: 4),
                Text(
                  m.error ?? '',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (list.isEmpty || current == null || segment == null) {
      return page(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.scanLine, size: 32, color: c.fgFaint),
                const SizedBox(height: 8),
                Text(
                  m.stage == MediaStage.done ? l10n.searchNoMatches : l10n.searchNothingSearchedYet,
                  style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 384),
                  child: Text(
                    m.stage == MediaStage.done
                        ? (visual ? l10n.searchTryAnotherPicture : l10n.searchLowerMinimum)
                        : l10n.searchDropAClip,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                  ),
                ),
                if (m.stage == MediaStage.done && m.minimumMatch > 50) ...[
                  const SizedBox(height: 8),
                  MamButton(
                    label: l10n.searchAgainAt(m.minimumMatch - 10),
                    onPressed: () => unawaited(search.rerun(m.minimumMatch - 10)),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final phone = width < 768;
    final twoUp = origin != null && !phone;
    void select(MatchedAsset a, [MatchSegment? s]) => setState(() => _pick = (a.asset.id, (s ?? a.segments.first).key));
    void open(double at) =>
        unawaited(context.push('/cloud/asset/${current.asset.id}?t=${at.toStringAsFixed(3)}', extra: current.asset));

    final aside = Container(
      width: phone ? null : 320,
      constraints: phone ? const BoxConstraints(maxHeight: 256) : null,
      decoration: BoxDecoration(
        border: phone ? Border(bottom: BorderSide(color: c.line)) : Border(right: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Text(l10n.searchNAssets(list.length), style: MamType.label(context)),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: phone,
              children: [
                for (final x in list)
                  Material(
                    color: x == current ? c.surfaceSel : Colors.transparent,
                    child: InkWell(
                      hoverColor: c.surface4,
                      onTap: () => select(x),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: c.line)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 80,
                              height: 44,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: c.surface3,
                                borderRadius: BorderRadius.circular(MamRadius.control),
                              ),
                              child: CloudThumbnail(asset: x.asset),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    x.asset.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      _Score(value: x.best),
                                      const SizedBox(width: 8),
                                      Text(
                                        l10n.searchNMatches(x.segments.length),
                                        style: TextStyle(fontSize: 10, color: c.fgFaint),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    final q = quality(segment.score);
    final tc = MamType.mono(size: MamType.xs, color: c.fgMuted);
    Widget figure(String caption, String? time, Widget media) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
              ),
            ),
            if (time != null) Text(time, style: tc),
          ],
        ),
        const SizedBox(height: 4),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(10)),
            child: media,
          ),
        ),
      ],
    );
    final sourceMedia = switch (origin) {
      FileOrigin(:final file, :final isImage) when isImage => Image.file(file, fit: BoxFit.contain),
      _ =>
        _src == null ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) : _src!.player.buildView(context),
    };
    final libMedia = current.asset.isVideo || current.asset.kind == CloudMediaKind.audio
        ? (_lib == null
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : _lib!.player.buildView(context))
        : CloudThumbnail(asset: current.asset, fit: BoxFit.contain);
    final compare = ListView(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Pill(
                label:
                    '${segment.score}% · ${switch (q) {
                      MatchQuality.strong => l10n.searchStrong,
                      MatchQuality.good => l10n.searchGood,
                      MatchQuality.weak => l10n.searchWeak,
                    }}',
                color: qualityColor(context, segment.score),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      current.asset.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                    ),
                    Text(
                      key: const ValueKey('match-asset-facts'),
                      [
                        if (current.asset.width > 0) '${current.asset.width}×${current.asset.height}',
                        if (current.asset.format.isNotEmpty) current.asset.format,
                        if (current.asset.durationSec > 0) formatClock(current.asset.durationSec),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MamType.mono(size: 10, color: c.fgFaint),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  runSpacing: 4,
                  spacing: 4,
                  children: [
                    MamButton(
                      icon: LucideIcons.externalLink,
                      label: l10n.searchOpen,
                      size: MamButtonSize.sm,
                      tooltip: l10n.searchOpenAtMoment,
                      onPressed: () => open(segment.libStart),
                    ),
                    if ((current.asset.binId ?? 0) > 0)
                      MamButton(
                        icon: LucideIcons.folderOpen,
                        label: l10n.searchShowInFolder,
                        size: MamButtonSize.sm,
                        variant: MamButtonVariant.ghost,
                        onPressed: () => context.go('/cloud?bin=${current.asset.binId}'),
                      ),
                    MamButton(
                      icon: LucideIcons.bookmark,
                      label: l10n.searchLogMatch,
                      size: MamButtonSize.sm,
                      variant: MamButtonVariant.ghost,
                      tooltip: l10n.searchLogMatchTip,
                      onPressed: () => unawaited(_logMatch(current, segment, m.source)),
                    ),
                    MamButton.icon(
                      icon: LucideIcons.copy,
                      tooltip: l10n.searchCopyTimecodes,
                      variant: MamButtonVariant.ghost,
                      size: MamButtonSize.sm,
                      onPressed: () {
                        final text =
                            '${current.asset.id}\t${timecode(segment.libStart, fps)} - ${timecode(segment.libEnd, fps)}'
                            '${segment.srcStart != null ? '\t${l10n.searchSourceWord} ${timecode(srcAt, fps)}' : ''}';
                        unawaited(Clipboard.setData(ClipboardData(text: text)));
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.searchTimecodesCopied)));
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Side by side: what was searched for, and where the library has it.
        Padding(
          padding: const EdgeInsets.all(12),
          child: Flex(
            direction: twoUp ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (origin != null) ...[
                _flexible(
                  twoUp,
                  figure(
                    '${l10n.searchSearchedWith} · ${switch (origin) {
                      FileOrigin(:final name) => name,
                      AssetOrigin(:final name) => name,
                    }}',
                    segment.srcStart != null ? timecode(srcAt, fps) : null,
                    sourceMedia,
                  ),
                ),
                const SizedBox(width: 8, height: 8),
              ],
              _flexible(
                twoUp,
                KeyedSubtree(
                  key: const ValueKey('match-player'),
                  child: figure(l10n.searchInTheLibrary, timecode(segment.libStart, fps), libMedia),
                ),
              ),
            ],
          ),
        ),
        if (_lib != null && (current.asset.isVideo || current.asset.kind == CloudMediaKind.audio))
          CompareTimeline(
            match: current,
            segment: segment,
            onSelect: (s) => select(current, s),
            fps: fps,
            srcAt: srcAt,
            lib: _lib!.side,
            src: _src?.side,
          ),
        Container(
          margin: const EdgeInsets.all(12),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  children: [
                    Text(l10n.searchMatchesInAsset, style: MamType.label(context)),
                    const Spacer(),
                    Text(l10n.searchClickToCompare, style: TextStyle(fontSize: 11, color: c.fgFaint)),
                  ],
                ),
              ),
              _matchRow(
                context,
                header: true,
                cells: [
                  '#',
                  visual ? l10n.searchSimilarity : l10n.searchMatch,
                  l10n.searchLibraryInOut,
                  l10n.searchSourceIn,
                  l10n.filterDuration,
                ],
              ),
              for (final (i, s) in current.segments.indexed)
                Material(
                  color: s.key == segment.key ? c.surfaceSel : Colors.transparent,
                  child: InkWell(
                    hoverColor: c.surface4,
                    onTap: () => select(current, s),
                    onDoubleTap: () => open(s.libStart),
                    child: _matchRow(
                      context,
                      last: i == current.segments.length - 1,
                      cells: [
                        '${i + 1}',
                        s.score,
                        '${timecode(s.libStart, fps)} → ${timecode(s.libEnd, fps)}',
                        s.srcStart != null
                            ? timecode((origin is AssetOrigin ? origin.start ?? 0.0 : 0.0) + s.srcStart!, fps)
                            : '—',
                        timecode(s.duration, fps),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    return page(
      Flex(
        key: const ValueKey('match-results'),
        direction: phone ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          aside,
          Expanded(child: compare),
        ],
      ),
    );
  }

  static Widget _flexible(bool row, Widget child) => row ? Expanded(child: child) : child;

  /// A row of the matches table (# · match · library in → out · source in · duration).
  Widget _matchRow(BuildContext context, {required List<Object> cells, bool header = false, bool last = false}) {
    final c = context.mam;
    final head = MamType.label(context).copyWith(fontSize: 10);
    Widget cell(int i, double? width, {bool end = false, bool expand = false}) {
      final v = cells[i];
      final child = v is int
          ? _Score(value: v)
          : Text(
              '$v',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: end ? TextAlign.end : TextAlign.start,
              style: header
                  ? head
                  : MamType.mono(size: MamType.xs, color: i == 2 ? c.fg : (i == 0 ? c.fgFaint : c.fgMuted)),
            );
      return expand ? Expanded(child: child) : SizedBox(width: width, child: child);
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: header ? 4 : 6),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          cell(0, 32),
          const SizedBox(width: 12),
          cell(1, 112),
          const SizedBox(width: 12),
          cell(2, null, expand: true),
          const SizedBox(width: 12),
          cell(3, 104),
          const SizedBox(width: 12),
          cell(4, 104, end: true),
        ],
      ),
    );
  }
}
