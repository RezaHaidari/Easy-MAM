import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/activity.dart';
import '../activity_text.dart';

/// Which processes the list shows.
enum ActivityFilter { all, running, problems, indexing, script, search, models }

bool matchesFilter(ActivityRecord r, ActivityFilter f) => switch (f) {
  ActivityFilter.all => true,
  ActivityFilter.running => r.isRunning,
  ActivityFilter.problems => r.status == ActivityStatus.failed || r.warningCount > 0 || r.errorCount > 0,
  ActivityFilter.indexing => r.kind == ActivityKind.indexing,
  ActivityFilter.script => r.kind == ActivityKind.analyze || r.kind == ActivityKind.image,
  ActivityFilter.search => r.kind == ActivityKind.search || r.kind == ActivityKind.query,
  ActivityFilter.models => r.kind == ActivityKind.validate || r.kind == ActivityKind.download,
};

/// Filter chips and the grouped list of processes (running first, then by day).
class ActivityList extends StatelessWidget {
  const ActivityList({
    super.key,
    required this.records,
    required this.filter,
    required this.onFilter,
    required this.selectedId,
    required this.onSelect,
    required this.now,
  });

  final List<ActivityRecord> records;
  final ActivityFilter filter;
  final ValueChanged<ActivityFilter> onFilter;
  final String? selectedId;
  final ValueChanged<ActivityRecord> onSelect;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final running = records.where((r) => r.isRunning).length;
    final problems = records.where((r) => matchesFilter(r, ActivityFilter.problems)).length;
    String label(ActivityFilter f) => switch (f) {
      ActivityFilter.all => l10n.activityFilterAll,
      ActivityFilter.running => running > 0 ? '${l10n.activityFilterRunning} · $running' : l10n.activityFilterRunning,
      ActivityFilter.problems =>
        problems > 0 ? '${l10n.activityFilterProblems} · $problems' : l10n.activityFilterProblems,
      ActivityFilter.indexing => l10n.activityFilterIndexing,
      ActivityFilter.script => l10n.activityFilterScript,
      ActivityFilter.search => l10n.activityFilterSearch,
      ActivityFilter.models => l10n.activityFilterModels,
    };

    final visible = records.where((r) => matchesFilter(r, filter)).toList();
    final today = DateTime(now.year, now.month, now.day);
    String group(ActivityRecord r) {
      if (r.isRunning) return l10n.activityGroupRunning;
      final day = DateTime(r.startedAt.year, r.startedAt.month, r.startedAt.day);
      if (day == today) return l10n.activityGroupToday;
      if (today.difference(day).inDays == 1) return l10n.activityGroupYesterday;
      return l10n.activityGroupEarlier;
    }

    // Running processes first, then newest first.
    visible.sort((a, b) {
      if (a.isRunning != b.isRunning) return a.isRunning ? -1 : 1;
      return b.startedAt.compareTo(a.startedAt);
    });
    final items = <Object>[]; // String headers and records
    String? last;
    for (final r in visible) {
      final g = group(r);
      if (g != last) items.add(g);
      last = g;
      items.add(r);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md),
          child: Wrap(
            spacing: Gap.xs + 2,
            runSpacing: Gap.xs + 2,
            children: [
              for (final f in ActivityFilter.values)
                ChoiceChip(
                  label: Text(label(f)),
                  selected: filter == f,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onFilter(f),
                ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? _Empty(filtered: records.isNotEmpty)
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(Gap.sm, 0, Gap.sm, Gap.xl),
                  itemCount: items.length,
                  itemBuilder: (context, i) => switch (items[i]) {
                    final String header => Padding(
                      padding: EdgeInsets.fromLTRB(Gap.sm, i == 0 ? Gap.xs : Gap.lg, Gap.sm, Gap.xs),
                      child: Text(
                        header,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    final ActivityRecord r => ActivityTile(
                      record: r,
                      selected: r.id == selectedId,
                      now: now,
                      onTap: () => onSelect(r),
                    ),
                    _ => const SizedBox.shrink(),
                  },
                ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.filtered});
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, size: 36, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: Gap.sm),
            Text(filtered ? l10n.activityNoMatches : l10n.activityEmptyTitle, style: theme.textTheme.titleSmall),
            if (!filtered) ...[
              const SizedBox(height: Gap.xs),
              Text(
                l10n.activityEmptyBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Status icon of a process: a progress ring while running.
class StatusGlyph extends StatelessWidget {
  const StatusGlyph({super.key, required this.status, this.fraction, this.size = 20});

  final ActivityStatus status;
  final double? fraction;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(context, status);
    return SizedBox.square(
      dimension: size,
      child: switch (status) {
        ActivityStatus.running => Padding(
          padding: EdgeInsets.all(size * 0.1),
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            value: fraction != null && fraction! > 0 && fraction! < 1 ? fraction : null,
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
        ActivityStatus.succeeded => Icon(Icons.check_circle_rounded, size: size, color: color),
        ActivityStatus.failed => Icon(Icons.error_rounded, size: size, color: color),
        ActivityStatus.cancelled => Icon(Icons.do_not_disturb_on_outlined, size: size, color: color),
      },
    );
  }
}

class ActivityTile extends StatelessWidget {
  const ActivityTile({super.key, required this.record, required this.selected, required this.now, required this.onTap});

  final ActivityRecord record;
  final bool selected;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final step = record.currentStep;
    final running = record.isRunning;

    final String line;
    if (running && step != null) {
      line = '${stageLabel(l10n, step.stage)} · ${formatPercent(step.fraction)}';
    } else if (record.status == ActivityStatus.failed) {
      line = record.errorMessage ?? statusLabel(l10n, record.status);
    } else {
      line = record.summary ?? statusLabel(l10n, record.status);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected ? scheme.primary.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm + 2, Gap.md, Gap.sm + 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: StatusGlyph(status: record.status, fraction: step?.fraction),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              kindLabel(l10n, record.kind),
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            running ? formatDuration(record.elapsed(now)) : formatTimeOfDay(record.startedAt),
                            style: muted?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        record.subject,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              line,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: muted?.copyWith(
                                color: record.status == ActivityStatus.failed ? StatusPalette.error : null,
                              ),
                            ),
                          ),
                          if (record.warningCount > 0) ...[
                            const SizedBox(width: Gap.sm),
                            _CountBadge(count: record.warningCount, color: StatusPalette.warning),
                          ],
                          if (!running) ...[
                            const SizedBox(width: Gap.sm),
                            Text(formatDuration(record.elapsed(now)), style: muted),
                          ],
                        ],
                      ),
                      if (running) ...[
                        const SizedBox(height: Gap.xs + 2),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            value: step == null || step.fraction <= 0 ? null : step.fraction,
                          ),
                        ),
                      ],
                    ],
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

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count, required this.color});
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.warning_amber_rounded, size: 11, color: color),
        const SizedBox(width: 3),
        Text(
          '$count',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
        ),
      ],
    ),
  );
}
