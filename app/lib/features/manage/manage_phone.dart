import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../shared/ui/ui.dart';

/// Manage on a phone (a window under 600 pt wide): the section strip, full-width lists with a
/// one-row header, and each item on a page of its own with Back. Compact controls: 32-pt
/// inputs and buttons, 48-pt list rows.
bool isManagePhone(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// Height of an input or a button on the phone pages.
const double kPhoneControl = 32;

/// Height of a list row with a title and a line under it.
const double kPhoneRow = 52;

/// One section in the phone strip.
class PhoneTab<T> {
  const PhoneTab(this.id, this.label);
  final T id;
  final String label;
}

/// The phone layout of Manage: a strip of short section names (scrolls sideways, the open one
/// kept in view) over the open section. No section header: the strip says where you are.
class ManagePhoneFrame<T> extends StatelessWidget {
  const ManagePhoneFrame({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
    required this.child,
  });

  final List<PhoneTab<T>> tabs;
  final T selected;
  final ValueChanged<T> onSelect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return ColoredBox(
      color: c.surface0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: c.surface1,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final t in tabs)
                    _StripTab(label: t.label, on: t.id == selected, onTap: () => onSelect(t.id)),
                ],
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _StripTab extends StatefulWidget {
  const _StripTab({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_StripTab> createState() => _StripTabState();
}

class _StripTabState extends State<_StripTab> {
  @override
  void initState() {
    super.initState();
    if (widget.on) _reveal();
  }

  @override
  void didUpdateWidget(_StripTab old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) _reveal();
  }

  /// Scrolls the strip so the open section is in view.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    unawaited(
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: MamMotion.of(context, MamMotion.slide),
        curve: Curves.easeOut,
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? c.surfaceSel : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.capsule),
            ),
            child: Text(
              widget.label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: MamType.sm,
                color: on ? c.accent : c.fgMuted,
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one-row header over a phone list: a short title and its count, the filter, and an
/// icon button for New.
class PhoneListHeader extends StatelessWidget {
  const PhoneListHeader({
    super.key,
    this.title,
    this.count,
    this.onFilter,
    this.filterHint,
    this.newTooltip,
    this.onNew,
    this.trailing,
  });

  final String? title;
  final int? count;
  final ValueChanged<String>? onFilter;
  final String? filterHint;
  final String? newTooltip;
  final VoidCallback? onNew;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: Gap.md),
      decoration: BoxDecoration(
        color: c.surface1,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          if (title != null) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.base, fontWeight: FontWeight.w600, color: c.fg),
              ),
            ),
            if (count != null) ...[const SizedBox(width: 6), PhoneCount(count!)],
            const SizedBox(width: Gap.sm),
          ],
          if (onFilter != null)
            Expanded(child: PhoneFilter(hint: filterHint ?? '', onChanged: onFilter!))
          else
            const Spacer(),
          ?trailing,
          if (onNew != null) ...[
            const SizedBox(width: 6),
            PhoneIconButton(icon: LucideIcons.plus, tooltip: newTooltip ?? '', primary: true, onPressed: onNew),
          ],
        ],
      ),
    );
  }
}

