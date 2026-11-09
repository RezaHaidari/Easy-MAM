import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/lucide_icons.dart';

import '../../app/l10n.dart';
import '../../domain/entities/activity.dart';
import '../../features/activity/activity_controller.dart';
import '../../features/cloud/cloud_account.dart';
import '../../features/cloud/cloud_uploads.dart';
import '../../features/settings/settings_controller.dart';

/// Where a destination is listed in the sidebar.
enum NavSection { library, cloud, app, bottom }

/// One place of the app: a sidebar row on Macs and iPads, a tab on iPhones.
class NavDestination {
  const NavDestination({
    required this.route,
    required this.icon,
    required this.label,
    required this.section,
    this.tab = true,
    this.exact = false,
  });

  final String route;
  final IconData icon;
  final String label;
  final NavSection section;

  /// Shown in the iPhone tab bar.
  final bool tab;

  /// Selected only on exactly [route] (not on the pages under it).
  final bool exact;

  bool matches(String location) => exact
      ? location == route
      : (route == '/' ? location == '/' : location == route || location.startsWith('$route/'));
}

/// The app's destinations, in order. Models only appear in developer mode, Manage for the
/// cloud project's owners and administrators ([manager]).
List<NavDestination> appDestinations(
  BuildContext context, {
  required bool developer,
  bool manager = false,
  bool local = true,
}) {
  final l10n = context.l10n;
  // Fully in the cloud (the default, as on the web): the library is the cloud's, Search
  // searches it, and the pages of files on this device are not there.
  if (!local) {
    return [
      NavDestination(route: '/cloud', icon: LucideIcons.library, label: l10n.navLibrary, section: NavSection.library),
      NavDestination(route: '/search', icon: LucideIcons.search, label: l10n.navSearch, section: NavSection.library),
      NavDestination(
        route: '/cloud/favorites',
        icon: LucideIcons.star,
        label: l10n.navFavorites,
        section: NavSection.library,
        exact: true,
      ),
      NavDestination(
        route: '/cloud/uploads',
        icon: LucideIcons.uploadCloud,
        label: l10n.cloudUploadsTitle,
        section: NavSection.cloud,
        tab: false,
        exact: true,
      ),
      NavDestination(
        route: '/cloud/recycle',
        icon: LucideIcons.trash2,
        label: l10n.navRecycleBin,
        section: NavSection.cloud,
        tab: false,
        exact: true,
      ),
      if (manager)
        NavDestination(
          route: '/manage',
          icon: LucideIcons.slidersHorizontal,
          label: l10n.navManage,
          section: NavSection.cloud,
          tab: false,
        ),
      NavDestination(route: '/activity', icon: LucideIcons.activity, label: l10n.navActivity, section: NavSection.app),
      if (developer)
        NavDestination(route: '/models', icon: LucideIcons.cpu, label: l10n.navModels, section: NavSection.app),
      NavDestination(
        route: '/settings',
        icon: LucideIcons.settings,
        label: l10n.navSettings,
        section: NavSection.bottom,
      ),
    ];
  }
  return [
    NavDestination(route: '/', icon: LucideIcons.library, label: l10n.navLibrary, section: NavSection.library),
    NavDestination(route: '/search', icon: LucideIcons.search, label: l10n.navSearch, section: NavSection.library),
    NavDestination(
      route: '/favorites',
      icon: LucideIcons.star,
      label: l10n.navFavorites,
      section: NavSection.library,
      tab: false,
    ),
    NavDestination(
      route: '/recent',
      icon: LucideIcons.clock,
      label: l10n.navRecent,
      section: NavSection.library,
      tab: false,
    ),
    NavDestination(
      route: '/cloud',
      icon: LucideIcons.cloud,
      label: l10n.navCloud,
      section: NavSection.cloud,
      exact: false,
    ),
    NavDestination(
      route: '/cloud/uploads',
      icon: LucideIcons.uploadCloud,
      label: l10n.cloudUploadsTitle,
      section: NavSection.cloud,
      tab: false,
      exact: true,
    ),
    NavDestination(
      route: '/cloud/recycle',
      icon: LucideIcons.trash2,
      label: l10n.navRecycleBin,
      section: NavSection.cloud,
      tab: false,
      exact: true,
    ),
    if (manager)
      NavDestination(
        route: '/manage',
        icon: LucideIcons.slidersHorizontal,
        label: l10n.navManage,
        section: NavSection.cloud,
        tab: false,
      ),
    NavDestination(route: '/activity', icon: LucideIcons.activity, label: l10n.navActivity, section: NavSection.app),
    if (developer)
      NavDestination(route: '/models', icon: LucideIcons.cpu, label: l10n.navModels, section: NavSection.app),
    NavDestination(route: '/settings', icon: LucideIcons.settings, label: l10n.navSettings, section: NavSection.bottom),
  ];
}

