import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/entities/activity.dart';
import '../../features/activity/activity_controller.dart';

/// Navigation rail + content. Workspace routes keep "Library" highlighted.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const _routes = ['/', '/search', '/models', '/activity', '/settings'];

  int get _index {
    if (location.startsWith('/search')) return 1;
    if (location.startsWith('/models')) return 2;
    if (location.startsWith('/activity')) return 3;
    if (location.startsWith('/settings')) return 4;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _index,
            labelType: NavigationRailLabelType.all,
            minWidth: 76,
            groupAlignment: -0.9,
            leading: Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 22),
              child: Tooltip(
                message: l10n.appTitle,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: LinearGradient(
                      colors: [scheme.primary, Color.lerp(scheme.primary, const Color(0xFF10B981), 0.55)!],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: const Icon(Icons.auto_awesome_motion_rounded, color: Colors.white, size: 19),
                ),
              ),
            ),
            destinations: [
              NavigationRailDestination(
                icon: const Icon(Icons.video_library_outlined),
                selectedIcon: const Icon(Icons.video_library_rounded),
                label: Text(l10n.navLibrary),
              ),
              NavigationRailDestination(
                icon: const Icon(Icons.manage_search_outlined),
                selectedIcon: const Icon(Icons.manage_search_rounded),
                label: Text(l10n.navSearch),
              ),
              NavigationRailDestination(
                icon: const Icon(Icons.memory_outlined),
                selectedIcon: const Icon(Icons.memory_rounded),
                label: Text(l10n.navModels),
              ),
              NavigationRailDestination(
                icon: const _ActivityIcon(selected: false),
                selectedIcon: const _ActivityIcon(selected: true),
                label: Text(l10n.navActivity),
              ),
              NavigationRailDestination(
                icon: const Icon(Icons.tune_outlined),
                selectedIcon: const Icon(Icons.tune_rounded),
                label: Text(l10n.navSettings),
              ),
            ],
            onDestinationSelected: (i) => context.go(_routes[i]),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Rail icon with the number of running processes, or a red dot after a failure.
class _ActivityIcon extends ConsumerWidget {
  const _ActivityIcon({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (running, failedRecently) = ref.watch(
      activityProvider.select((s) {
        final cutoff = DateTime.now().subtract(const Duration(minutes: 10));
        return (
          s.records.where((r) => r.isRunning).length,
          s.records.any((r) => r.status == ActivityStatus.failed && (r.endedAt?.isAfter(cutoff) ?? false)),
        );
      }),
    );
    final icon = Icon(selected ? Icons.monitor_heart_rounded : Icons.monitor_heart_outlined);
    if (running > 0) return Badge(label: Text('$running'), child: icon);
    if (failedRecently) return Badge(backgroundColor: StatusPalette.error, child: icon);
    return icon;
  }
}
