import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../ui/ui.dart';
import 'compact_panel.dart';
import 'nav_rail.dart' show RailBadge;
import 'navigation.dart';

/// The web's bottom tab bar on phones (`BottomTabs` in `components/shell/nav.tsx`), drawn as
/// the iOS tab bar: 56 pt plus the home indicator on a translucent material, Find, Library,
/// Browse and Manage (for owners and admins; else the next place), and More with the rest (an
/// action sheet).
class BottomTabs extends ConsumerWidget {
  const BottomTabs({super.key, required this.location, this.actions = const []});

  final String location;
  final List<MamMenuEntry> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final all = watchDestinations(context, ref, location);
    final main = all.where((d) => d.section != NavSection.bottom).toList();
    final manage = all.where((d) => d.route == '/manage').firstOrNull;
    final tabs = CompactPanelHost.active(context)
        ? main.where((d) => const {'/ask', '/library', '/uploads', '/activity'}.contains(d.route)).toList()
        : manage != null
        ? [...main.take(3), manage]
        : main.take(4).toList();
    final more = all.where((d) => !tabs.contains(d));
    final current = destinationOf(all, location);
    final badges = ref.watch(navBadgesProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;

    Widget tab({required IconData icon, required String label, required bool on, required VoidCallback onTap, NavBadge? badge}) {
      final color = on ? c.accent : c.fgFaint;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              unawaited(HapticFeedback.selectionClick());
              onTap();
            },
            child: ExcludeSemantics(
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 20, color: color),
                      const SizedBox(height: 2),
                      Text(label, style: TextStyle(fontSize: 10, height: 1.4, fontWeight: FontWeight.w500, color: color)),
                    ],
                  ),
                  if (badge != null && badge.visible) PositionedDirectional(top: 2, end: 8, child: RailBadge(badge: badge)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.compose(
          outer: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          inner: const ColorFilter.matrix(_saturate18),
        ),
        child: Container(
          height: MamSize.tabbar + bottom,
          padding: EdgeInsets.only(bottom: bottom),
          decoration: BoxDecoration(
            color: c.material,
            border: Border(top: BorderSide(color: c.hairline)),
          ),
          child: Row(
            children: [
              for (final d in tabs)
                tab(
                  icon: d.icon,
                  label: d.label,
                  on: d.route == current?.route,
                  badge: badges[d.route],
                  onTap: () => context.go(d.href),
                ),
              Builder(
                builder: (anchor) => tab(
                  icon: LucideIcons.moreHorizontal,
                  label: l10n.tabMore,
                  on: more.any((d) => d.route == current?.route),
                  onTap: () => unawaited(
                    showMamMenuAt(
                      anchor,
                      alignEnd: true,
                      entries: [
                        for (final d in more) MamMenuItem(label: d.label, icon: d.icon, onSelect: () => context.go(d.href)),
                        if (actions.isNotEmpty) const MamMenuSeparator(),
                        ...actions,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `saturate(1.8)` of the web's tab bar material, as a colour matrix.
const _saturate18 = <double>[
  1.6302, -0.5722, -0.0580, 0, 0, //
  -0.1698, 1.2278, -0.0580, 0, 0, //
  -0.1698, -0.5722, 1.7420, 0, 0, //
  0, 0, 0, 1, 0, //
];
