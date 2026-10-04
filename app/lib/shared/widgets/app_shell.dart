import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/entities/activity.dart';
import '../../features/activity/activity_controller.dart';
import '../../features/cloud/cloud_uploads.dart';
import '../../features/library/library_controller.dart';
import '../../features/library/media_import.dart';
import '../../features/library/widgets/drop_zone.dart';
import '../../features/settings/settings_controller.dart';
import '../../app/providers.dart';
import '../layout/breakpoints.dart';

/// Navigation + content. Phones get a bottom navigation bar (hidden on the full-screen
/// video and image pages); tablets and desktops a rail, with labels when there is room.
/// Workspace routes keep "Library" highlighted.
/// Models only appear in developer mode.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static List<String> routesFor({required bool developer}) => [
    '/',
    '/search',
    '/cloud',
    if (developer) '/models',
    '/activity',
    '/settings',
  ];

  static int indexOf(String location, List<String> routes) {
    for (var i = routes.length - 1; i > 0; i--) {
      if (location.startsWith(routes[i])) return i;
    }
    return 0;
  }

  bool get _isDetail =>
      location.startsWith('/video/') || location.startsWith('/image/') || location.startsWith('/cloud/asset/');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final size = WindowSize.of(context);
    final developer = ref.watch(settingsProvider.select((s) => s.developerMode));
    final routes = routesFor(developer: developer);
    final selected = indexOf(location, routes);
    final destinations = [
      (Icons.video_library_outlined, Icons.video_library_rounded, l10n.navLibrary),
      (Icons.manage_search_outlined, Icons.manage_search_rounded, l10n.navSearch),
      (Icons.cloud_outlined, Icons.cloud_rounded, l10n.navCloud),
      if (developer) (Icons.memory_outlined, Icons.memory_rounded, l10n.navModels),
      (null, null, l10n.navActivity),
      (Icons.tune_outlined, Icons.tune_rounded, l10n.navSettings),
    ];
    final uploading = ref.watch(cloudUploadsProvider.select((s) => s.activeCount));
    Widget icon(int i, {required bool selected}) {
      final d = destinations[i];
      if (d.$1 == null) return _ActivityIcon(selected: selected);
      final glyph = Icon(selected ? d.$2 : d.$1);
      // Files on their way to the cloud: how many, on its icon.
      if (routes[i] == '/cloud' && uploading > 0) return Badge(label: Text('$uploading'), child: glyph);
      return glyph;
    }

    // A phone on its side showing a video or image: all of the screen for it (the page
    // keeps its own controls clear of the notch).
    final screen = MediaQuery.sizeOf(context);
    if (_isDetail && screen.shortestSide < 600 && screen.width > screen.height) {
      return Scaffold(body: _ImportDropTarget(child: child));
    }
    // Clear of the status bar, notch and home indicator (the rail keeps the left edge).
    final body = SafeArea(
      left: size.isCompact,
      child: _ImportDropTarget(child: child),
    );
    final Widget scaffold;
    if (size.isCompact) {
      scaffold = Scaffold(
        body: body,
        bottomNavigationBar: _isDetail
            ? null
            : NavigationBar(
                selectedIndex: selected,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: (i) => context.go(routes[i]),
                destinations: [
                  for (var i = 0; i < destinations.length; i++)
                    NavigationDestination(
                      icon: icon(i, selected: false),
                      selectedIcon: icon(i, selected: true),
                      label: destinations[i].$3,
                    ),
                ],
              ),
      );
    } else {
      scaffold = Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              child: NavigationRail(
                selectedIndex: selected,
                labelType: size == WindowSize.expanded ? NavigationRailLabelType.all : NavigationRailLabelType.selected,
                minWidth: 76,
                groupAlignment: -0.9,
                leading: const Padding(padding: EdgeInsets.only(top: 18, bottom: 22), child: _AppMark()),
                destinations: [
                  for (var i = 0; i < destinations.length; i++)
                    NavigationRailDestination(
                      icon: icon(i, selected: false),
                      selectedIcon: icon(i, selected: true),
                      label: Text(destinations[i].$3),
                    ),
                ],
                onDestinationSelected: (i) => context.go(routes[i]),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return CallbackShortcuts(
      bindings: {
        // ⌘O on Apple platforms (iPad keyboards too), Ctrl+O elsewhere.
        SingleActivator(
          LogicalKeyboardKey.keyO,
          meta: Platform.isMacOS || Platform.isIOS,
          control: !(Platform.isMacOS || Platform.isIOS),
        ): () =>
            unawaited(_ImportDropTarget.pickAndImport(context)),
      },
      child: scaffold,
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark();

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.l10n.appTitle,
    child: Image.asset('assets/brand/logo.png', width: 36, height: 36, filterQuality: FilterQuality.medium),
  );
}

/// Videos, images and folders can be dropped on any page, and (phones and tablets) files
/// opened with or shared to the app arrive here too: they are added to the library
/// (which is shown) and analysed.
class _ImportDropTarget extends ConsumerStatefulWidget {
  const _ImportDropTarget({required this.child});
  final Widget child;

  static Future<void> pickAndImport(BuildContext context) async {
    final pick = await pickMedia(context);
    if (pick.isEmpty || !context.mounted) return;
    await _import(context, pick);
  }

  static Future<void> _import(BuildContext context, MediaPick pick) async {
    context.go('/');
    await importMedia(context, ProviderScope.containerOf(context).read(libraryProvider.notifier), pick);
  }

  @override
  ConsumerState<_ImportDropTarget> createState() => _ImportDropTargetState();
}

class _ImportDropTargetState extends ConsumerState<_ImportDropTarget> {
  StreamSubscription<List<String>>? _opened;

  @override
  void initState() {
    super.initState();
    final platform = ref.read(platformServicesProvider);
    if (platform.isMobile) {
      _opened = platform.openedFiles.listen((paths) {
        if (mounted) unawaited(_ImportDropTarget._import(context, MediaPick(paths: paths)));
      });
      // Ready to receive: files opened while the app was starting come now.
      unawaited(platform.init(mediaExtensions: [...videoExtensions, ...imageExtensions]));
    }
  }

  @override
  void dispose() {
    unawaited(_opened?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final platform = ref.watch(platformServicesProvider);
    return VideoDropTarget(
      hint: context.l10n.dropHint,
      nativeDragging: platform.isMobile ? platform.dragging : null,
      onFiles: (paths) => unawaited(_ImportDropTarget._import(context, MediaPick(paths: paths))),
      child: widget.child,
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
