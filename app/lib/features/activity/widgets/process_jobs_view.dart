import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';
import 'ops_common.dart';

/// Proxy, thumbnail, fingerprint and other jobs of the cloud's process servers (the web's
/// `ProcessJobs`): live while running (read again every few seconds), history once done.
class ProcessJobsView extends ConsumerStatefulWidget {
  const ProcessJobsView({super.key});

  @override
  ConsumerState<ProcessJobsView> createState() => _ProcessJobsViewState();
}

class _ProcessJobsViewState extends ConsumerState<ProcessJobsView> {
  var _finished = false;
  var _range = OpsRange.last(const Duration(hours: 24));
  CloudJobState? _state;
  var _text = '';
  var _sel = <String>{};
  List<CloudJob>? _jobs;
  String? _error;
  var _forbidden = false;
  var _fetching = false;
  DateTime? _updatedAt;
  var _busy = false;
  Timer? _again;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _again = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_finished && mounted) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_fetching) return;
    setState(() => _fetching = true);
    final (from, to) = _range.query;
    try {
      final jobs = await ref.read(cloudApiProvider).jobs(finished: _finished, from: from, to: to);
      if (mounted) {
        setState(() {
          _jobs = jobs;
          _error = null;
          _updatedAt = DateTime.now();
        });
      }
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _forbidden = e.status == 403;
        });
      }
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggle(List<CloudJob> list, bool active) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await ref.read(cloudApiProvider).setJobsActive([for (final j in list) j.id], active);
      if (mounted) _say(active ? l10n.pgJobsResumed(list.length) : l10n.pgJobsPaused(list.length));
    } on CloudException catch (e) {
      if (mounted) _say('${l10n.pgJobsChangeFailed}: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  Future<void> _retry(List<CloudJob> list, {required bool force}) async {
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    var ok = 0, failed = 0;
    setState(() => _busy = true);
    for (final j in list) {
      try {
        await api.retryJob(j.id, force: force);
        ok++;
      } on CloudException {
        failed++;
      }
    }
    if (mounted) {
      setState(() => _busy = false);
      if (ok > 0) _say(l10n.pgJobsQueuedAgain(ok));
      if (failed > 0) _say(l10n.pgJobsRetryFailed(failed));
    }
    await _load();
  }

  String _stateLabel(CloudJobState s) {
    final l10n = context.l10n;
    return switch (s) {
      CloudJobState.active => l10n.pgJobRunning,
      CloudJobState.pending => l10n.pgJobQueued,
      CloudJobState.completed => l10n.pgJobDone,
      CloudJobState.failed => l10n.pgJobFailed,
    };
  }

  static Tone _tone(CloudJobState s) => switch (s) {
    CloudJobState.active => Tone.onair,
    CloudJobState.pending => Tone.cued,
    CloudJobState.completed => Tone.ready,
    CloudJobState.failed => Tone.danger,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    ref.listen(cloudAccountProvider.select((a) => a.project?.id), (_, _) => unawaited(_load()));
    final all = _jobs ?? const <CloudJob>[];
    const states = [CloudJobState.active, CloudJobState.pending, CloudJobState.failed, CloudJobState.completed];
    final q = _text.trim().toLowerCase();
    final rows = [
      for (final j in all)
        if ((_state == null || j.state == _state) &&
            (q.isEmpty || '${j.file} ${j.typeToken} ${j.server}'.toLowerCase().contains(q)))
          j,
    ];
    final selected = [
      for (final j in rows)
        if (_sel.contains('${j.id}')) j,
    ];
    final failedSelected = selected.where((j) => j.state == CloudJobState.failed).toList();
    final now = DateTime.now();

    final columns = <MamGridColumn<CloudJob>>[
      MamGridColumn(
        id: 'state',
        header: l10n.pgColStatus,
        width: 96,
        value: (j) => j.state.name,
        cell: (context, j) => j.paused
            ? ToneBadge(l10n.pgJobPaused, tone: Tone.warn)
            : ToneBadge(_stateLabel(j.state), tone: _tone(j.state), dot: j.state == CloudJobState.active),
      ),
      MamGridColumn(id: 'file', header: l10n.pgColFile, width: 320, value: (j) => j.file),
      MamGridColumn(id: 'type', header: l10n.pgColJob, width: 170, value: (j) => formatToken(j.typeToken)),
      MamGridColumn(
        id: 'server',
        header: l10n.pgColServer,
        width: 130,
        value: (j) => j.server.isEmpty ? '—' : j.server,
      ),
      MamGridColumn(
        id: 'created',
        header: l10n.pgColCreated,
        width: 150,
        mono: true,
        value: (j) => j.created,
        cell: (context, j) => Text(
          formatDateTime(j.created, seconds: false),
          style: MamType.mono(size: MamType.sm, color: c.fg),
        ),
      ),
      MamGridColumn(id: 'elapsed', header: l10n.pgColElapsed, width: 84, mono: true, value: (j) => j.elapsed(now)),
      MamGridColumn(
        id: 'progress',
        header: l10n.pgColProgress,
        width: 170,
        value: (j) => j.progress,
        cell: (context, j) {
          final p = j.state == CloudJobState.completed ? 100 : j.progress.clamp(0, 100).round();
          return Row(
            children: [
              Expanded(
                child: MamMeter(
                  value: p.toDouble(),
                  max: 100,
                  tone: j.state == CloudJobState.failed
                      ? Tone.danger
                      : (j.state == CloudJobState.completed ? Tone.ready : Tone.info),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 36,
                child: Text(
                  '$p%',
                  textAlign: TextAlign.right,
                  style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                ),
              ),
            ],
          );
        },
      ),
      MamGridColumn(id: 'result', header: l10n.pgColResult, width: 160, value: (j) => j.result),
      MamGridColumn(
        id: 'priority',
        header: l10n.pgColPriority,
        width: 80,
        value: (j) => j.priority ?? 0,
        cell: (context, j) => Text(_priority(context, j.priority)),
      ),
    ];

    List<MamMenuEntry> rowMenu(CloudJob row, List<CloudJob> list) {
      final target = list.isEmpty ? [row] : list;
      final failed = target.where((j) => j.state == CloudJobState.failed).toList();
      final done = target.where((j) => j.state == CloudJobState.completed).toList();
      return [
        if (!_finished) ...[
          MamMenuItem(
            label: l10n.pgJobPause,
            icon: LucideIcons.pause,
            onSelect: () => unawaited(_toggle(target, false)),
          ),
          MamMenuItem(
            label: l10n.pgJobResume,
            icon: LucideIcons.play,
            onSelect: () => unawaited(_toggle(target, true)),
          ),
          const MamMenuSeparator(),
        ],
        MamMenuItem(
          label: l10n.pgJobRetry,
          icon: LucideIcons.rotateCcw,
          onSelect: failed.isEmpty ? null : () => unawaited(_retry(failed, force: false)),
        ),
        MamMenuItem(
          label: l10n.pgJobRunAgain,
          icon: LucideIcons.rotateCcw,
          onSelect: done.isEmpty ? null : () => unawaited(_retry(done, force: true)),
        ),
        const MamMenuSeparator(),
        MamMenuItem(
          label: l10n.pgJobCopyFile,
          icon: LucideIcons.copy,
          onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: row.file))),
        ),
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsToolbar(
          filters: [
            MamSegmented<bool>(
              segments: [
                MamSegment(value: false, label: l10n.pgJobsInProgress),
                MamSegment(value: true, label: l10n.pgJobsCompleted),
              ],
              selected: _finished,
              onChanged: (v) {
                setState(() {
                  _finished = v;
                  _state = null;
                  _sel = {};
                  _jobs = null;
                });
                unawaited(_load());
              },
            ),
            OpsRangeBar(
              value: _range,
              onChanged: (r) {
                setState(() => _range = r);
                unawaited(_load());
              },
            ),
          ],
          trailing: [
            OpsFreshness(
              updatedAt: _updatedAt,
              fetching: _fetching,
              live: !_finished,
              onRefresh: () => unawaited(_load()),
            ),
          ],
        ),
        OpsToolbar(
          filters: [
            MamSegmented<CloudJobState?>(
              segments: [
                MamSegment(value: null, label: l10n.pgAll, count: all.length),
                for (final s in states)
                  MamSegment(value: s, label: _stateLabel(s), count: all.where((j) => j.state == s).length),
              ],
              selected: _state,
              onChanged: (v) => setState(() => _state = v),
            ),
            MamFilterInput(placeholder: l10n.pgJobFilter, onChanged: (v) => setState(() => _text = v)),
          ],
          trailing: [
            if (!_finished) ...[
              if (selected.isNotEmpty)
                Text(
                  l10n.pgJobsSelected(selected.length),
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
              MamButton(
                label: l10n.pgJobPause,
                icon: LucideIcons.pause,
                tooltip: selected.isEmpty ? l10n.pgSelectJobsFirst : null,
                onPressed: selected.isEmpty || _busy ? null : () => unawaited(_toggle(selected, false)),
              ),
              MamButton(
                label: l10n.pgJobResume,
                icon: LucideIcons.play,
                tooltip: selected.isEmpty ? l10n.pgSelectJobsFirst : null,
                onPressed: selected.isEmpty || _busy ? null : () => unawaited(_toggle(selected, true)),
              ),
            ],
            MamButton(
              label: l10n.pgJobRetry,
              icon: LucideIcons.rotateCcw,
              tooltip: failedSelected.isEmpty ? l10n.pgSelectFailedFirst : null,
              onPressed: failedSelected.isEmpty || _busy ? null : () => unawaited(_retry(failedSelected, force: false)),
            ),
          ],
        ),
        Expanded(
          child: _error != null && _jobs == null
              ? MamErrorState(
                  message: _error!,
                  what: l10n.pgJobsWhat,
                  forbidden: _forbidden,
                  onRetry: () => unawaited(_load()),
                )
              : MamPageGrid<CloudJob>(
                  storageKey: 'jobs.process',
                  exportName: 'process-jobs',
                  data: rows,
                  loading: _jobs == null,
                  columns: columns,
                  rowHeight: 30,
                  rowId: (j) => '${j.id}',
                  selection: _sel,
                  onSelectionChanged: (ids) => setState(() => _sel = ids),
                  rowMenu: rowMenu,
                  empty: MamEmpty(
                    title: all.isNotEmpty
                        ? l10n.pgJobsNoMatch
                        : (_finished ? l10n.pgJobsNoneCompleted : l10n.pgJobsNothingRunning),
                  ),
                  footer: Text(
                    l10n.pgJobsCount(rows.length),
                    style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                  ),
                ),
        ),
      ],
    );
  }

  static String _priority(BuildContext context, int? p) {
    final l10n = context.l10n;
    return switch (p) {
      1 => l10n.pgPriorityHigh,
      2 => l10n.pgPriorityNormal,
      3 => l10n.pgPriorityLow,
      4 => l10n.pgPriorityManual,
      _ => '—',
    };
  }
}
