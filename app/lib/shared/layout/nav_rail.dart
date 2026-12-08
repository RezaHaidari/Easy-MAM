import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'navigation.dart';
import 'shell_commands.dart';

/// The web's nav rail (`NavRail` in `components/shell/nav.tsx`) on tablets and desktops: 64 px
/// wide, the logo in the top bar's height, then each place as an icon in a 40 × 28 pill over a
/// 10 px label, the current one tinted; Manage and Settings at the bottom.
class NavRail extends ConsumerWidget {
  const NavRail({super.key, required this.location, this.topInset = 0});

  final String location;

  /// Room above the rail for the macOS window buttons.
  final double topInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final all = watchDestinations(context, ref, location);
    final current = destinationOf(all, location);
    final badges = ref.watch(navBadgesProvider);
    final main = all.where((d) => d.section != NavSection.bottom).toList();
    Widget item(NavDestination d) {
      final i = main.indexOf(d);
      return _RailItem(
        destination: d,
        selected: d.route == current?.route,
        badge: badges[d.route],
        shortcut: i >= 0 && i < 9 ? goToShortcut(i) : null,
      );
    }

    return Semantics(
      container: true,
      label: l10n.navMain,
      child: Container(
        width: MamSize.rail,
        decoration: BoxDecoration(
          color: c.sidebar,
          border: Border(right: BorderSide(color: c.hairline)),
        ),
        padding: EdgeInsets.only(top: topInset, bottom: 8),
        child: Column(
          children: [
            Semantics(
              link: true,
              label: l10n.homeLabel,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.go('/ask'),
                child: Container(
                  height: MamSize.topbar,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.line)),
                  ),
                  child: Image.asset('assets/brand/logo.png', width: 28, height: 28, filterQuality: FilterQuality.medium),
                ),
              ),
            ),
            Expanded(
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: ListView(
                  padding: const EdgeInsets.only(top: 8),
                  children: [for (final d in main) item(d)],
                ),
              ),
            ),
            for (final d in all.where((d) => d.section == NavSection.bottom)) item(d),
          ],
        ),
      ),
    );
  }
}

class _RailItem extends StatefulWidget {
  const _RailItem({required this.destination, required this.selected, this.badge, this.shortcut});

  final NavDestination destination;
  final bool selected;
  final NavBadge? badge;
  final String? shortcut;

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final d = widget.destination;
    final on = widget.selected;
    final badge = widget.badge;
    final fg = on || _hover ? c.fg : c.fgFaint;
    final item = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.go(d.href),
        child: Padding(
          // py-2, with the web's gap-0.5 between items.
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                width: double.infinity,
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 28,
                      decoration: BoxDecoration(
                        color: on
                            ? c.fg.withValues(alpha: 0.11)
                            : _hover
                            ? c.surface4
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(MamRadius.navIcon),
                      ),
                      child: Icon(d.icon, size: 18, color: on ? c.accent : fg),
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      // A long name ("Recycle bin") takes a second line rather than being cut.
                      child: Text(
                        d.label,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, height: 1.3, fontWeight: FontWeight.w500, color: fg),
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null && badge.visible)
                PositionedDirectional(top: -4, end: 8, child: RailBadge(badge: badge)),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      link: true,
      selected: on,
      label: d.label,
      child: Tooltip(
        message: widget.shortcut == null ? d.label : context.l10n.navRailTip(d.label, widget.shortcut!),
        child: ExcludeSemantics(child: item),
      ),
    );
  }
}

/// The web's upload badge: failed uploads in red, else the running ones in the accent colour.
class RailBadge extends StatelessWidget {
  const RailBadge({super.key, required this.badge});

  final NavBadge badge;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: 16,
      constraints: const BoxConstraints(minWidth: 16),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: badge.alert ? c.danger : c.accent,
        borderRadius: BorderRadius.circular(MamRadius.capsule),
      ),
      child: Text(
        '${badge.count}',
        style: MamType.mono(size: 10, color: Colors.white, weight: FontWeight.w600).copyWith(height: 1),
      ),
    );
  }
}
