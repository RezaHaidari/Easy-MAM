import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../../shared/widgets/native_menu.dart';

enum _Tab { overview, processes, engine }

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
  late var _tab = widget.videoPath == null && !ref.read(settingsProvider).developerMode
      ? _Tab.overview
      : _Tab.processes;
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.activityClearHistoryTitle),
        content: Text(l10n.activityClearHistoryBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.activityClearHistory)),
        ],
      ),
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

    // Everyone but developers: what was done to each file, without logs or model names.
    if (!settings.developerMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: l10n.navActivity,
            subtitle: l10n.historySubtitle,
            actions: [
              if (canClear && _tab != _Tab.overview)
                WindowSize.of(context).isCompact
                    ? IconButton(
                        tooltip: l10n.activityClearHistory,
                        icon: const Icon(Icons.delete_sweep_outlined),
                        onPressed: _clearHistory,
                      )
                    : TextButton(onPressed: _clearHistory, child: Text(l10n.activityClearHistory)),
            ],
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.md),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<_Tab>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: _Tab.overview,
                    icon: const Icon(Icons.insights_rounded, size: 18),
                    label: Text(l10n.activityTabOverview),
                  ),
                  ButtonSegment(
                    value: _Tab.processes,
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: Text(l10n.activityTabHistory),
                  ),
                ],
                selected: {_tab == _Tab.overview ? _Tab.overview : _Tab.processes},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _tab == _Tab.overview
                ? const OverviewView()
                : FileHistoryList(records: records, now: _now, openPath: widget.videoPath),
          ),
        ],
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
                        Switch(value: detailedLogs, onChanged: setDetailedLogs),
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
                  child: SegmentedButton<_Tab>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: _Tab.overview,
                        icon: const Icon(Icons.insights_rounded, size: 18),
                        label: Text(l10n.activityTabOverview),
                      ),
                      ButtonSegment(
                        value: _Tab.processes,
                        icon: const Icon(Icons.checklist_rounded, size: 18),
                        label: Text(l10n.activityTabProcesses),
                      ),
                      ButtonSegment(
                        value: _Tab.engine,
                        icon: const Icon(Icons.terminal_rounded, size: 18),
                        label: Text(l10n.activityTabEngineLog),
                      ),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                ),
              ),
              if (compact)
                PopupMenuButton<String>(
                  tooltip: l10n.moreActions,
                  onSelected: (v) => switch (v) {
                    'logs' => setDetailedLogs(!detailedLogs),
                    _ => unawaited(_clearHistory()),
                  },
                  itemBuilder: (context) => [
                    CheckedPopupMenuItem(value: 'logs', checked: detailedLogs, child: Text(l10n.activityDetailedLogs)),
                    NativeMenuItem(value: 'clear', enabled: canClear, child: Text(l10n.activityClearHistory)),
                  ],
                ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: switch (_tab) {
            _Tab.overview => const OverviewView(),
            _Tab.engine => Padding(
              padding: const EdgeInsets.only(top: Gap.lg),
              child: EngineLogView(
                entries: state.engineLog,
                onClear: () => ref.read(activityProvider.notifier).clearEngineLog(),
              ),
            ),
            _Tab.processes => LayoutBuilder(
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
