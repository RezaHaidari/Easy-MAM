import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/layout/breakpoints.dart';
import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/providers.dart';
import '../../shared/widgets/page_header.dart';
import '../settings/settings_controller.dart';
import 'activity_controller.dart';
import 'widgets/activity_detail.dart';
import 'widgets/activity_list.dart';
import 'widgets/engine_log_view.dart';
import 'widgets/file_history_view.dart';
import 'widgets/overview_view.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import 'widgets/export_jobs_view.dart';
import 'widgets/history_log_view.dart';
import 'widgets/process_jobs_view.dart';

enum _Tab { overview, processes, engine, cloudJobs, cloudHistory, cloudExports }

/// What was done to each file (everyone), or in developer mode every process the app
/// ran, step by step, plus the raw engine log.
class ActivityPage extends ConsumerStatefulWidget {
  const ActivityPage({super.key, this.videoPath});

  /// Opens the newest process about this video (from a library card).
  final String? videoPath;

  @override
  ConsumerState<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends ConsumerState<ActivityPage> {
  static const _splitMinWidth = 900.0;
  static const _listWidth = 380.0;

  // Opened for one file's history: that; developers see the running jobs; others the overview.
  late var _tab = widget.videoPath != null
      ? _Tab.processes
      : (ref.read(settingsProvider).developerMode
            ? _Tab.processes
            : (ref.read(cloudAccountProvider).signedIn ? _Tab.cloudJobs : _Tab.overview));
  var _filter = ActivityFilter.all;
  String? _selectedId;
  bool _appliedVideo = false;
  Timer? _ticker;
  var _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    // Running processes show live durations and "no progress" notices.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (ref.read(activityProvider).records.any((r) => r.isRunning)) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _clearHistory() async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.activityClearHistoryTitle,
      message: l10n.activityClearHistoryBody,
      confirmLabel: l10n.activityClearHistory,
    );
    if (ok == true) {
      ref.read(activityProvider.notifier).clearHistory();
      setState(() => _selectedId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(activityProvider);
    final settings = ref.watch(settingsProvider);
    _now = DateTime.now();

    if (!_appliedVideo && widget.videoPath != null) {
      final match = state.latestFor(widget.videoPath!);
      if (match != null) {
        _appliedVideo = true;
        _selectedId = match.id;
      }
    }
    final records = state.records;
    final selected = _selectedId == null ? null : state.byId(_selectedId!);
    final canClear = records.any((r) => !r.isRunning);
    // Signed in to Easy MAM Cloud: its processing jobs and history too.
    final cloud = ref.watch(cloudAccountProvider.select((a) => a.signedIn));

    // Everyone but developers: the web's Activity page (processing jobs, exports and the
    // project's history), with what was done on this device when on-device work is on.
    if (!settings.developerMode) {
      // The web's Exports tab: Cloud object-storage projects only.
      final exports = ref.watch(cloudAccountProvider.select((a) => a.project?.objectStorage ?? false));
      final tabs = [
        if (cloud) ...[_Tab.cloudJobs, if (exports) _Tab.cloudExports, _Tab.cloudHistory],
        // What was done on this device (the overview first when there is no cloud).
        if (settings.localLibrary || !cloud) ...[_Tab.overview, _Tab.processes],
      ];
      // The tab lives in the address (`?tab=processes|exports|history`), as on the web.
      final requested = switch (GoRouterState.of(context).uri.queryParameters['tab']) {
        'processes' => _Tab.cloudJobs,
        'exports' => _Tab.cloudExports,
        'history' => _Tab.cloudHistory,
        _ => null,
      };
      final tab = tabs.contains(requested) ? requested! : (tabs.contains(_tab) && requested == null ? _tab : tabs.first);
      String? query(_Tab t) => switch (t) {
        _Tab.cloudJobs => 'processes',
        _Tab.cloudExports => 'exports',
        _Tab.cloudHistory => 'history',
        _ => null,
      };
      String label(_Tab t) => switch (t) {
        _Tab.cloudJobs => l10n.pgTabProcessing,
        _Tab.cloudExports => l10n.pgTabExports,
        _Tab.cloudHistory => l10n.pgTabHistory,
        _Tab.processes => cloud ? l10n.pgTabDevice : l10n.activityTabHistory,
        _ => l10n.activityTabOverview,
      };
      return ColoredBox(
        color: context.mam.surface0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MamPageBar(
              title: l10n.pgActivityTitle,
              icon: LucideIcons.activity,
              actions: [
                if (canClear && tab == _Tab.processes)
                  MamButton(label: l10n.activityClearHistory, onPressed: _clearHistory),
              ],
            ),
            MamTabStrip(
              labels: [for (final t in tabs) label(t)],
              selected: tabs.indexOf(tab),
              onSelected: (i) {
                setState(() => _tab = tabs[i]);
                final q = query(tabs[i]);
                if (q != null) context.replace('/activity?tab=$q');
              },
            ),
            Expanded(
              child: switch (tab) {
                _Tab.cloudJobs => const ProcessJobsView(),
                _Tab.cloudExports => const ExportJobsView(),
                _Tab.cloudHistory => const HistoryLogView(),
                _Tab.overview => const OverviewView(),
                _ => FileHistoryList(records: records, now: _now, openPath: widget.videoPath),
              },
            ),
          ],
        ),
      );
    }

