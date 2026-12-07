import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/layout/compact_panel.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_api_timeline.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/results/results_view.dart';
import '../../shared/ui/results/sections.dart';
import '../../shared/ui/results/workspace.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_results.dart';
import 'date_scrubber.dart';
import 'timeline_model.dart';

/// The media types the timeline offers (one API type each): id, API type.
const _tabs = [('all', null), ('video', 'Video'), ('image', 'Image'), ('audio', 'Audio'), ('document', 'Document')];

/// Timeline (`/timeline`, the web's `components/timeline/timeline-page.tsx`): everything in the
/// library by the day it was added, newest first, with a date scrubber to jump to any month.
///   /timeline?type=image&from=2025-03&bin=12
class TimelinePage extends ConsumerStatefulWidget {
  const TimelinePage({super.key});

  @override
  ConsumerState<TimelinePage> createState() => _TimelinePageState();
}

class _TimelinePageState extends ConsumerState<TimelinePage> {
  String _paramsKey = '';
  String _tab = 'all';
  int? _bin;
  MonthKey _start = monthKey(DateTime.now());
  MonthKey _top = monthKey(DateTime.now());
  final _now = DateTime.now();

  // The loaded pages, from [_start] back in time.
  final _pages = <TimelineChunk<CloudAsset>>[];
  bool _loading = true;
  bool _fetchingNext = false;
  Object? _error;
  int _seq = 0;

  ({int total, List<({int year, int count})> years})? _years;
  bool _yearsPending = true;
  String? _folderName;

