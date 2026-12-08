import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../shared/ui/ui.dart';

/// A relative window ("last 24 h", read again on every refresh) or a fixed from/to (the
/// web's `Range` of `components/ops/common.tsx`).
class OpsRange {
  const OpsRange({this.span, required this.from, required this.to});

  factory OpsRange.last(Duration span) {
    final now = DateTime.now();
    return OpsRange(span: span, from: now.subtract(span), to: now);
  }

  final Duration? span;
  final DateTime from;
  final DateTime to;

  /// The window to ask the server for (a span ends now).
  (DateTime, DateTime?) get query => span != null ? (DateTime.now().subtract(span!), null) : (from, to);
}

const opsPresets = [Duration(hours: 1), Duration(hours: 24), Duration(days: 7), Duration(days: 30)];

String _presetLabel(BuildContext context, Duration d) {
  final l10n = context.l10n;
  return switch (d.inHours) {
    1 => l10n.pgSpan1h,
    24 => l10n.pgSpan24h,
    168 => l10n.pgSpan7d,
    _ => l10n.pgSpan30d,
  };
}

/// Phones: the filters of an operations page fit two short rows (menus instead of pickers).
bool opsCompact(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// A strip of filters above an operations grid (the web's `OpsToolbar`).
class OpsToolbar extends StatelessWidget {
  const OpsToolbar({super.key, required this.filters, this.trailing = const [], this.row = false});

  final List<Widget> filters;

  /// One row on a phone (the filters may hold an Expanded field), instead of wrapping.
  final bool row;

  /// At the end of the strip (after the spacer).
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    if (row && opsCompact(context)) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: c.surface1,
        // The filters take the row up to the trailing buttons (a Flexible one gets all that room).
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [for (final (i, f) in filters.indexed) ...[if (i > 0) const SizedBox(width: 6), f]],
              ),
            ),
            for (final t in trailing) ...[const SizedBox(width: 4), t],
          ],
        ),
      );
    }
    return Container(
      // `px-3 py-1.5` at the Modern skin's 12.5-px rem.
      padding: const EdgeInsets.symmetric(horizontal: 9.5, vertical: 4.5),
      decoration: BoxDecoration(
        color: c.surface1,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      // The web's `flex-wrap`: on a phone every control takes the line it needs.
      child: MediaQuery.sizeOf(context).width < 768
          ? Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [...filters, ...trailing],
            )
          : Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: filters,
                  ),
                ),
                if (trailing.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: trailing),
                ],
              ],
            ),
    );
  }
}

/// From / To pickers with quick "Last …" presets (the web's `RangeBar`).
class OpsRangeBar extends StatelessWidget {
  const OpsRangeBar({super.key, required this.value, required this.onChanged});

  final OpsRange value;
  final ValueChanged<OpsRange> onChanged;

