import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../features/activity/activity_controller.dart';
import '../../features/activity/notifications.dart';
import '../../features/cloud/cloud_account.dart';
import '../../features/cloud/cloud_search.dart';
import '../../features/cloud/search/omnibox.dart';
import '../../features/cloud/cloud_uploads.dart';
import '../../features/library/library_controller.dart';
import '../../features/search/search_controller.dart';
import '../../features/search/widgets/search_field.dart';
import '../ui/ui.dart';
import 'navigation.dart';

/// The window of a Mac (and of an iPad, and of Windows and Linux): a source-list sidebar,
/// a unified toolbar with the search field, the page, and a status strip. On macOS the
/// sidebar runs under the traffic lights and the toolbar moves the window.
class DesktopShell extends ConsumerStatefulWidget {
  const DesktopShell({
    super.key,
    required this.location,
    required this.history,
    required this.onImport,
    required this.child,
  });

  final String location;
  final NavHistory history;
  final VoidCallback onImport;
  final Widget child;

  @override
  ConsumerState<DesktopShell> createState() => DesktopShellState();
}

/// Lets pages know the window's toolbar already holds the search field and the Add
/// button (so they need not show their own).
class ShellChrome extends InheritedWidget {
  const ShellChrome({super.key, required this.toolbar, required super.child});

  final bool toolbar;

  static bool hasToolbar(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellChrome>()?.toolbar ?? false;

  @override
  bool updateShouldNotify(ShellChrome oldWidget) => toolbar != oldWidget.toolbar;
}

class DesktopShellState extends ConsumerState<DesktopShell> {
  static const _window = MethodChannel('easymam/platform');
  static const sidebarWidth = 220.0;

  /// Space for the traffic lights on macOS (the window has a full-size content view).
  static double get trafficLights => defaultTargetPlatform == TargetPlatform.macOS ? 78 : 0;

  bool? _sidebar; // null: automatic (shown when the window is wide enough)
  final _search = FocusNode(debugLabel: 'toolbar search');

  bool _sidebarShown(double width) => _sidebar ?? width >= 860;

  void toggleSidebar() => setState(() => _sidebar = !_sidebarShown(MediaQuery.sizeOf(context).width));

  void focusSearch() => _search.requestFocus();

  void back() {
    final to = widget.history.back();
    if (to != null) context.go(to);
  }

  void forward() {
    final to = widget.history.forward();
    if (to != null) context.go(to);
  }

  static void _windowCall(String method) {
    if (defaultTargetPlatform != TargetPlatform.macOS) return;
    unawaited(_window.invokeMethod<void>(method).catchError((Object _) {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final developer = ref.watch(developerModeProvider);
    final destinations = appDestinations(
      context,
      developer: developer,
      manager: ref.watch(projectManagerProvider),
      local: ref.watch(localLibraryProvider),
    );
    final selected = destinationOf(destinations, widget.location);
    final width = MediaQuery.sizeOf(context).width;
    final showSidebar = _sidebarShown(width);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Toolbar(
          leadingInset: showSidebar ? 0 : trafficLights,
          history: widget.history,
          search: _search,
          onToggleSidebar: toggleSidebar,
          onBack: back,
          onForward: forward,
          onImport: widget.onImport,
          onDrag: () => _windowCall('startWindowDrag'),
          onZoom: () => _windowCall('zoomWindow'),
        ),
        Expanded(
          child: ColoredBox(
            color: c.surface0,
            child: ShellChrome(toolbar: true, child: widget.child),
          ),
        ),
        const _StatusStrip(),
      ],
    );

    Widget shell = Scaffold(
      backgroundColor: c.surface0,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: MamMotion.of(context, MamMotion.slide),
            curve: Curves.easeOut,
            alignment: Alignment.centerLeft,
            child: showSidebar
                ? _Sidebar(
                    destinations: destinations,
                    selected: selected,
                    topInset: trafficLights > 0 ? MamSize.toolbar : 0,
                    onDrag: () => _windowCall('startWindowDrag'),
                  )
                : const SizedBox(height: double.infinity),
          ),
          Expanded(child: content),
        ],
      ),
    );

