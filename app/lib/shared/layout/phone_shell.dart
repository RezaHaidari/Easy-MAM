import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'navigation.dart';

/// The iPhone layout: the page above a translucent tab bar (hidden on video and image
/// pages, which use the whole screen).
class PhoneShell extends ConsumerWidget {
  const PhoneShell({super.key, required this.location, required this.showTabs, required this.child});

  final String location;
  final bool showTabs;
  final Widget child;

  static IconData _cupertinoIcon(String route) => switch (route) {
    '/' => CupertinoIcons.square_stack_3d_up,
    '/search' => CupertinoIcons.search,
    '/cloud/favorites' => CupertinoIcons.star,
    '/cloud' => CupertinoIcons.cloud,
    '/activity' => CupertinoIcons.waveform_path_ecg,
    '/models' => CupertinoIcons.cube_box,
    _ => CupertinoIcons.gear_alt,
  };

  static IconData _cupertinoIconOn(String route) => switch (route) {
    '/' => CupertinoIcons.square_stack_3d_up_fill,
    '/search' => CupertinoIcons.search,
    '/cloud/favorites' => CupertinoIcons.star_fill,
    '/cloud' => CupertinoIcons.cloud_fill,
    '/activity' => CupertinoIcons.waveform_path_ecg,
    '/models' => CupertinoIcons.cube_box_fill,
    _ => CupertinoIcons.gear_alt_fill,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final developer = ref.watch(developerModeProvider);
    final tabs = appDestinations(
      context,
      developer: developer,
      local: ref.watch(localLibraryProvider),
    ).where((d) => d.tab).toList();
    final current = destinationOf(tabs, location);
    final index = current == null ? 0 : tabs.indexWhere((t) => t.route == current.route).clamp(0, tabs.length - 1);
    final badges = ref.watch(navBadgesProvider);

    Widget icon(NavDestination d, {required bool on}) {
      // (Fully in the cloud, the cloud is the Library tab.)
      final route = d.route == '/cloud' && d.label == context.l10n.navLibrary ? '/' : d.route;
      final glyph = Icon(on ? _cupertinoIconOn(route) : _cupertinoIcon(route));
      final b = badges[d.route];
      if (b == null || !b.visible) return glyph;
      return Badge(
        backgroundColor: c.danger,
        label: b.count > 0 ? Text('${b.count}') : null,
        smallSize: 8,
        child: glyph,
      );
    }

    return Scaffold(
      extendBody: true,
      body: SafeArea(child: child),
      bottomNavigationBar: showTabs
          ? CupertinoTabBar(
              currentIndex: index,
              activeColor: c.accent,
              inactiveColor: c.fgFaint,
              backgroundColor: c.material,
              border: Border(top: BorderSide(color: c.hairline, width: 0.5)),
              iconSize: 26,
              onTap: (i) => context.go(tabs[i].route),
              items: [
                for (final d in tabs)
                  BottomNavigationBarItem(icon: icon(d, on: false), activeIcon: icon(d, on: true), label: d.label),
              ],
            )
          : null,
    );
  }
}
