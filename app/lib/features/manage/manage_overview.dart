import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_manage.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../shared/ui/ui.dart';
import '../activity/widgets/job_result.dart' show JobTypeLabel;
import '../cloud/cloud_account.dart';
import 'manage_page.dart' show ManageSection;

/// The first page of Manage (the web's `ManageOverview`): what is in the library, what the
/// job queue is doing, what still needs setting up; every block opens where it is managed.
class ManageOverview extends ConsumerStatefulWidget {
  const ManageOverview({super.key, required this.onOpen});

  final ValueChanged<ManageSection> onOpen;

  @override
  ConsumerState<ManageOverview> createState() => _ManageOverviewState();
}

typedef _Mix = ({String type, int count});

const _mixTypes = ['Video', 'Image', 'Audio', 'Document', 'CG_Item', 'Closed_Caption'];

class _ManageOverviewState extends ConsumerState<ManageOverview> {
  List<_Mix>? _mix;
  List<CloudJob>? _running;
  List<CloudJob>? _finished;
  int? _users, _groups, _fields, _metaGroups, _formats, _presets;

  /// Server totals (null: the server has none, so the dashboard keeps its own counts).
  StatisticsResult? _stats;
  var _statsLoading = true;
  Timer? _again;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _again = Timer.periodic(const Duration(seconds: 15), (_) => unawaited(_loadJobs()));
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  Future<T?> _try<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on CloudException {
      return null;
    }
  }

  Future<void> _loadJobs() async {
    final api = ref.read(cloudApiProvider);
    final now = DateTime.now();
    final running = await _try(() => api.jobs(from: now.subtract(const Duration(days: 7))));
    final finished = await _try(() => api.jobs(finished: true, from: now.subtract(const Duration(days: 1))));
    if (mounted) {
      setState(() {
        _running = running ?? const [];
        _finished = finished ?? const [];
      });
    }
  }

  Future<void> _loadStats() async {
    final stats = await _try(() => ref.read(cloudApiProvider).projectStatistics());
    if (mounted) {
      setState(() {
        _stats = stats;
        _statsLoading = false;
      });
    }
  }

  Future<void> _load() async {
    final api = ref.read(cloudApiProvider);
    unawaited(_loadJobs());
    unawaited(_loadStats());
    final mix = <_Mix>[];
    for (final t in _mixTypes) {
      final found = await _try(() => api.searchAdvanced({'type': t}, limit: 10));
      mix.add((type: t, count: found?.$2 ?? 0));
    }
    if (mounted) setState(() => _mix = mix);
    final users = await _try(api.projectUsers);
    final groups = await _try(api.groups);
    final fields = await _try(api.metadataFields);
    final metaGroups = await _try(api.metadataGroups);
    final formats = await _try(api.supportedFormats);
    final presets = await _try(api.transcodePresets);
    if (mounted) {
      setState(() {
        _users = users?.length;
        _groups = groups?.length;
        _fields = fields?.length;
        _metaGroups = metaGroups?.length;
        _formats = formats?.length;
        _presets = presets?.length;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final stats = _stats?.stats;
    final statsOn = _stats != null || _statsLoading;
    final total = stats?.assets ?? _mix?.fold<int>(0, (n, r) => n + r.count);
    final max = (_mix ?? const []).fold<int>(1, (n, r) => r.count > n ? r.count : n);
    final active = _running?.where((j) => j.state == CloudJobState.active).length;
    final queued = _running?.where((j) => j.state == CloudJobState.pending).length;
    final failed = _finished?.where((j) => j.state == CloudJobState.failed).toList() ?? const <CloudJob>[];
    final done = _finished?.where((j) => j.state == CloudJobState.completed).length;
    void search() => context.go('/search');
    (String, IconData, Color) look(String type) => switch (type) {
      'Video' => (l10n.pgTypeVideo, LucideIcons.film, c.typeVideo),
      'Image' => (l10n.mgImages, LucideIcons.image, c.typeImage),
      'Audio' => (l10n.pgTypeAudio, LucideIcons.music, c.typeAudio),
      'Document' => (l10n.pgTypeDocuments, LucideIcons.fileText, c.typeDoc),
      'CG_Item' => (l10n.pgTypeGraphics, LucideIcons.layers, c.typeCg),
      _ => (l10n.pgTypeCaptions, LucideIcons.subtitles, c.typeCaption),
    };
    void activity() => context.go('/activity');

    final kpis = [
      _Kpi(
        icon: LucideIcons.layers,
        label: l10n.pgOvAssets,
        value: total,
        sub: stats == null ? null : l10n.mgFolders(formatCount(stats.folders)),
        loading: _mix == null && stats == null,
        onTap: search,
      ),
      _Kpi(
        icon: LucideIcons.activity,
        label: l10n.pgOvJobsRunning,
        value: active,
        sub: queued == null ? null : l10n.pgOvQueued(queued),
        loading: _running == null,
        onTap: activity,
      ),
      _Kpi(
        icon: LucideIcons.alertTriangle,
        label: l10n.pgOvFailed24,
        value: _finished == null ? null : failed.length,
        danger: failed.isNotEmpty,
        sub: done == null ? null : l10n.pgOvDone(done),
        loading: _finished == null,
        onTap: activity,
      ),
      if (statsOn)
        _Kpi(
          icon: LucideIcons.database,
          label: l10n.mgStorageUsed,
          value: null,
          display: stats != null ? formatBytes(stats.storageBytes) : (_stats?.preparing ?? false ? l10n.mgPreparing : null),
          sub: stats == null ? null : l10n.mgFiles(formatCount(stats.storageObjects)),
          loading: _statsLoading,
          onTap: () => context.go('/settings/license'),
        ),
      _Kpi(
        icon: LucideIcons.users,
        label: l10n.pgOvUsers,
        value: _users,
        sub: _groups == null ? null : l10n.pgOvGroupsN(_groups!),
        loading: _users == null,
        onTap: () => widget.onOpen(ManageSection.users),
      ),
    ];

    final setup = [
      (
        ok: (_fields ?? 0) > 0 && (_metaGroups ?? 0) > 0,
        loading: _fields == null,
        text: l10n.pgOvSetupMeta,
        hint: l10n.pgOvSetupMetaHint,
        to: ManageSection.metadata,
      ),
      (
        ok: (_formats ?? 0) > 0,
        loading: _formats == null,
        text: l10n.pgOvSetupFormats,
        hint: l10n.pgOvSetupFormatsHint,
        to: ManageSection.formats,
      ),
      (
        ok: (_presets ?? 0) > 0,
        loading: _presets == null,
        text: l10n.pgOvSetupPresets,
        hint: l10n.pgOvSetupPresetsHint,
        to: ManageSection.presets,
      ),
      (
        ok: (_groups ?? 0) > 0,
        loading: _groups == null,
        text: l10n.pgOvSetupGroups,
        hint: l10n.pgOvSetupGroupsHint,
        to: ManageSection.groups,
      ),
    ];

    final library = _Panel(
      title: l10n.pgOvLibrary,
      subtitle: total == null ? null : l10n.pgOvByType(total),
      link: l10n.pgOvSearch,
      onLink: search,
      child: _mix == null
          ? const _PanelLoading()
          : Column(
              children: [
                for (final r in _mix!)
                  _Hover(
                    onTap: search,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 110,
                            child: Row(
                              children: [
                                Icon(look(r.type).$2, size: 14, color: look(r.type).$3),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    look(r.type).$1,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              height: 10,
                              color: c.surface3,
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: r.count / max,
                                heightFactor: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: c.accent.withValues(alpha: 0.8),
                                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 64,
                            child: Text(
                              '${r.count}',
                              textAlign: TextAlign.end,
                              style: MamType.mono(size: MamType.sm, color: c.fg),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );

    final jobs = _Panel(
      title: l10n.pgOvJobs,
      subtitle: l10n.pgOvJobs24,
      link: l10n.pgOvActivity,
      onLink: activity,
      child: _running == null || _finished == null
          ? const _PanelLoading()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Stat(label: l10n.pgOvRunning, value: active ?? 0, color: c.onair),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Stat(label: l10n.pgOvQueuedLabel, value: queued ?? 0, color: c.cued),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Stat(label: l10n.pgOvDoneLabel, value: done ?? 0, color: c.ready),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Stat(
                        label: l10n.pgOvFailedLabel,
                        value: failed.length,
                        color: failed.isEmpty ? c.fg : c.danger,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (failed.isEmpty)
                  Row(
                    children: [
                      Icon(LucideIcons.checkCircle2, size: 16, color: c.ready),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          l10n.pgOvNoFailures,
                          style: TextStyle(fontSize: MamType.sm, color: c.ready),
                        ),
                      ),
                    ],
                  )
                else
                  for (final j in failed.take(5))
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
                      ),
                      child: Row(
                        children: [
                          ToneBadge(formatToken(j.typeToken), tone: Tone.danger),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              j.file,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: MamType.sm, color: c.fg),
                            ),
                          ),
                          Text(
                            relativeAge(j.finished ?? j.created),
                            style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
    );

    final setupPanel = _Panel(
      title: l10n.pgOvSetup,
      subtitle: l10n.pgOvSetupDesc,
      child: Column(
        children: [
          for (final s in setup)
            _Hover(
              onTap: () => widget.onOpen(s.to),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (s.loading)
                      const MamSpinner()
                    else
                      Icon(
                        s.ok ? LucideIcons.checkCircle2 : LucideIcons.alertTriangle,
                        size: 16,
                        color: s.ok ? c.ready : c.cued,
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.text,
                            style: TextStyle(
                              fontSize: MamType.sm,
                              color: c.fg,
                              fontWeight: !s.ok && !s.loading ? FontWeight.w500 : FontWeight.w400,
                            ),
                          ),
                          Text(
                            s.ok ? l10n.pgOvSetUp : s.hint,
                            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                          ),
                        ],
                      ),
                    ),
                    Icon(LucideIcons.arrowRight, size: 14, color: c.fgFaint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    final content = _Panel(
      title: l10n.pgOvContent,
      subtitle: l10n.pgOvContentDesc,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _Mini(
                  icon: LucideIcons.tags,
                  label: l10n.pgOvMetaFields,
                  value: _fields,
                  onTap: () => widget.onOpen(ManageSection.metadata),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Mini(
                  icon: LucideIcons.tags,
                  label: l10n.pgOvMetaGroups,
                  value: _metaGroups,
                  onTap: () => widget.onOpen(ManageSection.metadata),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Mini(
                  icon: LucideIcons.fileType2,
                  label: l10n.pgOvFormats,
                  value: _formats,
                  onTap: () => widget.onOpen(ManageSection.formats),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Mini(
                  icon: LucideIcons.slidersHorizontal,
                  label: l10n.pgOvPresets,
                  value: _presets,
                  onTap: () => widget.onOpen(ManageSection.presets),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    // The web's breakpoints go by the window: 2 → 3 (md) → 6 (xl) figures, panels in two
    // columns from xl.
    final width = MediaQuery.sizeOf(context).width;
    final panels = [
      library,
      if (statsOn) ...StatisticsPanels.build(context, _stats?.stats, onActivity: activity),
      jobs,
      setupPanel,
      content,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final cols = width >= 1280 ? 6 : (width >= 768 ? 3 : 2);
        final kpiWidth = ((box.maxWidth - (cols - 1) * 12) / cols).floorToDouble();
        final two = width >= 1280;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [for (final k in kpis) SizedBox(width: kpiWidth, child: k)],
            ),
            const SizedBox(height: 16),
            if (two)
              for (var i = 0; i < panels.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 16),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: panels[i]),
                      const SizedBox(width: 16),
                      Expanded(child: i + 1 < panels.length ? panels[i + 1] : const SizedBox.shrink()),
                    ],
                  ),
                ),
              ]
            else
              for (final (i, p) in panels.indexed) ...[if (i > 0) const SizedBox(height: 16), p],
          ],
        );
      },
    );
  }
}

/// What the server counts for the project (the web's `StatisticsPanels`): totals, durations,
/// the space every kind of file takes, and the live job queue by job type. Until the first
/// snapshot exists it says it is preparing rather than showing zeros.
abstract final class StatisticsPanels {
  static List<Widget> build(BuildContext context, ProjectStatistics? stats, {required VoidCallback onActivity}) {
    final l10n = context.l10n;
    final c = context.mam;
    final at = stats?.calculatedAt;
    final updated = at == null ? null : l10n.mgUpdated(relativeAge(at));
    if (stats == null) {
      return [
        _Panel(
          title: l10n.mgTotals,
          subtitle: l10n.mgPreparing,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                const MamSpinner(),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(l10n.mgPreparingBody, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    String n(int v) => formatCount(v);
    final parts = [
      (l10n.mgOriginals, stats.originalBytes, c.accent),
      (l10n.mgTranscodes, stats.transcodeBytes, c.typeVideo),
      (l10n.mgProxies, stats.proxyBytes, c.typeImage),
      (l10n.mgThumbnails, stats.thumbnailBytes, c.typeAudio),
      (l10n.mgPendingDeletion, stats.pendingDeletionBytes, c.cued),
    ];
    final whole = [stats.storageBytes, parts.fold<int>(0, (t, p) => t + p.$2), 1].reduce((a, b) => a > b ? a : b);
    final figures = [
      _Figure(label: l10n.pgOvAssets, value: n(stats.assets)),
      _Figure(label: l10n.mgFoldersLabel, value: n(stats.folders)),
      _Figure(label: l10n.mgArchived, value: n(stats.archived)),
      _Figure(
        label: l10n.mgVideo,
        value: formatTotalDuration(stats.videoDuration),
        detail: l10n.mgFiles(n(stats.videos)),
      ),
      _Figure(
        label: l10n.mgAudio,
        value: formatTotalDuration(stats.audioDuration),
        detail: l10n.mgFiles(n(stats.audios)),
      ),
      _Figure(label: l10n.mgImages, value: n(stats.images)),
      _Figure(
        label: l10n.mgInRecycleBin,
        value: n(stats.deletedAssets),
        detail: l10n.mgFolders(n(stats.deletedFolders)),
        onTap: () => context.go('/recycle-bin'),
      ),
    ];
    final head = TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: c.fgMuted);
    Widget cell(int v, [Color? tone]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        n(v),
        textAlign: TextAlign.end,
        style: MamType.mono(size: MamType.sm, color: v == 0 ? c.fgFaint : (tone ?? c.fg)),
      ),
    );
    return [
      _Panel(
        title: l10n.mgTotals,
        subtitle: updated,
        // Two figures a row, three from 640 wide (no LayoutBuilder: the panels sit in rows of
        // equal height).
        child: Builder(
          builder: (context) {
            final cols = MediaQuery.sizeOf(context).width >= 640 ? 3 : 2;
            return Column(
              children: [
                for (var i = 0; i < figures.length; i += cols) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var j = i; j < i + cols; j++) ...[
                        if (j > i) const SizedBox(width: 8),
                        Expanded(child: j < figures.length ? figures[j] : const SizedBox.shrink()),
                      ],
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
      _Panel(
        title: l10n.mgSpaceUsed,
        subtitle: updated,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  formatBytes(stats.storageBytes),
                  style: MamType.mono(size: MamType.xxl, color: c.fg, weight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                // Wraps under a narrow window (a phone) rather than running off it.
                Flexible(
                  child: Text(
                    l10n.mgStoredFiles(n(stats.storageObjects)),
                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 10,
                color: c.surface3,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final p in parts)
                      if (p.$2 > 0) Expanded(flex: (p.$2 / whole * 10000).round(), child: ColoredBox(color: p.$3)),
                    if (parts.fold<int>(0, (t, p) => t + p.$2) < whole)
                      Expanded(
                        flex: ((whole - parts.fold<int>(0, (t, p) => t + p.$2)) / whole * 10000).round(),
                        child: const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final p in parts)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: p.$3, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        p.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, color: c.fg),
                      ),
                    ),
                    Text(formatBytes(p.$2), style: MamType.mono(size: MamType.sm, color: c.fgMuted)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              l10n.mgOriginalsOutputs(n(stats.originalFiles), n(stats.transcodeOutputs)),
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            ),
          ],
        ),
      ),
      _Panel(
        title: l10n.mgProcessingJobs,
        subtitle: l10n.mgLive,
        link: l10n.pgOvActivity,
        onLink: onActivity,
        child: stats.processing.isEmpty
            ? Text(l10n.mgNoJobs, style: TextStyle(fontSize: MamType.sm, color: c.fgFaint))
            : Table(
                // The job type takes what is left; the counts as wide as their headings.
                columnWidths: const {0: FlexColumnWidth()},
                defaultColumnWidth: const IntrinsicColumnWidth(),
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  TableRow(
                    children: [
                      for (final (i, h) in [
                        l10n.mgJobName,
                        l10n.mgWaiting,
                        l10n.pgOvRunning,
                        l10n.pgOvDoneLabel,
                        l10n.pgOvFailedLabel,
                        l10n.mgCanceled,
                        l10n.mgFilesDone,
                      ].indexed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Padding(
                            padding: EdgeInsets.only(left: i == 0 ? 0 : 12),
                            child: Text(
                              h.toUpperCase(),
                              maxLines: 1,
                              softWrap: false,
                              textAlign: i == 0 ? TextAlign.start : TextAlign.end,
                              style: head,
                            ),
                          ),
                        ),
                    ],
                  ),
                  for (final p in stats.processing)
                    TableRow(
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: c.line.withValues(alpha: 0.6))),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: DefaultTextStyle.merge(
                            style: TextStyle(fontSize: MamType.sm, color: c.fg),
                            child: JobTypeLabel(type: p.jobType),
                          ),
                        ),
                        cell(p.waiting, c.cued),
                        cell(p.running, c.onair),
                        cell(p.completed, c.ready),
                        cell(p.failed, c.danger),
                        cell(p.canceled),
                        cell(p.filesDone),
                      ],
                    ),
                ],
              ),
      ),
    ];
  }
}

/// "1,234" (the web's `toLocaleString`).
String formatCount(int v) {
  final s = v.abs().toString();
  final out = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// "12 h 5 min", "45 min", "30 s" (the web's `formatTotalDuration`).
String formatTotalDuration(Duration d) {
  final ms = d.inMilliseconds;
  if (ms < 0) return '—';
  final minutes = (ms / 60000).round();
  if (minutes == 0 && ms > 0) return '${(ms / 1000).round().clamp(1, 59)} s';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  return m > 0 ? '${formatCount(h)} h $m min' : '${formatCount(h)} h';
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.detail, this.onTap});

  final String label;
  final String value;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: TextStyle(fontSize: 10, color: c.fgMuted)),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MamType.mono(size: MamType.lg, color: c.fg, weight: FontWeight.w600).copyWith(height: 1.25),
          ),
          if (detail != null) Text(detail!, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
        ],
      ),
    );
    return onTap == null ? body : _Hover(onTap: onTap!, child: body);
  }
}

