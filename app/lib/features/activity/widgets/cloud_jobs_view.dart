import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';
import '../../cloud/cloud_clipboard.dart' show cloudJobLabel;

/// The project's processing jobs in Easy MAM Cloud (as the web's Activity page): waiting and
/// running ones (read again every few seconds) or finished ones; pause, resume, run again.
class CloudJobsView extends ConsumerStatefulWidget {
  const CloudJobsView({super.key});

  @override
  ConsumerState<CloudJobsView> createState() => _CloudJobsViewState();
}

class _CloudJobsViewState extends ConsumerState<CloudJobsView> {
  var _finished = false;
  List<CloudJob>? _jobs;
  String? _error;
  Timer? _again;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _again = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_finished) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final jobs = await ref.read(cloudApiProvider).jobs(finished: _finished);
      if (mounted) {
        setState(() {
          _jobs = jobs;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _change(Future<void> Function() change) async {
    try {
      await change();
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
    final api = ref.read(cloudApiProvider);
    final jobs = _jobs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.md, Gap.sm),
          child: Row(
            children: [
              MamSegmented<bool>(
                segments: [
                  MamSegment(value: false, label: l10n.jobsRunning),
                  MamSegment(value: true, label: l10n.jobsFinished),
                ],
                selected: _finished,
                onChanged: (f) {
                  setState(() {
                    _finished = f;
                    _jobs = null;
                  });
                  unawaited(_load());
                },
              ),
              const Spacer(),
              MamButton.icon(icon: LucideIcons.refreshCw, tooltip: l10n.refresh, onPressed: () => unawaited(_load())),
            ],
          ),
        ),
        Expanded(
          child: _error != null && jobs == null
              ? Center(
                  child: Text(_error!, style: TextStyle(color: c.danger)),
                )
              : jobs == null
              ? const Center(child: CircularProgressIndicator())
              : jobs.isEmpty
              ? Center(
                  child: Text(l10n.jobsEmpty, style: theme.textTheme.bodyMedium?.copyWith(color: c.fgFaint)),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.xl),
                  itemCount: jobs.length,
                  separatorBuilder: (_, _) => Divider(height: 1, color: c.line),
                  itemBuilder: (context, i) {
                    final j = jobs[i];
                    final status = j.done
                        ? Pill(
                            label: j.failed ? j.result : (j.result.isEmpty ? '✓' : j.result),
                            color: j.failed ? c.danger : c.ready,
                          )
                        : !j.active
                        ? Pill(label: l10n.jobsPause, color: c.warn)
                        : Pill(label: '${j.progress.round()}%', color: c.accent, dot: true);
                    return ContextMenuRegion<String>(
                      title: j.file,
                      items: (_) => [
                        if (!j.done && j.active)
                          NativeMenuItem(value: 'pause', icon: Icons.pause_rounded, label: l10n.jobsPause),
                        if (!j.done && !j.active)
                          NativeMenuItem(value: 'resume', icon: Icons.play_arrow_rounded, label: l10n.jobsResume),
                        if (j.done || j.failed)
                          NativeMenuItem(value: 'retry', icon: Icons.replay_rounded, label: l10n.jobsRetry),
                      ],
                      onSelected: (v) => unawaited(
                        _change(
                          () => switch (v) {
                            'pause' => api.setJobsActive([j.id], false),
                            'resume' => api.setJobsActive([j.id], true),
                            _ => api.retryJob(j.id, force: !j.failed),
                          },
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                        child: Row(
                          children: [
                            Icon(LucideIcons.cpu, size: 16, color: c.fgFaint),
                            const SizedBox(width: Gap.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(j.file, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      cloudJobLabel(context, j.type, j.typeName),
                                      if (j.created != null)
                                        MaterialLocalizations.of(context).formatShortDate(j.created!.toLocal()),
                                    ].join(' · '),
                                    style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint),
                                  ),
                                  if (!j.done && j.active) ...[
                                    const SizedBox(height: 4),
                                    LinearProgressIndicator(value: (j.progress / 100).clamp(0, 1)),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: Gap.md),
                            status,
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// The project's activity log (who did what, when), a page at a time.
class CloudHistoryView extends ConsumerStatefulWidget {
  const CloudHistoryView({super.key});

  @override
  ConsumerState<CloudHistoryView> createState() => _CloudHistoryViewState();
}

class _CloudHistoryViewState extends ConsumerState<CloudHistoryView> {
  final _entries = <CloudHistoryEntry>[];
  var _page = 0;
  var _more = true;
  var _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading || !_more) return;
    setState(() => _loading = true);
    try {
      final (items, more) = await ref.read(cloudApiProvider).history(page: _page);
      if (!mounted) return;
      setState(() {
        _entries.addAll(items);
        _more = more;
        _page++;
      });
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final theme = Theme.of(context);
    if (_error != null && _entries.isEmpty) {
      return Center(
        child: Text(_error!, style: TextStyle(color: c.danger)),
      );
    }
    if (_entries.isEmpty) {
      return Center(
        child: _loading
            ? const CircularProgressIndicator()
            : Text(l10n.historyEmpty, style: theme.textTheme.bodyMedium?.copyWith(color: c.fgFaint)),
      );
    }
    final date = MaterialLocalizations.of(context);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.xl),
      itemCount: _entries.length + (_more ? 1 : 0),
      separatorBuilder: (_, _) => Divider(height: 1, color: c.line),
      itemBuilder: (context, i) {
        if (i == _entries.length) {
          return Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: Center(
              child: MamButton(label: l10n.historyMore, onPressed: _loading ? null : () => unawaited(_load())),
            ),
          );
        }
        final e = _entries[i];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.sm),
          child: Row(
            children: [
              Icon(
                e.ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
                size: 16,
                color: e.ok ? c.ready : c.danger,
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.description.isEmpty ? e.actionLabel : '${e.actionLabel} · ${e.description}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      [
                        if (e.user.isNotEmpty) e.user,
                        if (e.date != null)
                          '${date.formatShortDate(e.date!.toLocal())} ${date.formatTimeOfDay(TimeOfDay.fromDateTime(e.date!.toLocal()))}',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
