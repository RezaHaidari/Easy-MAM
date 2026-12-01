import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/lucide_icons.dart';

import '../../app/l10n.dart';
import '../../domain/entities/activity.dart';
import '../../features/activity/activity_controller.dart';
import '../../features/cloud/cloud_account.dart';
import '../../features/cloud/cloud_capabilities.dart';
import '../../features/cloud/cloud_uploads.dart';
import '../../features/settings/settings_controller.dart';

/// Where a destination is listed: the web's rail (in order, with ⌥1…), the on-device library
/// (only with the local library switched on), or the bottom group (Manage, Settings).
enum NavSection { main, local, bottom }

/// One place of the app: an item of the web's rail on tablets and desktops, a tab on phones
/// (the first four, the rest under More), as in the web's `components/shell/nav.tsx`.
class NavDestination {
  const NavDestination({
    required this.route,
    required this.icon,
    required this.label,
    required this.section,
    String? href,
    this.exact = false,
    this.also = const [],
  }) : href = href ?? route;

  /// The place's own path (what selects it).
  final String route;

  /// Where a click goes (the Library opens where it was left).
  final String href;
  final IconData icon;
  final String label;
  final NavSection section;

  /// Selected only on exactly [route] (not on the pages under it).
  final bool exact;

  /// Other places that belong here (Browse is also the search and asset pages, as on the web).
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

/// The places this person can open, in the web's rail order (`useNav`): Find, Library, Browse,
/// Timeline, Saved, Uploads, Activity, Recycle bin, then People where face recognition is
/// available; Manage (project owners and administrators, [manager]) and Settings at the bottom.
/// With the library of files on this device switched on ([local]), its pages come after the
/// web's; Models only appear in developer mode.
List<NavDestination> appDestinations(
  BuildContext context, {
  required bool developer,
  bool manager = false,
  bool local = false,
  bool people = false,
  String? libraryPlace,
}) {
  final l10n = context.l10n;
  return [
    NavDestination(
      route: '/ask',
      icon: LucideIcons.sparkles,
      label: l10n.navFind,
      section: NavSection.main,
    ),
    NavDestination(
      route: '/library',
      href: libraryPlace,
      icon: LucideIcons.folderTree,
      label: l10n.navLibrary,
      section: NavSection.main,
    ),
    NavDestination(
      route: '/start',
      icon: LucideIcons.search,
      label: l10n.navBrowse,
      section: NavSection.main,
      also: const ['/search', '/asset'],
    ),
    NavDestination(route: '/timeline', icon: LucideIcons.calendarClock, label: l10n.navTimeline, section: NavSection.main),
    NavDestination(route: '/saved', icon: LucideIcons.bookmark, label: l10n.navSaved, section: NavSection.main),
    NavDestination(route: '/uploads', icon: LucideIcons.uploadCloud, label: l10n.cloudUploadsTitle, section: NavSection.main),
    NavDestination(route: '/activity', icon: LucideIcons.activity, label: l10n.navActivity, section: NavSection.main),
    NavDestination(route: '/recycle-bin', icon: LucideIcons.trash2, label: l10n.navRecycleBin, section: NavSection.main),
    if (people)
      NavDestination(route: '/people', icon: LucideIcons.users2, label: l10n.navPeople, section: NavSection.main),
    if (local) ...[
      NavDestination(
        route: '/local',
        icon: LucideIcons.hardDrive,
        label: l10n.navLocalFiles,
        section: NavSection.local,
        exact: true,
        also: const ['/local/video', '/local/image'],
      ),
      NavDestination(route: '/local/favorites', icon: LucideIcons.star, label: l10n.navFavorites, section: NavSection.local),
      NavDestination(route: '/local/recent', icon: LucideIcons.clock, label: l10n.navRecent, section: NavSection.local),
    ],
    if (local && developer)
      NavDestination(route: '/local/models', icon: LucideIcons.cpu, label: l10n.navModels, section: NavSection.local),
    if (manager)
      NavDestination(route: '/manage', icon: LucideIcons.shieldCheck, label: l10n.navManage, section: NavSection.bottom),
    NavDestination(route: '/settings', icon: LucideIcons.settings, label: l10n.navSettings, section: NavSection.bottom),
  ];
}

/// The destinations as the shell shows them now (the providers read for [appDestinations]).
List<NavDestination> watchDestinations(BuildContext context, WidgetRef ref, String location) {
  final place = ref.watch(libraryPlaceProvider);
  return appDestinations(
    context,
    developer: ref.watch(developerModeProvider),
    manager: ref.watch(projectManagerProvider),
    local: ref.watch(localLibraryProvider),
    people: ref.watch(faceAvailableProvider).value ?? false,
    // Inside the Library its item goes to the top level; elsewhere back to where it was left.
    libraryPlace: location.startsWith('/library') ? '/library' : place,
  );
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

/// Where the Library was left in this project (folder and selected asset, the web's
/// `lib/library-place.ts`): the Library item of the rail opens there.
final libraryPlaceProvider = NotifierProvider<LibraryPlace, String?>(LibraryPlace.new);

class LibraryPlace extends Notifier<String?> {
  final _byProject = <int?, String>{};

  @override
  String? build() {
    final project = ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    return _byProject[project];
  }

  /// Records [location] (a `/library?…` address) as this project's place.
  void visit(String location) {
    final project = ref.read(cloudAccountProvider).project?.id;
    if (_byProject[project] == location) return;
    _byProject[project] = location;
    state = location;
  }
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
    '/uploads': NavBadge(count: failed > 0 ? failed : active, alert: failed > 0),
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
