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

/// A strip of filters above an operations grid (the web's `OpsToolbar`).
class OpsToolbar extends StatelessWidget {
  const OpsToolbar({super.key, required this.filters, this.trailing = const []});

  final List<Widget> filters;

  /// At the end of the strip (after the spacer).
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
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
  });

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