/// The destination [location] belongs to: the most specific match. Video and image pages
/// belong to the library, cloud files to the cloud.
NavDestination? destinationOf(List<NavDestination> all, String location) {
  NavDestination? best;
  for (final d in all) {
    if (d.matches(location) && (best == null || d.route.length > best.route.length)) best = d;
  }
  if (best != null) return best;
  if (location.startsWith('/video/') || location.startsWith('/image/')) return all.first;
  return null;
}

/// A count on a destination: running uploads on Cloud, running tasks (or a red dot after a
/// failure) on Activity.
class NavBadge {
  const NavBadge({this.count = 0, this.alert = false});
  final int count;
  final bool alert;
  bool get visible => count > 0 || alert;
}

final navBadgesProvider = Provider<Map<String, NavBadge>>((ref) {
  final uploading = ref.watch(cloudUploadsProvider.select((s) => s.activeCount));
  final (running, failed) = ref.watch(
    activityProvider.select((s) {
      final cutoff = DateTime.now().subtract(const Duration(minutes: 10));
      return (
        s.records.where((r) => r.isRunning).length,
        s.records.any((r) => r.status == ActivityStatus.failed && (r.endedAt?.isAfter(cutoff) ?? false)),
      );
    }),
  );
  return {
    '/cloud': NavBadge(count: uploading),
    '/cloud/uploads': NavBadge(count: uploading),
    '/activity': NavBadge(count: running, alert: failed),
  };
});

/// Whether the signed-in person owns or administers the cloud project (Manage is theirs).
final projectManagerProvider = Provider<bool>(
  (ref) => const ['Owner', 'Admin'].contains(ref.watch(cloudAccountProvider.select((s) => s.project?.role))),
);

/// Whether the library of files on this device is shown (on-device AI or processing on).
final localLibraryProvider = Provider<bool>((ref) => ref.watch(settingsProvider.select((s) => s.localLibrary)));

final developerModeProvider = Provider<bool>((ref) => ref.watch(settingsProvider.select((s) => s.developerMode)));

/// Back and forward through the places visited in this window (the toolbar arrows).
class NavHistory extends ChangeNotifier {
  final _back = <String>[];
  final _forward = <String>[];
  String? _current;
  bool _moving = false;

  bool get canGoBack => _back.isNotEmpty;
  bool get canGoForward => _forward.isNotEmpty;

  /// Records that the window now shows [location].
  void visit(String location) {
    if (location == _current) return;
    if (!_moving) {
      if (_current != null) _back.add(_current!);
      _forward.clear();
      if (_back.length > 100) _back.removeAt(0);
    }
    _current = location;
    _moving = false;
    notifyListeners();
  }

  /// The location to go back to (and moves the current one forward).
  String? back() {
    if (_back.isEmpty || _current == null) return null;
    _forward.add(_current!);
    _moving = true;
    return _back.removeLast();
  }

  String? forward() {
    if (_forward.isEmpty || _current == null) return null;
    _back.add(_current!);
    _moving = true;
    return _forward.removeLast();
  }
}
