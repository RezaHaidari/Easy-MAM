import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/db/library_overview.dart';
import '../../../domain/entities/activity.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/charts.dart';
import '../../../shared/widgets/masonry.dart';
import '../../cloud/cloud_account.dart';
import '../../cloud/cloud_uploads.dart';
import '../../cloud/widgets/cloud_widgets.dart';
import '../../library/library_controller.dart';
import '../activity_controller.dart';

/// Activity → Overview: the library in numbers and charts — files, how much the AI has
/// described (and how many hours of video), thumbnails and proxies, the queue, the cloud,
/// and the last two weeks day by day.
class OverviewView extends ConsumerStatefulWidget {
  const OverviewView({super.key});

  /// Days in the day-by-day chart.
  static const days = 14;

  static const green = StatusPalette.success;

  @override
  ConsumerState<OverviewView> createState() => _OverviewViewState();
}

class _OverviewViewState extends ConsumerState<OverviewView> {
  LibraryOverview? _overview;
  Timer? _again;
  var _reading = false;
  var _stale = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  DateTime get _since {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - (OverviewView.days - 1));
  }

  /// Counts again (off the UI thread); while one count runs, changes ask for one more after.
  Future<void> _read() async {
    if (_reading) {
      _stale = true;
      return;
    }
    _reading = true;
    final store = ref.read(libraryProvider).store;
    try {
      final overview = await LibraryOverview.readFile(store.file, since: _since);
      if (mounted) setState(() => _overview = overview);
    } on Object {
      // Another connection could not be opened: count on this one.
      if (mounted) setState(() => _overview = LibraryOverview.read(store.db, since: _since));
    } finally {
      _reading = false;
    }
    if (_stale && mounted) {
      _stale = false;
      _schedule();
    }
  }

  /// The library changed: count again in a moment (at most every few seconds).
  void _schedule() {
    if (_again?.isActive ?? false) return;
    _again = Timer(const Duration(seconds: 3), () => unawaited(_read()));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(libraryProvider.select((s) => s.store.version), (_, _) => _schedule());
    final o = _overview;
    if (o == null) return const Center(child: CircularProgressIndicator());
    final records = ref.watch(activityProvider.select((s) => s.records));
    final width = MediaQuery.sizeOf(context).width;
    final compact = WindowSize.of(context).isCompact;
    final count = MaterialLocalizations.of(context).formatDecimal;
    final cloud = ref.watch(cloudAccountProvider.select((s) => s.signedIn));

    final kpis = <Widget>[
      _Kpi(
        icon: Icons.perm_media_outlined,
        label: l10n.overviewFiles,
        value: count(o.files),
        detail: l10n.overviewFilesDetail(o.videos, o.images),
      ),
      _Kpi(
        icon: Icons.auto_awesome_outlined,
        label: l10n.overviewDescribed,
        value: formatPercent(o.files == 0 ? 0 : o.described / o.files),
        detail: l10n.overviewOfFiles(count(o.described), count(o.files)),
        color: OverviewView.green,
      ),
      _Kpi(
        icon: Icons.schedule_rounded,
        label: l10n.overviewVideoAnalysed,
        value: _hours(o.describedSeconds),
        detail: l10n.overviewOfVideo(_hours(o.videoSeconds)),
      ),
      _Kpi(
        icon: Icons.cloud_done_outlined,
        label: l10n.overviewInCloud,
        value: count(o.inCloud),
        detail: cloud
            ? l10n.overviewOfLibrary(formatPercent(o.files == 0 ? 0 : o.inCloud / o.files))
            : l10n.overviewCloudSignedOut,
      ),
    ];
    final kpiColumns = width >= 1100
        ? 4
        : width >= 560
        ? 2
        : 1;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(context.gutter, Gap.lg, context.gutter, Gap.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MasonryColumns(columns: kpiColumns, spacing: Gap.md, runSpacing: Gap.md, children: kpis),
          const SizedBox(height: Gap.lg),
          MasonryColumns(
            columns: MasonryColumns.columnsFor(width, minColumnWidth: 460, max: 2),
            spacing: Gap.lg,
            runSpacing: Gap.lg,
            children: [
              _AnalysisCard(overview: o),
              _DaysCard(overview: o, records: records, since: _since, compact: compact),
              _LibraryCard(overview: o, records: records),
              _CloudCard(overview: o),
            ],
          ),
        ],
      ),
    );
  }
}

String _hours(double seconds) => seconds <= 0 ? '0 h' : formatDuration(Duration(seconds: seconds.round()));

/// One big number with what it counts.
class _Kpi extends StatelessWidget {
  const _Kpi({required this.icon, required this.label, required this.value, required this.detail, this.color});