  /// Phones: the from / to pickers in a dialog.
  Future<void> _custom(BuildContext context) async {
    final l10n = context.l10n;
    var range = OpsRange(from: value.from, to: value.to);
    final done = await showMamDialog<bool>(
      context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, setState) => MamDialog(
          title: l10n.pgCustomRange,
          icon: LucideIcons.calendar,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.pgFrom, style: MamType.label(dialog)),
              const SizedBox(height: 4),
              _DateTimeField(
                value: range.from,
                last: range.to,
                onChanged: (d) => setState(() => range = OpsRange(from: d, to: range.to)),
              ),
              const SizedBox(height: 12),
              Text(l10n.pgTo, style: MamType.label(dialog)),
              const SizedBox(height: 4),
              _DateTimeField(
                value: range.to,
                first: range.from,
                onChanged: (d) => setState(() => range = OpsRange(from: range.from, to: d)),
              ),
            ],
          ),
          actions: [
            MamButton(label: l10n.cancel, onPressed: () => Navigator.pop(dialog, false)),
            MamButton.primary(label: l10n.done, onPressed: () => Navigator.pop(dialog, true)),
          ],
        ),
      ),
    );
    if (done == true) onChanged(range);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    if (opsCompact(context)) {
      final span = value.span;
      return ToolbarMenuButton(
        icon: LucideIcons.calendar,
        tooltip: l10n.pgTimeRange,
        label: span != null
            ? l10n.pgLastSpan(_presetLabel(context, span))
            : '${formatDateTime(value.from, seconds: false)} –',
        entries: () => [
          for (final p in opsPresets)
            MamMenuItem(
              label: l10n.pgLastSpan(_presetLabel(context, p)),
              checked: span == p,
              onSelect: () => onChanged(OpsRange.last(p)),
            ),
          const MamMenuSeparator(),
          MamMenuItem(
            label: l10n.pgCustomRangeMenu,
            icon: LucideIcons.calendar,
            checked: span == null,
            onSelect: () => _custom(context),
          ),
        ],
      );
    }
    final label = TextStyle(fontSize: MamType.xs, color: c.fgFaint);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.pgFrom, style: label),
            const SizedBox(width: 4),
            _DateTimeField(
              value: value.from,
              last: value.to,
              onChanged: (d) => onChanged(OpsRange(from: d, to: value.to)),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.pgTo, style: label),
            const SizedBox(width: 4),
            _DateTimeField(
              value: value.to,
              first: value.from,
              onChanged: (d) => onChanged(OpsRange(from: value.from, to: d)),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final p in opsPresets)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: MamButton(
                  label: l10n.pgLastSpan(_presetLabel(context, p)),
                  size: MamButtonSize.xs,
                  variant: MamButtonVariant.toolbar,
                  active: value.span == p,
                  onPressed: () => onChanged(OpsRange.last(p)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A date and time in a control box (172 pt); a date then a time picker on click.
class _DateTimeField extends StatelessWidget {
  const _DateTimeField({required this.value, required this.onChanged, this.first, this.last});

  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? first;
  final DateTime? last;

  Future<void> _pick(BuildContext context) async {
    final date = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: first ?? DateTime(2000),
      lastDate: last ?? DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(value));
    if (time == null) return;
    onChanged(DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return GestureDetector(
      onTap: () => _pick(context),
      child: Container(
        width: 172,
        height: isDesktopPlatform ? MamSize.control : 36,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: mamControlDecoration(c),
        child: Row(
          children: [
            Expanded(
              child: Text(
                formatDateTime(value, seconds: false),
                style: MamType.mono(size: MamType.sm, color: c.fg),
              ),
            ),
            Icon(LucideIcons.calendar, size: 12, color: c.fgFaint),
          ],
        ),
      ),
    );
  }
}

/// "Updated 12:04:31" with a spinner while reading (a green dot while live) and Refresh.
class OpsFreshness extends StatelessWidget {
  const OpsFreshness({
    super.key,
    required this.updatedAt,
    required this.fetching,
    required this.onRefresh,
    this.live = false,
  });

  final DateTime? updatedAt;
  final bool fetching;
  final bool live;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final updated = updatedAt == null ? null : context.l10n.pgUpdatedAt(formatDateTime(updatedAt, date: false));
    // Phones: the refresh button alone, the time it last read in its tooltip.
    if (opsCompact(context)) {
      return fetching
          ? const SizedBox.square(dimension: 28, child: Center(child: MamSpinner()))
          : MamButton.icon(
              icon: LucideIcons.refreshCw,
              tooltip: [context.l10n.refresh, ?updated].join(' · '),
              size: MamButtonSize.sm,
              onPressed: onRefresh,
            );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (fetching)
          const MamSpinner()
        else if (live)
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c.ready, shape: BoxShape.circle),
          ),
        const SizedBox(width: 6),
        if (updatedAt != null)
          Text(
            context.l10n.pgUpdatedAt(formatDateTime(updatedAt, date: false)),
            style: MamType.mono(size: MamType.xs, color: c.fgFaint),
          ),
        const SizedBox(width: 6),
        MamButton.icon(
          icon: LucideIcons.refreshCw,
          tooltip: context.l10n.refresh,
          size: MamButtonSize.sm,
          onPressed: onRefresh,
        ),
      ],
    );
  }
}

/// A first / previous / next / last pager for server-paged lists (the web's `Pager`).
class MamPager extends StatelessWidget {
  const MamPager({
    super.key,
    required this.offset,
    required this.limit,
    required this.total,
    required this.onOffset,
    this.busy = false,
    this.compact = false,
  });

  /// Previous, "1–50 of 230" and next only (phones).
  final bool compact;

  final int offset;
  final int limit;
  final int total;
  final ValueChanged<int> onOffset;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final pages = total <= 0 ? 1 : (total / limit).ceil();
    final page = (offset ~/ limit + 1).clamp(1, pages);
    final from = total > 0 ? offset + 1 : 0;
    final to = (offset + limit).clamp(0, total);
    final last = (pages - 1) * limit;
    Widget button(IconData icon, String tip, bool enabled, int to) => MamButton.icon(
      icon: icon,
      tooltip: tip,
      size: MamButtonSize.sm,
      onPressed: busy || !enabled ? null : () => onOffset(to),
    );
    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(LucideIcons.chevronLeft, l10n.pgPrevPage, offset > 0, (offset - limit).clamp(0, 1 << 31)),
          Text(l10n.pgPageRange(from, to, total), style: MamType.mono(size: MamType.xs, color: c.fgMuted)),
          button(LucideIcons.chevronRight, l10n.pgNextPage, offset + limit < total, offset + limit),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(LucideIcons.chevronsLeft, l10n.pgFirstPage, offset > 0, 0),
        button(LucideIcons.chevronLeft, l10n.pgPrevPage, offset > 0, (offset - limit).clamp(0, 1 << 31)),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: l10n.pgPageRange(from, to, total)),
                  TextSpan(
                    text: ' ${l10n.pgPageOf(page, pages)}',
                    style: TextStyle(color: c.fgFaint),
                  ),
                ],
              ),
              style: MamType.mono(size: MamType.sm, color: c.fgMuted),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        button(LucideIcons.chevronRight, l10n.pgNextPage, offset + limit < total, offset + limit),
        button(LucideIcons.chevronsRight, l10n.pgLastPage, offset < last, last),
      ],
    );
  }
}