/// A 32-pt filter field with a magnifier and a clear button.
class PhoneFilter extends StatelessWidget {
  const PhoneFilter({super.key, required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => MamInput(
    icon: LucideIcons.search,
    placeholder: hint,
    semanticLabel: hint,
    clearable: true,
    height: kPhoneControl,
    fontSize: MamType.sm,
    onChanged: onChanged,
  );
}

/// A 32-pt square icon button; [primary] fills it with the accent (New).
class PhoneIconButton extends StatelessWidget {
  const PhoneIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final enabled = onPressed != null;
    final fill = primary ? c.primary : Colors.transparent;
    final fg = primary ? c.primaryFg : (danger ? c.danger : c.fgMuted);
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Opacity(
            opacity: enabled ? 1 : 0.4,
            child: Container(
              width: kPhoneControl,
              height: kPhoneControl,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, size: 17, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// A 32-pt pop-up button for the phone pages (the choices in the system's sheet).
class PhoneSelect<T> extends StatelessWidget {
  const PhoneSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.placeholder,
    this.icon,
    this.enabled = true,
  });

  final T? value;
  final List<MamOption<T>> options;
  final ValueChanged<T> onChanged;
  final String placeholder;
  final IconData? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final current = options.where((o) => o.value == value).firstOrNull;
    final usable = enabled && options.any((o) => o.enabled);
    return Semantics(
      button: true,
      label: placeholder,
      value: current?.label,
      child: Builder(
        builder: (anchor) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: usable
              ? () async {
                  final picked = await NativeMenu.showAt<int>(
                    anchor,
                    title: placeholder,
                    entries: [
                      for (final (i, o) in options.indexed)
                        NativeMenuItem(value: i, enabled: o.enabled, label: o.label, checked: o.value == value),
                    ],
                  );
                  if (picked != null) onChanged(options[picked].value);
                }
              : null,
          child: Opacity(
            opacity: usable ? 1 : 0.5,
            child: Container(
              height: kPhoneControl,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: mamControlDecoration(c),
              child: Row(
                children: [
                  if (icon != null) ...[Icon(icon, size: 15, color: c.fgFaint), const SizedBox(width: 6)],
                  Expanded(
                    child: Text(
                      current?.label ?? placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, color: current == null ? c.fgFaint : c.fg),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(LucideIcons.chevronDown, size: 14, color: c.fgFaint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of a phone list: a title, an optional line under it, a badge and a chevron.
class PhoneListRow extends StatelessWidget {
  const PhoneListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.badge,
    this.leading,
    this.mono = false,
    this.onTap,
    this.chevron = true,
    this.trailing,
    this.divider = true,
  });

  final String title;
  final String? subtitle;
  final Widget? badge;
  final Widget? leading;
  final bool mono;
  final VoidCallback? onTap;
  final bool chevron;
  final Widget? trailing;

  /// A hairline under the row (off for the last row of a [PhoneGroup]).
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final titleStyle = TextStyle(fontSize: MamType.base, fontWeight: FontWeight.w500, color: c.fg);
    return Material(
      color: c.surface1,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: subtitle == null || subtitle!.isEmpty ? 44 : kPhoneRow,
          padding: const EdgeInsets.only(left: Gap.md, right: Gap.sm),
          decoration: BoxDecoration(
            border: divider ? Border(bottom: BorderSide(color: c.line)) : null,
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mono ? MamType.mono(size: MamType.base, color: c.fg) : titleStyle,
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ],
                  ],
                ),
              ),
              if (badge != null) ...[const SizedBox(width: Gap.sm), badge!],
              ?trailing,
              if (chevron && onTap != null) ...[
                const SizedBox(width: 4),
                Icon(LucideIcons.chevronRight, size: 16, color: c.fgFaint),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A small caps-style label over a group of rows on a phone page.
class PhoneSectionLabel extends StatelessWidget {
  const PhoneSectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Gap.md, Gap.lg, Gap.md, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: MamType.label(context)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A group of rows on a phone page: a white band between hairlines.
class PhoneGroup extends StatelessWidget {
  const PhoneGroup({super.key, required this.children, this.padding});
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.surface1,
        border: Border.symmetric(horizontal: BorderSide(color: c.line)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// A control on its own band inside a [PhoneGroup] (Add a member, a new choice).
class PhoneBand extends StatelessWidget {
  const PhoneBand({super.key, required this.child, this.divider = true});
  final Widget child;
  final bool divider;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
    decoration: BoxDecoration(
      border: divider ? Border(bottom: BorderSide(color: context.mam.line)) : null,
    ),
    child: child,
  );
}

/// A quiet line in a [PhoneGroup] (Loading…, No members yet).
class PhoneNote extends StatelessWidget {
  const PhoneNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.md),
    child: Text(text, style: TextStyle(fontSize: MamType.sm, color: context.mam.fgFaint)),
  );
}

/// A count beside a title.
class PhoneCount extends StatelessWidget {
  const PhoneCount(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) =>
      Text('$count', style: MamType.mono(size: MamType.xs, color: context.mam.fgFaint));
}

/// A label and its value, on one 40-pt row.
class PhoneFactRow extends StatelessWidget {
  const PhoneFactRow({super.key, required this.label, required this.value, this.last = false});
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
          ),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: MamType.sm, color: c.fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// A page of its own for one item on a phone: Back, the title, an optional … menu and main
/// action, over a scrolling body.
class PhonePage extends StatelessWidget {
  const PhonePage({super.key, required this.title, required this.body, this.menu, this.action});

  final String title;
  final Widget body;

  /// The … menu's entries (Duplicate, Copy name …).
  final List<MamMenuEntry> Function()? menu;

  /// The main action at the top right (Save, Create).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final entries = menu?.call() ?? const <MamMenuEntry>[];
    return Scaffold(
      backgroundColor: c.surface0,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: c.surface1,
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  PhoneIconButton(
                    icon: LucideIcons.chevronLeft,
                    tooltip: l10n.back,
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                    ),
                  ),
                  if (entries.isNotEmpty)
                    Builder(
                      builder: (anchor) => PhoneIconButton(
                        icon: LucideIcons.moreHorizontal,
                        tooltip: l10n.mpMoreActions,
                        onPressed: () => showMamMenuAt(anchor, entries: menu!()),
                      ),
                    ),
                  if (action != null) ...[const SizedBox(width: 6), action!, const SizedBox(width: 6)],
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// Opens [page] over the section, sliding in from the side.
Future<T?> pushPhonePage<T>(BuildContext context, WidgetBuilder page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: page));
