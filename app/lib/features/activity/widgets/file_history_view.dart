import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/activity.dart';
import '../../../domain/entities/video_item.dart';
import '../../../l10n/app_localizations.dart';
import '../../library/library_controller.dart';
import '../../library/widgets/item_menu.dart';
import '../activity_text.dart';
import '../file_history.dart';

String historyStageLabel(AppLocalizations l10n, HistoryStage stage) => switch (stage) {
  HistoryStage.open => l10n.historyOpen,
  HistoryStage.preview => l10n.historyPreview,
  HistoryStage.frames => l10n.historyFrames,
  HistoryStage.topics => l10n.historyTopics,
  HistoryStage.speech => l10n.historySpeech,
  HistoryStage.scenes => l10n.historyScenes,
  HistoryStage.image => l10n.historyImage,
  HistoryStage.outlines => l10n.historyOutlines,
};

IconData _stageIcon(HistoryStage stage) => switch (stage) {
  HistoryStage.open => Icons.file_open_outlined,
  HistoryStage.preview => Icons.slow_motion_video_rounded,
  HistoryStage.frames => Icons.view_carousel_outlined,
  HistoryStage.topics => Icons.sell_outlined,
  HistoryStage.speech => Icons.graphic_eq_rounded,
  HistoryStage.scenes => Icons.subject_rounded,
  HistoryStage.image => Icons.auto_awesome_outlined,
  HistoryStage.outlines => Icons.gesture_rounded,
};

/// The Activity page for everyone: one entry per file, and when opened a time-lapse of
/// what was done to it and how long each step took. No logs or model names (developer
/// mode shows those).
class FileHistoryList extends ConsumerWidget {
  const FileHistoryList({super.key, required this.records, required this.now, this.openPath});

  final List<ActivityRecord> records;
  final DateTime now;

  /// Opened at first (from a file's "History").
  final String? openPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final histories = fileHistories(records);
    final store = ref.watch(libraryProvider).store;
    if (histories.isEmpty) {
      final theme = Theme.of(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timeline_rounded, size: 40, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: Gap.md),
              Text(l10n.activityEmptyTitle, style: theme.textTheme.titleMedium),
              const SizedBox(height: Gap.xs),
              Text(
                l10n.historyEmptyBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(context.gutter, Gap.sm, context.gutter, Gap.xxl),
      itemCount: histories.length,
      separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
      itemBuilder: (context, i) {
        final item = store.byPath(histories[i].path);
        return ItemContextMenu(
          item: item,
          onOpen: item == null ? null : () => context.push(item.isImage ? '/local/image/${item.id}' : '/local/video/${item.id}'),
          child: _FileHistoryCard(
            key: ValueKey(histories[i].path),
            history: histories[i],
            item: item,
            now: now,
            initiallyOpen: histories[i].path == openPath,
          ),
        );
      },
    );
  }
}

class _FileHistoryCard extends StatefulWidget {
  const _FileHistoryCard({
    super.key,
    required this.history,
    required this.item,
    required this.now,
    required this.initiallyOpen,
  });

  final FileHistory history;
  final VideoItem? item;
  final DateTime now;
  final bool initiallyOpen;

  @override
  State<_FileHistoryCard> createState() => _FileHistoryCardState();
}

class _FileHistoryCardState extends State<_FileHistoryCard> {
  late bool _open = widget.initiallyOpen;

  @override
  void initState() {
    super.initState();
    if (widget.initiallyOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 250));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final h = widget.history;
    final steps = h.steps();
    final current = steps.where((s) => s.status == StepStatus.running).lastOrNull;
    final status = h.status;
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    final String line;
    switch (status) {
      case ActivityStatus.running:
        final detail = current?.detail;
        line = current == null
            ? l10n.historyWorking
            : '${historyStageLabel(l10n, current.stage)}${detail != null ? ' · $detail' : ''}';
      case ActivityStatus.succeeded:
        line = l10n.historyReadyIn(formatDuration(h.elapsed(widget.now)));
      case ActivityStatus.cancelled:
        line = l10n.historyStopped;
      case ActivityStatus.failed:
        line = '${l10n.historyFailed} · ${failureHint(l10n, h.latest.errorCode, h.latest.errorMessage)}';
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.all(Gap.md),
              child: Row(
                children: [
                  _Poster(item: widget.item),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          h.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            _StatusDot(status: status),
                            const SizedBox(width: Gap.xs + 2),
                            Expanded(
                              child: Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: muted),
                            ),
                          ],
                        ),
                        if (status == ActivityStatus.running) ...[
                          const SizedBox(height: Gap.sm),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: current == null || current.fraction <= 0 ? null : current.fraction,
                              minHeight: 3,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_when(l10n, h.latest.startedAt, widget.now), style: muted),
                      Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                    ],
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: _open
                ? _Timeline(history: h, steps: steps, now: widget.now)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  static String _when(AppLocalizations l10n, DateTime t, DateTime now) {
    final d = now.difference(t);
    if (d.inMinutes < 1) return l10n.historyJustNow;
    if (d.inHours < 1) return l10n.historyMinutesAgo(d.inMinutes);
    if (d.inDays < 1 && now.day == t.day) return formatTimeOfDay(t);
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }
}

