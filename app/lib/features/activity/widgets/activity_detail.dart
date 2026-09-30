import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/layout/breakpoints.dart';
import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/activity.dart';
import '../../../shared/widgets/pill.dart';
import '../activity_text.dart';
import 'log_line.dart';

enum _LevelFilter { all, info, problems }

/// Everything about one process: outcome, settings, steps and its log.
class ActivityDetail extends StatefulWidget {
  const ActivityDetail({super.key, required this.record, required this.now, this.leading});

  final ActivityRecord record;
  final DateTime now;

  /// Shown before the title (a back button in the narrow layout).
  final Widget? leading;

  @override
  State<ActivityDetail> createState() => _ActivityDetailState();
}

class _ActivityDetailState extends State<ActivityDetail> {
  var _level = _LevelFilter.all;
  String? _stage; // null = all steps

  @override
  void didUpdateWidget(ActivityDetail old) {
    super.didUpdateWidget(old);
    if (old.record.id != widget.record.id) {
      _level = _LevelFilter.all;
      _stage = null;
    }
  }

  void _copy(String text, String done) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final r = widget.record;
    final now = widget.now;
    final entries = r.entries.where((e) {
      if (_stage != null && e.stage != _stage) return false;
      return switch (_level) {
        _LevelFilter.all => true,
        _LevelFilter.info => e.level.index >= LogLevel.info.index,
        _LevelFilter.problems => e.level.index >= LogLevel.warn.index,
      };
    }).toList();
    // Lines grouped under the step they belong to (a header each time the step changes).
    final rows = <Object>[];
    String? lastStage;
    for (final e in entries) {
      if (_stage == null && e.stage != null && e.stage != lastStage) rows.add(stageLabel(l10n, e.stage!));
      lastStage = e.stage;
      rows.add(e);
    }
    final step = r.currentStep;
    final stalled = r.isRunning && step != null && now.difference(step.lastChangeAt) > stallAfter;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, 0),
          sliver: SliverList.list(
            children: [
              _Header(
                record: r,
                now: now,
                leading: widget.leading,
                onCopy: () => _copy(activityReport(context, r, now: now), l10n.activityReportCopied),
              ),
              const SizedBox(height: Gap.lg),
              if (r.status == ActivityStatus.failed) ...[
                _Notice(
                  color: StatusPalette.error,
                  icon: Icons.error_outline_rounded,
                  title: l10n.activityWhatWentWrong,
                  body: r.errorMessage ?? statusLabel(l10n, r.status),
                  footerTitle: l10n.activitySuggestion,
                  footer: failureHint(l10n, r.errorCode, r.errorMessage),
                ),
                const SizedBox(height: Gap.lg),
              ],
              if (stalled) ...[
                _Notice(
                  color: StatusPalette.warning,
                  icon: Icons.hourglass_top_rounded,
                  title: l10n.activityStalledTitle(formatDuration(now.difference(step.lastChangeAt))),
                  body: l10n.activityStalledBody(stageLabel(l10n, step.stage)),
                ),
                const SizedBox(height: Gap.lg),
              ],
              if (r.status == ActivityStatus.succeeded && r.summary != null) ...[
                _Outcome(text: r.summary!),
                const SizedBox(height: Gap.lg),
              ],
              if (r.context.isNotEmpty) ...[
                _SectionTitle(l10n.activitySettingsTitle),
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  children: [for (final e in r.context.entries) _KeyValue(name: e.key, value: e.value)],
                ),
                const SizedBox(height: Gap.xl),
              ],
              if (r.steps.isNotEmpty) ...[
                _SectionTitle(l10n.activityStepsTitle),
                Card(
                  child: Column(
                    children: [
                      for (final (i, s) in r.steps.indexed) ...[
                        if (i > 0) const Divider(indent: Gap.lg, endIndent: Gap.lg),
                        _StepRow(
                          number: i + 1,
                          step: s,
                          now: now,
                          entries: r.entries.where((e) => e.stage == s.stage).toList(),
                          selected: _stage == s.stage,
                          onShowLog: () => setState(() => _stage = _stage == s.stage ? null : s.stage),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Gap.xl),
              ],
              _LogToolbar(
                count: entries.length,
                level: _level,
                onLevel: (v) => setState(() => _level = v),
                stages: {for (final s in r.steps) s.stage}.toList(),
                stage: _stage,
                onStage: (v) => setState(() => _stage = v),
                onCopy: entries.isEmpty ? null : () => _copy(logText(entries), l10n.activityLogCopied),
              ),
              const SizedBox(height: Gap.sm),
            ],
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.xxl),
          sliver: entries.isEmpty
              ? SliverToBoxAdapter(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(Gap.lg),
                      child: Text(
                        l10n.activityNoLogLines,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ),
                )
              : DecoratedSliver(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.colorScheme.outline),
                  ),
                  sliver: SliverPadding(
                    padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                    sliver: SliverList.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, i) => switch (rows[i]) {
                        final ActivityEntry e => LogLine(entry: e),
                        final String step => _LogStepHeader(label: step, first: i == 0),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.record, required this.now, required this.onCopy, this.leading});

  final ActivityRecord record;
  final DateTime now;
  final VoidCallback onCopy;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = record;
    final color = statusColor(context, r.status);
    // Phones: an icon for the report, and no internal file paths.
    final compact = WindowSize.of(context).isCompact;
    final timing = r.isRunning
        ? l10n.activityRunningFor(formatDuration(r.elapsed(now)))
        : l10n.activityTook(formatDuration(r.elapsed(now)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: Gap.sm)],
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(kindIcon(r.kind), size: 20, color: scheme.primary),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(kindLabel(l10n, r.kind), style: theme.textTheme.titleMedium)),
                      const SizedBox(width: Gap.sm),
                      Pill(
                        label: statusLabel(l10n, r.status),
                        color: color,
                        filled: true,
                        icon: switch (r.status) {
                          ActivityStatus.running => Icons.autorenew_rounded,
                          ActivityStatus.succeeded => Icons.check_rounded,
                          ActivityStatus.failed => Icons.close_rounded,
                          ActivityStatus.cancelled => Icons.remove_rounded,
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  SelectableText(r.subject, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 2),
                  Text(
                    [
                      l10n.activityStartedAt(formatTimeOfDay(r.startedAt)),
                      timing,
                      if (r.warningCount > 0) l10n.activityWarnings(r.warningCount),
                      if (r.errorCount > 0) l10n.activityErrors(r.errorCount),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  if (r.subjectPath != null && r.subjectPath != r.subject && !compact)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: SelectableText(
                        r.subjectPath!,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, fontSize: 11.5),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: Gap.md),
            if (compact)
              IconButton(tooltip: l10n.activityCopyReport, onPressed: onCopy, icon: const Icon(Icons.copy_rounded))
            else
              OutlinedButton.icon(
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(l10n.activityCopyReport),
              ),
          ],
        ),
      ],
    );
  }
}

