import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/lucide_icons.dart';

import '../../app/l10n.dart';
import '../../domain/entities/activity.dart';
import '../../features/activity/activity_controller.dart';
import '../../features/cloud/cloud_account.dart';
import '../../features/cloud/cloud_uploads.dart';
import '../../features/settings/settings_controller.dart';

/// Where a destination is listed: the main list (the web's rail, in order, with ⌥⌘1…),
/// the on-device extras (with on-device AI or processing on), or the bottom group.
enum NavSection { main, local, cloud, bottom }

/// One place of the app: a sidebar row on Macs and iPads, a tab on iPhones (the first four,
/// the rest under More), as the web's rail and bottom tabs (`components/shell/nav.tsx`).
class NavDestination {
  const NavDestination({
    required this.route,
    required this.icon,
    required this.label,
    required this.section,
    this.exact = false,
    this.also = const [],
  });

  final String route;
  final IconData icon;
  final String label;
  final NavSection section;

  /// Selected only on exactly [route] (not on the pages under it).
  final bool exact;

  /// Other places that belong here (an asset page belongs to Search, as on the web).
  final List<String> also;

  bool matches(String location) => _length(location) > 0;

  /// How specifically [location] matches (0: not at all).
  int _length(String location) {
    var best = 0;
    final own = exact
        ? location == route
        : (route == '/' ? location == '/' : location == route || location.startsWith('$route/'));
    if (own) best = route.length;
    for (final a in also) {
      if ((location == a || location.startsWith('$a/')) && a.length > best) best = a.length;
    }
    return best;
  }
}

/// The app's destinations, in the web's order: Search, Library, Saved, Uploads, Activity,
/// Recycle bin, then Manage (the cloud project's owners and administrators, [manager]) and
/// Settings at the bottom. With the library of files on this device shown ([local]), its
/// pages come after them; Models only appear in developer mode.
List<NavDestination> appDestinations(
  BuildContext context, {
  required bool developer,
  bool manager = false,
  bool local = true,
}) {
  final l10n = context.l10n;
  return [
    NavDestination(
      route: '/search',
      icon: LucideIcons.search,
      label: l10n.navSearch,
      section: NavSection.main,
      also: const ['/cloud/asset'],
    ),
    NavDestination(route: '/cloud', icon: LucideIcons.folderTree, label: l10n.navLibrary, section: NavSection.main),
    NavDestination(
      route: '/cloud/favorites',
      icon: LucideIcons.bookmark,
      label: l10n.navSaved,
      section: NavSection.main,
      exact: true,
    ),
    NavDestination(
      route: '/cloud/uploads',
      icon: LucideIcons.uploadCloud,
      label: l10n.cloudUploadsTitle,
      section: NavSection.main,
      exact: true,
    ),
    NavDestination(route: '/activity', icon: LucideIcons.activity, label: l10n.navActivity, section: NavSection.main),
    NavDestination(
      route: '/cloud/recycle',
      icon: LucideIcons.trash2,
      label: l10n.navRecycleBin,
      section: NavSection.main,
      exact: true,
    ),
    if (local) ...[
      NavDestination(
        route: '/',
        icon: LucideIcons.hardDrive,
        label: l10n.navLocalFiles,
        section: NavSection.local,
        also: const ['/video', '/image'],
      ),
      NavDestination(route: '/favorites', icon: LucideIcons.star, label: l10n.navFavorites, section: NavSection.local),
      NavDestination(route: '/recent', icon: LucideIcons.clock, label: l10n.navRecent, section: NavSection.local),
    ],
    if (developer)
      NavDestination(route: '/models', icon: LucideIcons.cpu, label: l10n.navModels, section: NavSection.local),
    if (manager)
      NavDestination(
        route: '/manage',
        icon: LucideIcons.shieldCheck,
        label: l10n.navManage,
        section: NavSection.bottom,
      ),
    NavDestination(route: '/settings', icon: LucideIcons.settings, label: l10n.navSettings, section: NavSection.bottom),
  ];
}

/// The destination [location] belongs to: the most specific match.
NavDestination? destinationOf(List<NavDestination> all, String location) {
  NavDestination? best;
  var length = 0;
  for (final d in all) {
    final l = d._length(location);
    if (l > length) {
      best = d;
      length = l;
    }
  }
  return best;
}

/// A count on a destination: the web's badge on Uploads (failed uploads in red, else the
/// ones running in the accent colour) and, with on-device processing, tasks on Activity.
class NavBadge {
  const NavBadge({this.count = 0, this.alert = false});
  final int count;

  /// Red (something failed).
  final bool alert;
  bool get visible => count > 0 || alert;
}

final navBadgesProvider = Provider<Map<String, NavBadge>>((ref) {
  final (active, failed) = ref.watch(cloudUploadsProvider.select((s) => (s.activeCount, s.failedCount)));
  final local = ref.watch(localLibraryProvider);
  final (running, failedTask) = !local
      ? (0, false)
      : ref.watch(
          activityProvider.select((s) {
            final cutoff = DateTime.now().subtract(const Duration(minutes: 10));
            return (
              s.records.where((r) => r.isRunning).length,
              s.records.any((r) => r.status == ActivityStatus.failed && (r.endedAt?.isAfter(cutoff) ?? false)),
            );
          }),
        );
  return {
    '/cloud/uploads': NavBadge(count: failed > 0 ? failed : active, alert: failed > 0),
    '/activity': NavBadge(count: running, alert: failedTask),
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