/// The steps as a vertical time-lapse: when each began, what it was, how long it took.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.history, required this.steps, required this.now});

  final FileHistory history;
  final List<HistoryStep> steps;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final status = history.status;
    final rows = <Widget>[
      for (final (i, s) in steps.indexed)
        _TimelineRow(
          time: formatTimeOfDay(s.start),
          icon: _stageIcon(s.stage),
          label: historyStageLabel(l10n, s.stage),
          detail: s.status == StepStatus.running ? s.detail : null,
          trailing: s.status == StepStatus.running
              ? formatPercent(s.fraction)
              : s.status == StepStatus.done
              ? formatDuration(s.elapsed(now))
              : null,
          state: switch (s.status) {
            StepStatus.done => _RowState.done,
            StepStatus.running => _RowState.running,
            _ => _RowState.failed,
          },
          first: i == 0,
          last: false,
          style: muted,
        ),
      _TimelineRow(
        time: history.latest.endedAt == null ? '' : formatTimeOfDay(history.latest.endedAt!),
        icon: switch (status) {
          ActivityStatus.succeeded => Icons.check_circle_rounded,
          ActivityStatus.running => Icons.more_horiz_rounded,
          ActivityStatus.cancelled => Icons.pause_circle_outline_rounded,
          ActivityStatus.failed => Icons.error_outline_rounded,
        },
        label: switch (status) {
          ActivityStatus.succeeded => l10n.historyReady,
          ActivityStatus.running => l10n.historyWorking,
          ActivityStatus.cancelled => l10n.historyStopped,
          ActivityStatus.failed => l10n.historyFailed,
        },
        trailing: status == ActivityStatus.running ? null : formatDuration(history.elapsed(now)),
        state: switch (status) {
          ActivityStatus.succeeded => _RowState.done,
          ActivityStatus.running => _RowState.pending,
          _ => _RowState.failed,
        },
        first: steps.isEmpty,
        last: true,
        emphasize: true,
        style: muted,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
    );
  }
}

enum _RowState { done, running, pending, failed }

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.time,
    required this.icon,
    required this.label,
    required this.state,
    required this.first,
    required this.last,
    required this.style,
    this.detail,
    this.trailing,
    this.emphasize = false,
  });

  final String time;
  final IconData icon;
  final String label;
  final String? detail;
  final String? trailing;
  final _RowState state;
  final bool first, last, emphasize;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (state) {
      _RowState.done => StatusPalette.success,
      _RowState.running => theme.colorScheme.primary,
      _RowState.pending => theme.colorScheme.onSurfaceVariant,
      _RowState.failed => StatusPalette.error,
    };
    final line = theme.colorScheme.outlineVariant;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 44,
            child: Padding(
              padding: const EdgeInsets.only(top: Gap.sm + 2),
              child: Text(time, style: style, textAlign: TextAlign.right),
            ),
          ),
          SizedBox(
            width: 36,
            child: Column(
              children: [
                Container(width: 2, height: Gap.sm, color: first ? Colors.transparent : line),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
                  child: state == _RowState.running
                      ? Padding(
                          padding: const EdgeInsets.all(5),
                          child: CircularProgressIndicator(strokeWidth: 2, color: color),
                        )
                      : Icon(icon, size: 14, color: color),
                ),
                Expanded(child: Container(width: 2, color: last ? Colors.transparent : line)),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: Gap.sm + 2, bottom: Gap.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: emphasize ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  if (detail != null) Text(detail!, style: style),
                ],
              ),
            ),
          ),
          if (trailing != null)
            Padding(
              padding: const EdgeInsets.only(top: Gap.sm + 2, left: Gap.sm),
              child: Text(trailing!, style: style),
            ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});
  final ActivityStatus status;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: statusColor(context, status), shape: BoxShape.circle),
  );
}

class _Poster extends StatelessWidget {
  const _Poster({required this.item});
  final VideoItem? item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final poster = item?.posterPath;
    final placeholder = Container(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Icon(
        item?.isImage ?? false ? Icons.image_outlined : Icons.movie_outlined,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 56,
        height: 56,
        child: poster == null
            ? placeholder
            : Image.file(File(poster), fit: BoxFit.cover, cacheWidth: 168, errorBuilder: (_, _, _) => placeholder),
      ),
    );
  }
}