  final IconData icon;
  final String label;
  final String value;
  final String detail;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = color ?? scheme.primary;
    return _Panel(
      padding: const EdgeInsets.all(Gap.lg),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                Text(
                  value,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A card of the overview: a title, then its chart.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.title, this.icon, this.trailing, this.padding});

  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: padding ?? const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: title == null
          ? child
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
                        const SizedBox(width: Gap.sm),
                      ],
                      Expanded(
                        child: Text(title!, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      ),
                      ?trailing,
                    ],
                  ),
                ),
                const SizedBox(height: Gap.sm),
                child,
              ],
            ),
    );
  }
}

/// A ring with its name and "x of y" under it.
class _Ring extends StatelessWidget {
  const _Ring({required this.label, required this.done, required this.of, required this.color, this.tooltip});

  final String label;
  final int done;
  final int of;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = MaterialLocalizations.of(context).formatDecimal;
    return Tooltip(
      message: tooltip ?? '',
      child: SizedBox(
        width: 104,
        child: Column(
          children: [
            RingGauge(value: of == 0 ? 0 : done / of, color: color, size: 76, stroke: 8),
            const SizedBox(height: Gap.sm),
            Text(label, style: theme.textTheme.labelLarge, textAlign: TextAlign.center),
            Text(
              '${count(done)} / ${count(of)}',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnalysisCard extends StatelessWidget {
  const _AnalysisCard({required this.overview});
  final LibraryOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final o = overview;
    return _Panel(
      title: l10n.overviewAnalysis,
      icon: Icons.auto_awesome_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceAround,
            spacing: Gap.sm,
            runSpacing: Gap.lg,
            children: [
              _Ring(
                label: l10n.overviewRingDescribed,
                done: o.described,
                of: o.files,
                color: OverviewView.green,
                tooltip: l10n.overviewRingDescribedHint,
              ),
              _Ring(
                label: l10n.overviewRingSearchable,
                done: o.searchable,
                of: o.files,
                color: scheme.primary,
                tooltip: l10n.overviewRingSearchableHint,
              ),
              _Ring(
                label: l10n.overviewRingThumbnails,
                done: o.thumbnails,
                of: o.files,
                color: scheme.tertiary,
                tooltip: l10n.overviewRingThumbnailsHint,
              ),
              _Ring(
                label: l10n.overviewRingProxies,
                done: o.proxies,
                of: o.videos,
                color: scheme.secondary,
                tooltip: l10n.overviewRingProxiesHint,
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          Text(l10n.overviewVideoAnalysedOf(_hours(o.describedSeconds), _hours(o.videoSeconds))),
          const SizedBox(height: Gap.sm),
          PartsBar(
            parts: [
              (value: o.describedSeconds, color: OverviewView.green, label: l10n.overviewDescribedPart),
              (
                value: (o.videoSeconds - o.describedSeconds).clamp(0, double.infinity),
                color: scheme.surfaceContainerHighest,
                label: l10n.overviewNotYet,
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          Text(
            l10n.overviewDescribedSplit(o.describedVideos, o.describedImages),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Analysis runs that finished in [since]…now, by local day.
Iterable<ActivityRecord> _runs(List<ActivityRecord> records, DateTime since) => records.where(
  (r) =>
      r.status == ActivityStatus.succeeded &&
      r.endedAt != null &&
      !r.endedAt!.isBefore(since) &&
      const {ActivityKind.indexing, ActivityKind.analyze, ActivityKind.image}.contains(r.kind),
);

class _DaysCard extends StatelessWidget {
  const _DaysCard({required this.overview, required this.records, required this.since, required this.compact});

  final LibraryOverview overview;
  final List<ActivityRecord> records;
  final DateTime since;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final runs = _runs(records, since).toList();
    final analysed = <int, int>{};
    final spent = <int, Duration>{};
    var total = Duration.zero;
    for (final r in runs) {
      final day = LibraryOverview.dayOf(r.endedAt!);
      analysed[day] = (analysed[day] ?? 0) + 1;
      final took = r.elapsed(r.endedAt!);
      spent[day] = (spent[day] ?? Duration.zero) + took;
      total += took;
    }
    final first = LibraryOverview.dayOf(since);
    final material = MaterialLocalizations.of(context);
    final groups = <BarGroup>[
      for (var i = 0; i < OverviewView.days; i++)
        () {
          final date = DateTime(since.year, since.month, since.day + i);
          final added = overview.addedByDay[first + i] ?? 0;
          final done = analysed[first + i] ?? 0;
          return (
            label: '${date.day}',
            values: [added.toDouble(), done.toDouble()],
            tooltip: [
              material.formatMediumDate(date),
              l10n.overviewDayAdded(added),
              l10n.overviewDayAnalysed(done),
              if (spent[first + i] case final d?) l10n.overviewDaySpent(formatDuration(d)),
            ].join('\n'),
          );
        }(),
    ];
    return _Panel(
      title: l10n.overviewDays(OverviewView.days),
      icon: Icons.bar_chart_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupedBars(
            groups: groups,
            colors: [scheme.primary.withValues(alpha: 0.45), OverviewView.green],
            series: [l10n.overviewSeriesAdded, l10n.overviewSeriesAnalysed],
            labelEvery: compact ? 2 : 1,
            height: 150,
          ),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: _Stat(label: l10n.overviewRuns, value: material.formatDecimal(runs.length)),
              ),
              Expanded(
                child: _Stat(label: l10n.overviewTimeSpent, value: formatDuration(total)),
              ),
              Expanded(
                child: _Stat(
                  label: l10n.overviewPerFile,
                  value: runs.isEmpty ? '—' : formatDuration(total ~/ runs.length),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({required this.overview, required this.records});
  final LibraryOverview overview;
  final List<ActivityRecord> records;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final o = overview;
    final count = MaterialLocalizations.of(context).formatDecimal;
    final running = records.where((r) => r.isRunning).length;
    return _Panel(
      title: l10n.overviewLibrary,
      icon: Icons.video_library_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.overviewKinds, style: theme.textTheme.labelLarge),
          const SizedBox(height: Gap.sm),
          PartsBar(
            parts: [
              (value: o.videos.toDouble(), color: scheme.primary, label: l10n.overviewVideos(count(o.videos))),
              (value: o.images.toDouble(), color: scheme.tertiary, label: l10n.overviewImages(count(o.images))),
            ],
          ),
          const SizedBox(height: Gap.lg),
          Text(l10n.overviewStorage, style: theme.textTheme.labelLarge),
          const SizedBox(height: Gap.sm),
          PartsBar(
            parts: [
              (value: o.bytes.toDouble(), color: scheme.primary, label: l10n.overviewOriginals(formatBytes(o.bytes))),
              (
                value: o.proxyBytes.toDouble(),
                color: scheme.secondary,
                label: l10n.overviewProxies(formatBytes(o.proxyBytes)),
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          Text(l10n.overviewQueue, style: theme.textTheme.labelLarge),
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              Expanded(
                child: _Stat(label: l10n.overviewWorking, value: count(running), color: scheme.primary),
              ),
              Expanded(
                child: _Stat(label: l10n.overviewWaiting, value: count(o.pending)),
              ),
              Expanded(
                child: _Stat(
                  label: l10n.overviewFailed,
                  value: count(o.failed),
                  color: o.failed > 0 ? scheme.error : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CloudCard extends ConsumerWidget {
  const _CloudCard({required this.overview});
  final LibraryOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final account = ref.watch(cloudAccountProvider);
    final uploads = ref.watch(cloudUploadsProvider);
    final count = MaterialLocalizations.of(context).formatDecimal;
    final o = overview;
    if (!account.signedIn) {
      return _Panel(
        title: l10n.overviewCloud,
        icon: Icons.cloud_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.overviewCloudSignedOutText, style: theme.textTheme.bodySmall),
            const SizedBox(height: Gap.md),
            FilledButton.tonal(onPressed: () => context.go('/cloud'), child: Text(l10n.cloudSignIn)),
          ],
        ),
      );
    }
    final done = uploads.uploads.where((u) => u.stage == UploadStage.done).length;
    final (sent, size) = uploads.totals;
    final quota = account.quota;
    return _Panel(
      title: l10n.overviewCloud,
      icon: Icons.cloud_outlined,
      trailing: TextButton(onPressed: () => context.push('/cloud/uploads'), child: Text(l10n.overviewUploadsOpen)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RingGauge(value: o.files == 0 ? 0 : o.inCloud / o.files, color: scheme.primary, size: 84, stroke: 9),
              const SizedBox(width: Gap.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.overviewInCloudOf(count(o.inCloud), count(o.files)), style: theme.textTheme.bodyMedium),
                    const SizedBox(height: Gap.xs),
                    if (uploads.activeCount > 0) ...[
                      Text(
                        l10n.overviewUploading(uploads.activeCount, formatBytes(sent), formatBytes(size)),
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: Gap.xs),
                      LinearProgressIndicator(value: size == 0 ? null : sent / size, minHeight: 4),
                    ] else
                      Text(
                        l10n.overviewNoUploads,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          Row(
            children: [
              Expanded(
                child: _Stat(label: l10n.overviewUploadsActive, value: count(uploads.activeCount)),
              ),
              Expanded(
                child: _Stat(label: l10n.overviewUploadsDone, value: count(done), color: OverviewView.green),
              ),
              Expanded(
                child: _Stat(
                  label: l10n.overviewFailed,
                  value: count(uploads.failedCount),
                  color: uploads.failedCount > 0 ? scheme.error : null,
                ),
              ),
            ],
          ),
          if (quota != null) ...[
            const SizedBox(height: Gap.lg),
            Text(l10n.cloudStorage, style: theme.textTheme.labelLarge),
            const SizedBox(height: Gap.sm),
            StorageMeter(quota: quota),
          ],
        ],
      ),
    );
  }
}