  TimelineFilter get _filter => (type: _tabs.firstWhere((t) => t.$1 == _tab).$2, bin: _bin);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final q = GoRouterState.of(context).uri.queryParameters;
    final key = '${q['type']}|${q['from']}|${q['bin']}';
    if (key == _paramsKey) return;
    final firstTime = _paramsKey.isEmpty;
    final oldFilter = _filter;
    _paramsKey = key;
    _tab = _tabs.any((t) => t.$1 == q['type']) ? q['type']! : 'all';
    _bin = int.tryParse(q['bin'] ?? '');
    if (_bin == 0) _bin = null;
    final from = q['from'] ?? '';
    _start = parseMonth(from) != null ? from : monthKey(DateTime.now());
    _top = _start;
    unawaited(_load());
    if (firstTime || oldFilter != _filter) {
      unawaited(_loadYears());
      unawaited(_loadFolder());
    }
  }

  Future<void> _load() async {
    final mine = ++_seq;
    setState(() {
      _pages.clear();
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(cloudApiProvider).timelinePageAt(_filter, (month: _start, index: 0));
      if (mine != _seq || !mounted) return;
      setState(() {
        _pages.add(page);
        _loading = false;
      });
      _fill();
    } on Object catch (e) {
      if (mine != _seq || !mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// Loads on while less than a page is shown (the web's list asks for more while its end is
  /// in view; a few small days would otherwise leave the view half empty).
  void _fill() {
    if (mounted && _next != null && _items.length < CloudTimelineApi.timelinePage) unawaited(_more());
  }

  TimelineCursor? get _next => _pages.isEmpty ? null : nextCursor(_pages.last, CloudTimelineApi.timelinePage);

  Future<void> _more() async {
    final next = _next;
    if (next == null || _fetchingNext || _loading) return;
    final mine = _seq;
    setState(() => _fetchingNext = true);
    try {
      final page = await ref.read(cloudApiProvider).timelinePageAt(_filter, next);
      if (mine != _seq || !mounted) return;
      setState(() => _pages.add(page));
      WidgetsBinding.instance.addPostFrameCallback((_) => _fill());
    } on Object catch (_) {
      // The next scroll tries again.
    } finally {
      if (mine == _seq && mounted) setState(() => _fetchingNext = false);
    }
  }

  Future<void> _loadYears() async {
    final f = _filter;
    setState(() => _yearsPending = true);
    try {
      final years = await ref.read(cloudApiProvider).timelineYears(f);
      if (!mounted || f != _filter) return;
      setState(() {
        _years = years;
        _yearsPending = false;
      });
    } on Object catch (_) {
      if (mounted && f == _filter) setState(() => _yearsPending = false);
    }
  }

  Future<void> _loadFolder() async {
    final bin = _bin;
    setState(() => _folderName = null);
    if (bin == null) return;
    try {
      final bins = await ref.read(cloudApiProvider).binsById([bin]);
      if (mounted && bin == _bin) setState(() => _folderName = bins.firstOrNull?.name);
    } on Object catch (_) {}
  }

  /// The items, each asset once.
  List<CloudAsset> get _items {
    final seen = <int>{};
    return [
      for (final p in _pages)
        for (final a in p.items)
          if (seen.add(a.id)) a,
    ];
  }

  void _go({String? type, MonthKey? from, bool clearFrom = false, int? bin, bool clearBin = false}) {
    final q = {...GoRouterState.of(context).uri.queryParameters};
    if (type != null) type == 'all' ? q.remove('type') : q['type'] = type;
    if (from != null || clearFrom) {
      from != null && from != monthKey(DateTime.now()) ? q['from'] = from : q.remove('from');
    }
    if (bin != null || clearBin) bin != null ? q['bin'] = '$bin' : q.remove('bin');
    context.go(Uri(path: '/timeline', queryParameters: q.isEmpty ? null : q).toString());
  }

  String _monthName(MonthKey m) => monthName(m, Localizations.localeOf(context).toLanguageTag());

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final ws = ref.watch(workspaceProvider);
    final by = ws.value('timeline.group') == 'month' ? Grouping.month : Grouping.day;
    final latest = _start == monthKey(DateTime.now());
    final items = _items;
    // From today back, the whole library is ahead; from an older month, only what is loaded.
    final total = latest && _years != null
        ? (_years!.total > items.length ? _years!.total : items.length)
        : items.length;
    final number = NumberFormat.decimalPattern(Localizations.localeOf(context).toLanguageTag());

    final phone = MediaQuery.sizeOf(context).width < 768;
    final heading = ConstrainedBox(
      // The phone's bar is narrow: the heading's text gives way (the web truncates it).
      constraints: BoxConstraints(
        maxWidth: CompactPanelHost.active(context)
            ? MediaQuery.sizeOf(context).width - 32
            : (phone ? 200 : double.infinity),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.calendarClock, size: 16, color: c.accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              latest ? l.tmlNewestFirst : l.tmlFromMonthBack(_monthName(_start)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
            ),
          ),
          if (!latest) ...[
            const SizedBox(width: 6),
            MamButton(
              label: l.tmlBackToToday,
              size: MamButtonSize.xs,
              variant: MamButtonVariant.ghost,
              onPressed: () => _go(clearFrom: true),
            ),
          ],
          const SizedBox(width: 6),
          MamSegmented<Grouping>(
            selected: by,
            onChanged: (v) => unawaited(ref.setPagePref('timeline.group', v.name)),
            segments: [
              MamSegment(value: Grouping.day, label: l.tmlDays, tooltip: l.tmlDaysHint),
              MamSegment(value: Grouping.month, label: l.tmlMonths, tooltip: l.tmlMonthsHint),
            ],
          ),
        ],
      ),
    );

    List<ViewSection> group(List<CloudAsset> list) => [
      for (final d in daySections([for (final a in list) a.created], by))
        ViewSection(
          key: d.key,
          start: d.start,
          count: d.count,
          label: Text(
            d.key == 'undated'
                ? l.tmlNoDate
                : by == Grouping.month
                ? _monthName(d.key)
                : dayLabel(d.date, _now, today: l.tmlToday, yesterday: l.tmlYesterday),
          ),
          detail: d.count == 1 ? l.tmlOneItem : l.tmlItems(number.format(d.count)),
        ),
    ];

    final wide = MediaQuery.sizeOf(context).width >= 768;
    final narrow = CompactPanelHost.compactToolbar(context);
    final timelineMenu = ToolbarMenuButton(
      icon: LucideIcons.calendarClock,
      tooltip: l.tmlMediaType,
      label: _tab == 'all' ? l.navTimeline : _tabLabel(_tab, l),
      active: _tab != 'all' || _bin != null || !latest,
      entries: () => [
        MamMenuLabel(l.tmlByDateAdded),
        for (final (id, _) in _tabs)
          MamMenuItem(
            label: _tabLabel(id, l),
            checked: _tab == id,
            onSelect: () => _go(type: id),
          ),
        const MamMenuSeparator(),
        for (final value in Grouping.values)
          MamMenuItem(
            label: value == Grouping.day ? l.tmlDays : l.tmlMonths,
            checked: by == value,
            onSelect: () => unawaited(ref.setPagePref('timeline.group', value.name)),
          ),
        if (!latest) MamMenuItem(label: l.tmlBackToToday, onSelect: () => _go(clearFrom: true)),
        if (_bin != null) ...[
          MamMenuLabel(l.tmlInFolder(_folderName ?? '…')),
          MamMenuItem(label: l.tmlWholeLibrary, onSelect: () => _go(clearBin: true)),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (narrow && _error != null) CompactToolbar(leading: timelineMenu),
        if (!narrow) ...[
          Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  l.navTimeline,
                  style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                ),
                Tooltip(
                  message: l.tmlByDateAddedHint,
                  waitDuration: MamMotion.tooltip,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.info, size: 14, color: c.fgFaint),
                      const SizedBox(width: 4),
                      Text(
                        l.tmlByDateAdded,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ],
                  ),
                ),
                if (_bin != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      border: Border.all(color: c.line),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l.tmlInFolder(_folderName ?? '…'),
                          style: TextStyle(fontSize: MamType.xs, color: c.fg),
                        ),
                        const SizedBox(width: 4),
                        Semantics(
                          button: true,
                          label: l.tmlWholeLibrary,
                          child: GestureDetector(
                            onTap: () => _go(clearBin: true),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: Icon(LucideIcons.x, size: 14, color: c.fgFaint),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Container(
            height: 40,
            padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            alignment: Alignment.bottomLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Semantics(
                label: l.tmlMediaType,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (i, (id, _)) in _tabs.indexed) ...[
                      if (i > 0) const SizedBox(width: 4),
                      _TypeTab(
                        label: _tabLabel(id, l),
                        active: _tab == id,
                        onTap: () => _go(type: id),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _error != null
                    ? MamErrorState(
                        message: _error is CloudException ? (_error! as CloudException).message : '$_error',
                        what: l.tmlWhat,
                        onRetry: _load,
                      )
                    : ResultsView<CloudAsset>(
                        key: ValueKey('timeline|$_paramsKey'),
                        page: 'timeline',
                        items: items,
                        total: total,
                        loading: _loading,
                        fetchingMore: _fetchingNext,
                        hasMore: _next != null,
                        loadMore: _more,
                        asset: cloudResult,
                        actions: CloudResultActions(context, ref),
                        media: CloudResultMedia(ref),
                        ranked: false,
                        defaultSort: ResultsSort.newest,
                        heading: narrow ? timelineMenu : heading,
                        group: group,
                        onTopSection: (key) {
                          if (RegExp(r'^\d{4}-\d{2}').hasMatch(key) && key.substring(0, 7) != _top) {
                            setState(() => _top = key.substring(0, 7));
                          }
                        },
                        empty: MamEmpty(
                          title: l.tmlNothingYet,
                          body: latest ? l.tmlNothingYetBody : l.tmlNothingBefore(_monthName(_start)),
                        ),
                      ),
              ),
              DateScrubber(
                filter: _filter,
                years: _years,
                yearsPending: _yearsPending,
                current: _top,
                onJump: (m) {
                  setState(() => _top = m);
                  _go(from: m, clearFrom: m == monthKey(DateTime.now()));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _tabLabel(String id, AppLocalizations l) => switch (id) {
    'video' => l.tmlVideo,
    'image' => l.tmlImages,
    'audio' => l.tmlAudio,
    'document' => l.tmlDocuments,
    _ => l.tmlAll,
  };
}

class _TypeTab extends StatefulWidget {
  const _TypeTab({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_TypeTab> createState() => _TypeTabState();
}

class _TypeTabState extends State<_TypeTab> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      selected: widget.active,
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: SizedBox(
            height: 36,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: MamType.md,
                        fontWeight: FontWeight.w500,
                        color: widget.active || _hover ? c.fg : c.fgFaint,
                      ),
                    ),
                  ),
                ),
                if (widget.active)
                  Positioned(left: 8, right: 8, bottom: 0, height: 2, child: ColoredBox(color: c.accent)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