    shell = CallbackShortcuts(
      bindings: {
        primaryShortcut(LogicalKeyboardKey.keyF): focusSearch,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true, meta: true): toggleSidebar,
        primaryShortcut(LogicalKeyboardKey.bracketLeft): back,
        primaryShortcut(LogicalKeyboardKey.bracketRight): forward,
        primaryShortcut(LogicalKeyboardKey.comma): () => context.go('/settings'),
        for (final (i, d) in destinations.where((d) => d.section != NavSection.bottom).indexed)
          if (i < 9)
            SingleActivator(
              LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
              alt: true,
              meta: isApplePlatform,
              control: !isApplePlatform,
            ): () =>
                context.go(d.route),
      },
      child: shell,
    );
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      shell = _MacMenus(
        destinations: destinations,
        sidebarShown: showSidebar,
        onImport: widget.onImport,
        onToggleSidebar: toggleSidebar,
        onFind: focusSearch,
        onBack: back,
        onForward: forward,
        child: shell,
      );
    }
    return shell;
  }
}

// ---------------------------------------------------------------------------------------- sidebar

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.destinations, required this.selected, required this.topInset, required this.onDrag});

  final List<NavDestination> destinations;
  final NavDestination? selected;
  final double topInset;
  final VoidCallback onDrag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final badges = ref.watch(navBadgesProvider);
    Widget row(NavDestination d) => _SidebarRow(
      destination: d,
      selected: identical(d, selected) || d.route == selected?.route,
      badge: badges[d.route],
    );
    Widget section(String? title, NavSection s) {
      final items = destinations.where((d) => d.section == s).toList();
      if (items.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 8, 4),
                child: Text(title, style: MamType.label(context)),
              ),
            ...items.map(row),
          ],
        ),
      );
    }

    return Container(
      width: DesktopShellState.sidebarWidth,
      decoration: BoxDecoration(
        color: c.sidebar,
        border: Border(right: BorderSide(color: c.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (topInset > 0)
            // The traffic lights sit here; dragging the empty space moves the window.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => onDrag(),
              child: SizedBox(height: topInset),
            )
          else
            const _Brand(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              children: [
                section(null, NavSection.library),
                section(l10n.navSectionCloud, NavSection.cloud),
                section(l10n.navSectionApp, NavSection.app),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Column(children: destinations.where((d) => d.section == NavSection.bottom).map(row).toList()),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MamSize.toolbar,
    child: Row(
      children: [
        const SizedBox(width: 16),
        Image.asset('assets/brand/logo.png', width: 24, height: 24, filterQuality: FilterQuality.medium),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            context.l10n.appTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      ],
    ),
  );
}

class _SidebarRow extends StatefulWidget {
  const _SidebarRow({required this.destination, required this.selected, this.badge});

  final NavDestination destination;
  final bool selected;
  final NavBadge? badge;

  @override
  State<_SidebarRow> createState() => _SidebarRowState();
}

class _SidebarRowState extends State<_SidebarRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final d = widget.destination;
    final badge = widget.badge;
    final desktop = isDesktopPlatform;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: d.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.go(d.route),
          child: Container(
            height: desktop ? 28 : 44,
            margin: const EdgeInsets.only(bottom: 1),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: widget.selected
                  ? c.fg.withValues(alpha: 0.11)
                  : _hover
                  ? c.fg.withValues(alpha: 0.05)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.navIcon),
            ),
            child: Row(
              children: [
                Icon(d.icon, size: desktop ? 16 : 20, color: c.accent),
                SizedBox(width: desktop ? 8 : 12),
                Expanded(
                  child: Text(
                    d.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w400),
                  ),
                ),
                if (badge != null && badge.count > 0)
                  Text(
                    '${badge.count}',
                    style: MamType.mono(size: 11, color: c.fgFaint, weight: FontWeight.w600),
                  )
                else if (badge != null && badge.alert)
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: c.danger, shape: BoxShape.circle),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------- toolbar

class _Toolbar extends ConsumerStatefulWidget {
  const _Toolbar({
    required this.leadingInset,
    required this.history,
    required this.search,
    required this.onToggleSidebar,
    required this.onBack,
    required this.onForward,
    required this.onImport,
    required this.onDrag,
    required this.onZoom,
  });

  final double leadingInset;
  final NavHistory history;
  final FocusNode search;
  final VoidCallback onToggleSidebar;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onImport;
  final VoidCallback onDrag;
  final VoidCallback onZoom;

  @override
  ConsumerState<_Toolbar> createState() => _ToolbarState();
}

class _ToolbarState extends ConsumerState<_Toolbar> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: ref.read(librarySearchProvider).query);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Fully in the cloud: the toolbar searches it (on Enter, as the web does).
  bool get _cloud => !ref.read(localLibraryProvider);

  void _typed(String q) {
    if (_cloud) {
      if (q.trim().isEmpty) unawaited(ref.read(cloudSearchProvider.notifier).run(text: ''));
      return;
    }
    ref.read(librarySearchProvider.notifier).type(q);
    final at = GoRouterState.of(context).uri.path;
    if (q.trim().isNotEmpty && at != '/search') context.go('/search');
  }

  void _submit(String q) {
    if (_cloud) {
      ref.read(librarySearchProvider.notifier).remember(q);
      unawaited(ref.read(cloudSearchProvider.notifier).run(text: q));
      if (GoRouterState.of(context).uri.path != '/search') context.go('/search');
      return;
    }
    final search = ref.read(librarySearchProvider.notifier)..remember(q);
    unawaited(search.search(q));
    if (GoRouterState.of(context).uri.path != '/search') context.go('/search');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    // Follow searches started elsewhere (a suggestion, a keyword on a video page).
    final local = ref.watch(localLibraryProvider);
    ref.listen(librarySearchProvider.select((s) => s.query), (_, q) {
      if (local && q != _text.text) _text.text = q;
    });
    ref.listen(cloudSearchProvider, (_, _) {
      final w = ref.read(cloudSearchProvider.notifier).words;
      if (!local && w != _text.text) _text.text = w;
    });
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => widget.onDrag(),
      onDoubleTap: widget.onZoom,
      child: Container(
        height: MamSize.toolbar,
        padding: EdgeInsets.only(left: widget.leadingInset + 8, right: 12),
        decoration: BoxDecoration(
          color: c.toolbar,
          border: Border(bottom: BorderSide(color: c.hairline)),
        ),
        child: Row(
          children: [
            MamButton.icon(icon: LucideIcons.panelLeft, tooltip: l10n.toggleSidebar, onPressed: widget.onToggleSidebar),
            const SizedBox(width: 4),
            ListenableBuilder(
              listenable: widget.history,
              builder: (context, _) => Row(
                children: [
                  MamButton.icon(
                    icon: LucideIcons.chevronLeft,
                    tooltip: l10n.back,
                    onPressed: widget.history.canGoBack ? widget.onBack : null,
                  ),
                  MamButton.icon(
                    icon: LucideIcons.chevronRight,
                    tooltip: l10n.forward,
                    onPressed: widget.history.canGoForward ? widget.onForward : null,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Align(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape): () {
                        _text.clear();
                        _typed('');
                        widget.search.unfocus();
                      },
                    },
                    // Fully in the cloud: the web's omnibox (it steps aside for the start
                    // page's large search box).
                    child: local
                        ? LibrarySearchField(
                            controller: _text,
                            focusNode: widget.search,
                            onChanged: _typed,
                            onSubmitted: _submit,
                            height: isDesktopPlatform ? 30 : 36,
                          )
                        : Visibility(
                            visible: !ref.watch(heroSearchShownProvider),
                            maintainState: true,
                            child: Omnibox(focusNode: widget.search, height: isDesktopPlatform ? 30 : 36),
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Gap.md),
            const _PlanChip(),
            const NotificationBell(),
            const SizedBox(width: 2),
            MamButton.icon(icon: LucideIcons.plus, tooltip: l10n.addMedia, onPressed: widget.onImport),
          ],
        ),
      ),
    );
  }
}

/// The plan, when it needs attention (a trial, an expiry soon, an expired plan), as the
/// web's plan chip; a click opens the cloud settings.
class _PlanChip extends ConsumerWidget {
  const _PlanChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final plan = ref.watch(cloudAccountProvider.select((a) => a.signedIn ? a.plan : null));
    if (plan == null) return const SizedBox.shrink();
    final days = plan.expiresAt?.difference(DateTime.now()).inDays;
    final expired = !plan.active || (days != null && days < 0);
    final soon = days != null && days <= 14;
    if (!expired && !plan.trial && !soon) return const SizedBox.shrink();
    final color = expired ? c.danger : (days != null && days <= 3 ? c.warn : c.fgMuted);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(MamRadius.capsule),
        onTap: () => context.go('/settings'),
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MamRadius.capsule),
            border: Border.all(color: c.lineStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(expired ? Icons.error_outline_rounded : Icons.hourglass_bottom_rounded, size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                expired ? l10n.planExpired : l10n.planTrialLeft(days?.clamp(0, 9999) ?? 0),
                style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.planUpgrade,
                style: TextStyle(fontSize: 11, color: c.accent, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------- status strip

class _StatusStrip extends ConsumerWidget {
  const _StatusStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isDesktopPlatform) return const SizedBox.shrink();
    final c = context.mam;
    final l10n = context.l10n;
    final total = ref.watch(libraryProvider.select((l) => l.total));
    final running = ref.watch(activityProvider.select((s) => s.records.where((r) => r.isRunning).length));
    final uploading = ref.watch(cloudUploadsProvider.select((s) => s.activeCount));
    final style = TextStyle(fontSize: 11, color: c.fgFaint);
    Widget cell(Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: c.line)),
      ),
      alignment: Alignment.center,
      child: child,
    );
    return Container(
      height: MamSize.statusStrip,
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: DefaultTextStyle.merge(
        style: style,
        child: Row(
          children: [
            // (Files on this device: only with its library shown.)
            if (ref.watch(localLibraryProvider)) cell(Text(l10n.statusItems(total))),
            if (running > 0)
              cell(
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: c.cued, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text(l10n.statusRunning(running)),
                  ],
                ),
              ),
            if (uploading > 0) cell(Text(l10n.statusUploading(uploading))),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------- menu bar

/// The macOS menu bar: the app menu, File, View, Go, Window and Help, with shortcuts.
class _MacMenus extends StatelessWidget {
  const _MacMenus({
    required this.destinations,
    required this.sidebarShown,
    required this.onImport,
    required this.onToggleSidebar,
    required this.onFind,
    required this.onBack,
    required this.onForward,
    required this.child,
  });

  final List<NavDestination> destinations;
  final bool sidebarShown;
  final VoidCallback onImport;
  final VoidCallback onToggleSidebar;
  final VoidCallback onFind;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final go = destinations.where((d) => d.section != NavSection.bottom).toList();
    return PlatformMenuBar(
      menus: [
        PlatformMenu(
          label: l10n.appTitle,
          menus: [
            if (PlatformProvidedMenuItem.hasMenu(PlatformProvidedMenuItemType.about))
              const PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.about),
            PlatformMenuItemGroup(
              members: [
                PlatformMenuItem(
                  label: l10n.menuSettings,
                  shortcut: const SingleActivator(LogicalKeyboardKey.comma, meta: true),
                  onSelected: () => context.go('/settings'),
                ),
              ],
            ),
            const PlatformMenuItemGroup(
              members: [PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.servicesSubmenu)],
            ),
            const PlatformMenuItemGroup(
              members: [
                PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hide),
                PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hideOtherApplications),
                PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.showAllApplications),
              ],
            ),
            const PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.quit),
          ],
        ),
        PlatformMenu(
          label: l10n.menuFile,
          menus: [
            PlatformMenuItem(
              label: l10n.menuImport,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyO, meta: true),
              onSelected: onImport,
            ),
          ],
        ),
        PlatformMenu(
          label: l10n.menuView,
          menus: [
            PlatformMenuItem(
              label: sidebarShown ? l10n.menuHideSidebar : l10n.menuShowSidebar,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyS, control: true, meta: true),
              onSelected: onToggleSidebar,
            ),
            PlatformMenuItem(
              label: l10n.menuFind,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyF, meta: true),
              onSelected: onFind,
            ),
            const PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.toggleFullScreen),
          ],
        ),
        PlatformMenu(
          label: l10n.menuGo,
          menus: [
            PlatformMenuItemGroup(
              members: [
                PlatformMenuItem(
                  label: l10n.back,
                  shortcut: const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true),
                  onSelected: onBack,
                ),
                PlatformMenuItem(
                  label: l10n.forward,
                  shortcut: const SingleActivator(LogicalKeyboardKey.bracketRight, meta: true),
                  onSelected: onForward,
                ),
              ],
            ),
            PlatformMenuItemGroup(
              members: [
                for (final (i, d) in go.indexed)
                  PlatformMenuItem(
                    label: d.label,
                    shortcut: i < 9
                        ? SingleActivator(
                            LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
                            meta: true,
                            alt: true,
                          )
                        : null,
                    onSelected: () => context.go(d.route),
                  ),
              ],
            ),
          ],
        ),
        PlatformMenu(
          label: l10n.menuWindow,
          menus: const [
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.minimizeWindow),
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.zoomWindow),
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.arrangeWindowsInFront),
          ],
        ),
      ],
      child: child,
    );
  }
}
