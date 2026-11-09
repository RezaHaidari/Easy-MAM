import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../shared/ui/ui.dart';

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
        final groups = <String>[];
        for (final s in sections) {
          if (!groups.contains(s.group)) groups.add(s.group);
        }
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header)
              Container(
                padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 16, vertical: 10),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  children: [
                    Icon(active.icon, size: 20, color: c.accent),
                    const SizedBox(width: 12),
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
                            maxLines: 1,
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
        Widget item(FrameSection<T> s) =>
            _NavRow(label: s.label, icon: s.icon, on: s.id == active.id, onTap: () => onSelect(s.id));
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final s in sections) ...[item(s), const SizedBox(width: 4)],
                        for (final l in links) ...[
                          _NavRow(label: l.label, icon: l.icon, on: false, external: true, onTap: l.onTap),
                          const SizedBox(width: 4),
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
                width: 240,
                decoration: BoxDecoration(
                  color: c.surface1,
                  border: Border(right: BorderSide(color: c.line)),
                ),
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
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
                              Icon(titleIcon, size: 16, color: c.accent),
                              const SizedBox(width: 8),
                              Text(
                                title,
                                style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (sidebarTop != null) Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 8), child: sidebarTop),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final g in groups)
                            Padding(
                              padding: EdgeInsets.only(bottom: groups.length > 1 ? 12 : 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (g.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                                      child: Text(g, style: MamType.label(context)),
                                    ),
                                  for (final s in sections.where((s) => s.group == g)) ...[
                                    item(s),
                                    const SizedBox(height: 2),
                                  ],
                                ],
                              ),
                            ),
                          if (links.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(top: 12),
                              padding: const EdgeInsets.only(top: 12),
                              decoration: BoxDecoration(
                                border: Border(top: BorderSide(color: c.line)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final l in links)
                                    _NavRow(label: l.label, icon: l.icon, on: false, external: true, onTap: l.onTap),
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
    required this.label,
    required this.icon,
    required this.on,
    required this.onTap,
    this.external = false,
  });

  final String label;
  final IconData icon;
  final bool on;
  final bool external;
  final VoidCallback onTap;

  @override
  State<_NavRow> createState() => _NavRowState();
}

class _NavRowState extends State<_NavRow> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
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
            height: isDesktopPlatform ? 32 : 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: on ? c.surfaceSel : (_hover ? c.surface4 : Colors.transparent),
              borderRadius: BorderRadius.circular(MamRadius.button),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 16, color: on ? c.accent : c.fgFaint),
                const SizedBox(width: 8),
                Flexible(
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
                  const SizedBox(width: 8),
                  Icon(LucideIcons.externalLink, size: 12, color: c.fgFaint),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