class _Hover extends StatefulWidget {
  const _Hover({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  var _on = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _on = true),
    onExit: (_) => setState(() => _on = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _on ? context.mam.surface4 : Colors.transparent,
          borderRadius: BorderRadius.circular(MamRadius.button),
        ),
        child: widget.child,
      ),
    ),
  );
}

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.sub,
    this.loading = false,
    this.danger = false,
    this.display,
  });

  final IconData icon;
  final String label;
  final int? value;

  /// Shown instead of [value] (a size, "Preparing").
  final String? display;
  final String? sub;
  final bool loading;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return _Hover(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MamRadius.card),
          border: Border.all(color: c.line),
          color: c.surface1.withValues(alpha: 0.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: c.fgFaint),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 32,
              child: Align(
                alignment: Alignment.centerLeft,
                child: loading
                    ? const MamSpinner()
                    : Text(
                        display ?? (value == null ? '—' : formatCount(value!)),
                        style: MamType.mono(
                          size: MamType.xxl,
                          color: danger ? c.danger : c.fg,
                          weight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 16,
              child: Text(
                sub ?? '',
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, this.subtitle, this.link, this.onLink, required this.child});

  final String title;
  final String? subtitle;
  final String? link;
  final VoidCallback? onLink;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(MamRadius.card),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                        ),
                    ],
                  ),
                ),
                if (link != null)
                  GestureDetector(
                    onTap: onLink,
                    child: Row(
                      children: [
                        Text(
                          link!,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                        ),
                        const SizedBox(width: 4),
                        Icon(LucideIcons.arrowRight, size: 12, color: c.fgMuted),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.all(12), child: child),
        ],
      ),
    );
  }
}

class _PanelLoading extends StatelessWidget {
  const _PanelLoading();

  @override
  Widget build(BuildContext context) => const SizedBox(height: 96, child: Center(child: MamSpinner()));
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(MamRadius.button),
        border: Border.all(color: c.line),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: MamType.mono(size: MamType.xl, color: value == 0 ? c.fgFaint : color, weight: FontWeight.w600),
          ),
          Text(label.toUpperCase(), style: TextStyle(fontSize: 10, color: c.fgMuted)),
        ],
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.icon, required this.label, required this.value, required this.onTap});
  final IconData icon;
  final String label;
  final int? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return _Hover(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: c.surface2,
          borderRadius: BorderRadius.circular(MamRadius.button),
          border: Border.all(color: c.line),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: c.fgFaint),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.sm, color: c.fg),
              ),
            ),
            Text(
              value == null ? '—' : '$value',
              style: MamType.mono(size: MamType.sm, color: value == 0 ? c.cued : c.fg, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
