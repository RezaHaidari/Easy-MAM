import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_timeline.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import 'timeline_model.dart';

/// The date scrubber down the right edge, as in photo libraries (the web's `date-scrubber.tsx`):
/// every year that has files, the year in view opened into its months with a bar for how much
/// was added. Click a month or a year to jump there.
class DateScrubber extends ConsumerStatefulWidget {
  const DateScrubber({
    super.key,
    required this.filter,
    required this.years,
    required this.yearsPending,
    required this.current,
    required this.onJump,
  });

  final TimelineFilter filter;
  final ({int total, List<({int year, int count})> years})? years;
  final bool yearsPending;
  final MonthKey current;
  final ValueChanged<MonthKey> onJump;

  @override
  ConsumerState<DateScrubber> createState() => _DateScrubberState();
}

class _DateScrubberState extends ConsumerState<DateScrubber> {
  final _counts = <String, Map<MonthKey, int>>{};
  final _active = GlobalKey();

  int? get _year => parseMonth(widget.current)?.year;
  String get _countsKey => '${widget.filter.type}|${widget.filter.bin}|$_year';

  @override
  void initState() {
    super.initState();
    _loadMonths();
  }

  @override
  void didUpdateWidget(DateScrubber old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current || old.filter != widget.filter) {
      _loadMonths();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _active.currentContext;
        if (ctx != null && ctx.mounted) {
          unawaited(Scrollable.ensureVisible(ctx, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
        }
      });
    }
  }

  void _loadMonths() {
    final year = _year;
    final key = _countsKey;
    if (year == null || _counts.containsKey(key)) return;
    unawaited(() async {
      try {
        final m = await ref.read(cloudApiProvider).monthCounts(widget.filter, year);
        if (mounted) setState(() => _counts[key] = m);
      } on Object catch (_) {}
    }());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l = context.l10n;
    final width = MediaQuery.sizeOf(context).width >= 640 ? 80.0 : 64.0;
    final border = BoxDecoration(
      border: BorderDirectional(start: BorderSide(color: c.line)),
    );
    if (widget.yearsPending && widget.years == null) {
      return Container(
        width: 64,
        decoration: border,
        padding: const EdgeInsets.only(top: 16),
        alignment: Alignment.topCenter,
        child: const MamSpinner(),
      );
    }
    final years = widget.years?.years ?? const [];
    if (years.isEmpty) return const SizedBox.shrink();
    final locale = Localizations.localeOf(context).toLanguageTag();
    final number = NumberFormat.decimalPattern(locale);
    final now = monthKey(DateTime.now());
    final months = _counts[_countsKey];
    final max = math.max(1, months == null || months.isEmpty ? 1 : months.values.reduce(math.max));
    String format(MonthKey m, {bool long = false}) {
      final p = parseMonth(m)!;
      final d = DateTime(p.year, p.month);
      return long ? DateFormat.yMMMM(locale).format(d) : DateFormat.MMM(locale).format(d);
    }

    return Container(
      width: width,
      decoration: border,
      child: Semantics(
        label: l.tmlJumpToDate,
        container: true,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final y in years) ...[
                  _YearButton(
                    year: y.year,
                    open: y.year == _year,
                    tooltip: l.tmlYearItems(number.format(y.count), '${y.year}'),
                    onTap: () => widget.onJump(y.year == DateTime.now().year ? now : '${y.year}-12'),
                  ),
                  if (y.year == _year)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (months == null)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Align(alignment: Alignment.centerRight, child: MamSpinner()),
                            ),
                          for (final m in yearMonths(y.year))
                            if (m.compareTo(now) <= 0 && (months == null || (months[m] ?? 0) > 0))
                              _MonthButton(
                                key: m == widget.current ? _active : null,
                                label: format(m),
                                tooltip: l.tmlMonthItems(format(m, long: true), number.format(months?[m] ?? 0)),
                                on: m == widget.current,
                                bar: math.max(3, ((months?[m] ?? 0) / max * 22).round()).toDouble(),
                                onTap: () => widget.onJump(m),
                              ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _YearButton extends StatefulWidget {
  const _YearButton({required this.year, required this.open, required this.tooltip, required this.onTap});
  final int year;
  final bool open;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_YearButton> createState() => _YearButtonState();
}

class _YearButtonState extends State<_YearButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: MamMotion.tooltip,
      preferBelow: false,
      child: Semantics(
        button: true,
        expanded: widget.open,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                '${widget.year}',
                textAlign: TextAlign.end,
                style: MamType.mono(
                  size: MamType.xs,
                  weight: FontWeight.w600,
                  color: widget.open ? c.accent : (_hover ? c.fg : c.fgMuted),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthButton extends StatefulWidget {
  const _MonthButton({
    super.key,
    required this.label,
    required this.tooltip,
    required this.on,
    required this.bar,
    required this.onTap,
  });

  final String label;
  final String tooltip;
  final bool on;
  final double bar;
  final VoidCallback onTap;

  @override
  State<_MonthButton> createState() => _MonthButtonState();
}

class _MonthButtonState extends State<_MonthButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: MamMotion.tooltip,
      child: Semantics(
        button: true,
        selected: on,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              color: Colors.transparent,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Container(
                      width: widget.bar,
                      height: 4,
                      decoration: BoxDecoration(
                        color: on ? c.accent : (_hover ? c.fgMuted : c.lineStrong),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 28,
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.end,
                      style: TextStyle(fontSize: MamType.xs2, color: on || _hover ? c.fg : c.fgFaint),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
