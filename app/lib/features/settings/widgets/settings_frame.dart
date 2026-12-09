import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/ui/ui.dart';

/// The web's rem: its root font size is `--text-base`, 13 px on desktops and 15 px on phones,
/// so Tailwind's `w-60`, `p-4`, `h-8` … are 13/16 (15/16) of their nominal pixels.
double rem(BuildContext context, double nominal) =>
    nominal * (MediaQuery.sizeOf(context).width < 768 ? 15 : 13) / 16;

/// One section of a settings-style page (Settings, Manage project).
class FrameSection<T> {
  const FrameSection({
    required this.id,
    required this.label,
    required this.icon,
    required this.description,
    this.group = '',
  });

  final T id;
  final String label;
  final IconData icon;
  final String description;

  /// The sidebar heading it sits under ("" for none).
  final String group;
}

/// A link under the sections (Manage project from Settings): an external-link mark at the end.
class FrameLink {
  const FrameLink({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

/// The web's `SettingsFrame` / Manage layout: a 240-pt sidebar of sections (the project's
/// name and the page's title on top, the open one tinted), and the open section's header
/// (icon, name, a line about it) over its content. Narrow windows get the sections as a
/// strip across the top.
class SectionFrame<T> extends StatelessWidget {
  const SectionFrame({
    super.key,
    required this.title,
    required this.titleIcon,
    this.subtitle,
    required this.sections,
    required this.selected,
    required this.onSelect,
    this.links = const [],
    this.sidebarTop,
    this.header = true,
    required this.child,
  });

  final String title;
  final IconData titleIcon;

  /// Above the title (the project's name).
  final String? subtitle;
  final List<FrameSection<T>> sections;
  final T selected;
  final ValueChanged<T> onSelect;
  final List<FrameLink> links;

  /// Under the title in the sidebar (a search field).
  final Widget? sidebarTop;

  /// Shows the open section's header over the content.
  final bool header;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final active = sections.where((s) => s.id == selected).firstOrNull ?? sections.first;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 768;
        // Phone-narrow: a tidy strip of small capsules, the open one scrolled into view.
        final narrow = isNarrowPhone(context);
        final groups = <String>[];
        for (final s in sections) {
          if (!groups.contains(s.group)) groups.add(s.group);
        }
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header)
              Container(
                padding: EdgeInsets.symmetric(horizontal: rem(context, wide ? 24 : 16), vertical: rem(context, 10)),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  children: [
                    Icon(active.icon, size: rem(context, 20), color: c.accent),
                    SizedBox(width: rem(context, 12)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            active.label,
                            style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                          ),
                          Text(
                            active.description,
                            maxLines: narrow ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(child: child),
          ],
        );
        Widget item(FrameSection<T> s) => _NavRow(
          key: narrow ? ValueKey(s.id) : null,
          label: s.label,
          icon: s.icon,
          on: s.id == active.id,
          compact: narrow,
          onTap: () => onSelect(s.id),
        );
        if (!wide) {
          return ColoredBox(
            color: c.surface0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: c.surface1,
                    border: Border(bottom: BorderSide(color: c.line)),
                  ),
                  padding: narrow ? const EdgeInsets.symmetric(vertical: 6) : EdgeInsets.all(rem(context, 8)),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: narrow ? const EdgeInsets.symmetric(horizontal: 12) : null,
                    child: Row(
                      children: [
                        for (final (i, s) in sections.indexed) ...[
                          if (i > 0) SizedBox(width: narrow ? 6 : rem(context, 4)),
                          item(s),
                        ],
                        for (final l in links) ...[
                          SizedBox(width: narrow ? 6 : rem(context, 4)),
                          _NavRow(
                            label: l.label,
                            icon: l.icon,
                            on: false,
                            external: true,
                            compact: narrow,
                            onTap: l.onTap,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Expanded(child: content),
              ],
            ),
          );
        }
        return ColoredBox(
          color: c.surface0,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: rem(context, 240),
                decoration: BoxDecoration(
                  color: c.surface1,
                  border: Border(right: BorderSide(color: c.line)),
                ),
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(rem(context, 16), rem(context, 16), rem(context, 16), rem(context, 12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (subtitle != null && subtitle!.isNotEmpty)
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                            ),
                          Row(
                            children: [
                              Icon(titleIcon, size: rem(context, 16), color: c.accent),
                              SizedBox(width: rem(context, 8)),
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (sidebarTop != null)
                      Padding(padding: EdgeInsets.fromLTRB(rem(context, 8), 0, rem(context, 8), rem(context, 8)), child: sidebarTop),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: rem(context, 8)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final g in groups)
                            Padding(
                              padding: EdgeInsets.only(bottom: groups.length > 1 ? rem(context, 12) : 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (g.isNotEmpty)
                                    Padding(
                                      padding: EdgeInsets.symmetric(horizontal: rem(context, 10), vertical: rem(context, 4)),
                                      child: Text(g, style: MamType.label(context)),
                                    ),
                                  for (final s in sections.where((s) => s.group == g)) ...[
                                    item(s),
                                    SizedBox(height: rem(context, 2)),
                                  ],
                                ],
                              ),
                            ),
                          if (links.isNotEmpty)
                            Container(
                              margin: EdgeInsets.only(top: rem(context, 12)),
                              padding: EdgeInsets.only(top: rem(context, 12)),
                              decoration: BoxDecoration(
                                border: Border(top: BorderSide(color: c.line)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final l in links)
                                    _NavRow(label: l.label, icon: l.icon, on: false, external: true, fill: true, onTap: l.onTap),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: content),
            ],
          ),
        );
      },
    );
  }
}

class _NavRow extends StatefulWidget {
  const _NavRow({
    super.key,
    required this.label,
    required this.icon,
    required this.on,
    required this.onTap,
    this.external = false,
    this.fill = false,
    this.compact = false,
  });