    final compact = WindowSize.of(context).isCompact;
    final mobile = ref.watch(platformServicesProvider).isMobile;
    final detailedLogs = settings.logLevel == 'debug';
    void setDetailedLogs(bool v) =>
        unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(logLevel: v ? 'debug' : 'info')));

    // Phones: a process opened from the list gets the whole screen.
    if (compact && _tab == _Tab.processes && selected != null) {
      return Padding(
        padding: const EdgeInsets.only(top: Gap.lg),
        child: ActivityDetail(
          key: ValueKey(selected.id),
          record: selected,
          now: _now,
          leading: IconButton(
            tooltip: l10n.activityBack,
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => setState(() => _selectedId = null),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: l10n.navActivity,
          subtitle: l10n.activitySubtitle,
          actions: compact
              ? const []
              : [
                  Tooltip(
                    message: l10n.activityDetailedLogsTooltip,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l10n.activityDetailedLogs, style: Theme.of(context).textTheme.bodyMedium),
                        const SizedBox(width: Gap.sm),
                        MamSwitch(value: detailedLogs, onChanged: setDetailedLogs),
                      ],
                    ),
                  ),
                  if (!mobile)
                    TextButton(
                      onPressed: () =>
                          unawaited(launchUrl(Uri.directory(ref.read(activityRepositoryProvider).location))),
                      child: Text(l10n.activityOpenFolder),
                    ),
                  TextButton(onPressed: canClear ? _clearHistory : null, child: Text(l10n.activityClearHistory)),
                ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.lg),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: MamSegmented<_Tab>(
                    segments: [
                      MamSegment(value: _Tab.overview, icon: Icons.insights_rounded, label: l10n.activityTabOverview),
                      MamSegment(
                        value: _Tab.processes,
                        icon: Icons.checklist_rounded,
                        label: l10n.activityTabProcesses,
                      ),
                      MamSegment(value: _Tab.engine, icon: Icons.terminal_rounded, label: l10n.activityTabEngineLog),
                      if (cloud) ...[
                        MamSegment(value: _Tab.cloudJobs, icon: Icons.cloud_sync_outlined, label: l10n.jobsTab),
                        MamSegment(
                          value: _Tab.cloudHistory,
                          icon: Icons.manage_history_rounded,
                          label: l10n.historyTab,
                        ),
                      ],
                    ],
                    selected: !cloud && _tab.index > 2 ? _Tab.processes : _tab,
                    onChanged: (s) => setState(() => _tab = s),
                  ),
                ),
              ),
              if (compact)
                MamMenuButton<String>(
                  tooltip: l10n.moreActions,
                  onSelected: (v) => switch (v) {
                    'logs' => setDetailedLogs(!detailedLogs),
                    _ => unawaited(_clearHistory()),
                  },
                  itemBuilder: (context) => [
                    NativeMenuItem(value: 'logs', checked: detailedLogs, label: l10n.activityDetailedLogs),
                    NativeMenuItem(value: 'clear', enabled: canClear, label: l10n.activityClearHistory),
                  ],
                ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: switch (_tab) {
            _Tab.overview => const OverviewView(),
            _Tab.cloudJobs when cloud => const ProcessJobsView(),
            _Tab.cloudHistory when cloud => const HistoryLogView(),
            _Tab.cloudExports when cloud => const ExportJobsView(),
            _Tab.engine => Padding(
              padding: const EdgeInsets.only(top: Gap.lg),
              child: EngineLogView(
                entries: state.engineLog,
                onClear: () => ref.read(activityProvider.notifier).clearEngineLog(),
              ),
            ),
            // (The cloud's tabs, signed out: the processes.)
            _Tab.processes || _Tab.cloudJobs || _Tab.cloudHistory || _Tab.cloudExports => LayoutBuilder(
              builder: (context, c) {
                final list = Padding(
                  padding: const EdgeInsets.only(top: Gap.lg),
                  child: ActivityList(
                    records: records,
                    filter: _filter,
                    onFilter: (f) => setState(() => _filter = f),
                    selectedId: selected?.id,
                    onSelect: (r) => setState(() => _selectedId = r.id),
                    now: _now,
                  ),
                );
                if (c.maxWidth < _splitMinWidth) {
                  if (selected == null) return list;
                  return Padding(
                    padding: const EdgeInsets.only(top: Gap.lg),
                    child: ActivityDetail(
                      record: selected,
                      now: _now,
                      leading: IconButton(
                        tooltip: l10n.activityBack,
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => setState(() => _selectedId = null),
                      ),
                    ),
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: _listWidth, child: list),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: selected == null
                          ? _SelectHint(hasRecords: records.isNotEmpty)
                          : Padding(
                              padding: const EdgeInsets.only(top: Gap.lg),
                              child: ActivityDetail(key: ValueKey(selected.id), record: selected, now: _now),
                            ),
                    ),
                  ],
                );
              },
            ),
          },
        ),
      ],
    );
  }
}

class _SelectHint extends StatelessWidget {
  const _SelectHint({required this.hasRecords});
  final bool hasRecords;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.touch_app_outlined, size: 32, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: Gap.sm),
          Text(
            hasRecords ? context.l10n.activitySelectHint : context.l10n.activityEmptyTitle,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