class _LogStepHeader extends StatelessWidget {
  const _LogStepHeader({required this.label, required this.first});
  final String label;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(Gap.lg, first ? Gap.xs : Gap.md, Gap.lg, Gap.xs),
      child: Row(
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: Gap.sm),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: Gap.xs, bottom: Gap.sm),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

/// Tinted panel for a failure or a stalled step.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.color,
    required this.icon,
    required this.title,
    required this.body,
    this.footerTitle,
    this.footer,
  });

  final Color color;
  final IconData icon;
  final String title;
  final String body;
  final String? footerTitle;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Gap.lg),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: color),
                ),
                const SizedBox(height: Gap.xs),
                SelectableText(body, style: theme.textTheme.bodyMedium),
                if (footer != null) ...[
                  const SizedBox(height: Gap.md),
                  Text(footerTitle ?? '', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(footer!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
      decoration: BoxDecoration(
        color: StatusPalette.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline_rounded, size: 18, color: StatusPalette.success),
          const SizedBox(width: Gap.md),
          Expanded(child: SelectableText(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue({required this.name, required this.value});
  final String name;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.xs + 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$name  ',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ],
        ),
        style: theme.textTheme.bodySmall,
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.step,
    required this.now,
    required this.entries,
    required this.selected,
    required this.onShowLog,
  });

  final int number;
  final ActivityStep step;
  final DateTime now;
  final List<ActivityEntry> entries;
  final bool selected;
  final VoidCallback onShowLog;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final running = step.status == StepStatus.running;
    final warnings = entries.where((e) => e.level == LogLevel.warn).length;
    final errors = entries.where((e) => e.level == LogLevel.error).length;
    final description = stageDescription(l10n, step.stage);

    final Widget glyph = switch (step.status) {
      StepStatus.running => SizedBox.square(
        dimension: 22,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            value: step.fraction > 0 && step.fraction < 1 ? step.fraction : null,
          ),
        ),
      ),
      StepStatus.done => const Icon(Icons.check_circle_rounded, size: 22, color: StatusPalette.success),
      StepStatus.failed => const Icon(Icons.cancel_rounded, size: 22, color: StatusPalette.error),
      StepStatus.cancelled => Icon(Icons.do_not_disturb_on_outlined, size: 22, color: scheme.onSurfaceVariant),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Text('$number', textAlign: TextAlign.center, style: muted),
          ),
          const SizedBox(width: Gap.sm),
          glyph,
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        stageLabel(l10n, step.stage),
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      formatDuration(step.elapsed(now)),
                      style: muted?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
                if (description != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(description, style: muted),
                  ),
                if (running) ...[
                  const SizedBox(height: Gap.sm),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(minHeight: 5, value: step.fraction > 0 ? step.fraction : null),
                        ),
                      ),
                      const SizedBox(width: Gap.md),
                      Text(
                        [formatPercent(step.fraction), ?step.detail].join(' · '),
                        style: muted?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ],
                  ),
                ] else if (step.detail != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(step.detail!, style: muted),
                  ),
                if (entries.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.xs),
                    child: Wrap(
                      spacing: Gap.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (errors > 0)
                          Pill(label: l10n.activityErrors(errors), color: StatusPalette.error, filled: true),
                        if (warnings > 0)
                          Pill(label: l10n.activityWarnings(warnings), color: StatusPalette.warning, filled: true),
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                            textStyle: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          onPressed: onShowLog,
                          child: Text(selected ? l10n.activityShowAllLog : l10n.activityShowStepLog(entries.length)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LogToolbar extends StatelessWidget {
  const _LogToolbar({
    required this.count,
    required this.level,
    required this.onLevel,
    required this.stages,
    required this.stage,
    required this.onStage,
    required this.onCopy,
  });

  final int count;
  final _LevelFilter level;
  final ValueChanged<_LevelFilter> onLevel;
  final List<String> stages;
  final String? stage;
  final ValueChanged<String?> onStage;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Wrap(
      spacing: Gap.md,
      runSpacing: Gap.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: Gap.xs),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: l10n.activityLogTitle, style: theme.textTheme.titleSmall),
                TextSpan(
                  text: '  ${l10n.activityLines(count)}',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        SegmentedButton<_LevelFilter>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [
            ButtonSegment(value: _LevelFilter.all, label: Text(l10n.activityLevelAll)),
            ButtonSegment(value: _LevelFilter.info, label: Text(l10n.activityLevelInfo)),
            ButtonSegment(value: _LevelFilter.problems, label: Text(l10n.activityLevelProblems)),
          ],
          selected: {level},
          onSelectionChanged: (s) => onLevel(s.first),
        ),
        if (stages.length > 1)
          DropdownButton<String?>(
            value: stage,
            isDense: true,
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(10),
            style: theme.textTheme.bodyMedium,
            items: [
              DropdownMenuItem(value: null, child: Text(l10n.activityAllSteps)),
              for (final s in stages) DropdownMenuItem(value: s, child: Text(stageLabel(l10n, s))),
            ],
            onChanged: onStage,
          ),
        TextButton.icon(
          onPressed: onCopy,
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: Text(l10n.activityCopyLog),
        ),
      ],
    );
  }
}