  final String label;
  final IconData icon;
  final bool on;
  final bool external;

  /// A capsule in the phone's strip of sections (scrolled into view when it is the open one).
  final bool compact;

  /// As wide as the sidebar, the external-link mark at its end (`ms-auto`).
  final bool fill;
  final VoidCallback onTap;

  @override
  State<_NavRow> createState() => _NavRowState();
}

class _NavRowState extends State<_NavRow> {
  var _hover = false;

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_NavRow old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) _reveal();
  }

  /// The open section's capsule comes into view in the phone's strip.
  void _reveal() {
    if (!widget.compact || !widget.on) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: MamMotion.of(context, MamMotion.slide)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    if (widget.compact) {
      return Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: on ? c.surfaceSel : c.surface3,
              borderRadius: BorderRadius.circular(MamRadius.capsule),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 14, color: on ? c.accent : c.fgFaint),
                const SizedBox(width: 6),
                Text(
                  widget.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    color: on ? c.fg : c.fgMuted,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (widget.external) ...[
                  const SizedBox(width: 6),
                  Icon(LucideIcons.externalLink, size: 11, color: c.fgFaint),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      selected: on,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: rem(context, 32),
            padding: EdgeInsets.symmetric(horizontal: rem(context, 10)),
            decoration: BoxDecoration(
              color: on ? c.surfaceSel : (_hover ? c.surface4 : Colors.transparent),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: widget.fill ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Icon(widget.icon, size: rem(context, 16), color: on ? c.accent : c.fgFaint),
                SizedBox(width: rem(context, 8)),
                // Filling the row, the label takes all the room before the external-link mark
                // (a Flexible beside a Spacer would get only half of it and cut the name short).
                Flexible(
                  fit: widget.fill ? FlexFit.tight : FlexFit.loose,
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: MamType.sm,
                      color: on || _hover ? c.fg : c.fgMuted,
                      fontWeight: on ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                ),
                if (widget.external) ...[
                  SizedBox(width: rem(context, 8)),
                  Icon(LucideIcons.externalLink, size: rem(context, 12), color: c.fgFaint),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
