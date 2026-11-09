import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../features/account/account_menu.dart';
import '../../features/account/plan.dart' show PlanChip;
import '../../features/activity/notifications.dart';
import '../ui/ui.dart';
import 'command_palette.dart';
import 'navigation.dart';
import 'shell_search.dart';
import 'shell_commands.dart';
import 'status_strip.dart';
import 'upload_button.dart';

/// The window of a Mac (and of an iPad, and of Windows and Linux), the web's app frame made
/// native: a source-list sidebar with the web's places, a unified toolbar with the web's
/// top bar (search, Upload, plan, notifications, theme, account), the page, and the status
/// strip. On macOS the sidebar runs under the traffic lights, the toolbar moves the window
/// and the menu bar holds the commands.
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

/// Lets pages know the window's toolbar already holds the search field and the Upload
/// button (so they need not show their own).
class ShellChrome extends InheritedWidget {
  const ShellChrome({super.key, required this.toolbar, required super.child});

  final bool toolbar;

  static bool hasToolbar(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellChrome>()?.toolbar ?? false;

  @override
  bool updateShouldNotify(ShellChrome oldWidget) => toolbar != oldWidget.toolbar;
}

class _NotTypingIntent extends Intent {
  const _NotTypingIntent(this.id);
  final String id;
}

class DesktopShellState extends ConsumerState<DesktopShell> {
  static const _window = MethodChannel('easymam/platform');
  static const sidebarWidth = 220.0;

  /// Space for the traffic lights on macOS (the window has a full-size content view).
  static double get trafficLights => defaultTargetPlatform == TargetPlatform.macOS ? 78 : 0;

  bool? _sidebar; // null: automatic (shown when the window is wide enough)
  final _search = FocusNode(debugLabel: 'toolbar search');
  final _bell = GlobalKey(debugLabel: 'bell');
  final _toolbar = GlobalKey<_ToolbarState>();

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

  void openNotifications() {
    final bell = _bell.currentContext;
    if (bell != null) unawaited(showNotifications(bell));
  }

  void openPalette() => openCommandPalette(
    context,
    ref,
    destinations: _destinations(),
    focusSearch: focusSearch,
    openNotifications: openNotifications,
    runSearch: (q) => _toolbar.currentState?.submit(q),
  );

  void upload() {
    if (ref.read(localLibraryProvider)) {
      widget.onImport();
    } else {
      unawaited(uploadFiles(context, into: ref.read(uploadScopeProvider)));
    }
  }

  static void _windowCall(String method) {
    if (defaultTargetPlatform != TargetPlatform.macOS) return;
    unawaited(_window.invokeMethod<void>(method).catchError((Object _) {}));
  }

  List<NavDestination> _destinations() => appDestinations(
    context,
    developer: ref.read(developerModeProvider),
    manager: ref.read(projectManagerProvider),
    local: ref.read(localLibraryProvider),
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final destinations = appDestinations(
      context,
      developer: ref.watch(developerModeProvider),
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
          key: _toolbar,
          leadingInset: showSidebar ? 0 : trafficLights,
          history: widget.history,
          search: _search,
          bell: _bell,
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
        if (isDesktopPlatform) const StatusStrip(),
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

    final main = destinations.where((d) => d.section != NavSection.bottom).toList();
    shell = Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.slash): _NotTypingIntent('search'),
        CharacterActivator('?'): _NotTypingIntent('shortcuts'),
      },
      child: Actions(actions: {_NotTypingIntent: _ShellKeyAction(this)}, child: shell),
    );
    shell = CallbackShortcuts(
      bindings: {
        primaryShortcut(LogicalKeyboardKey.keyF): focusSearch,
        primaryShortcut(LogicalKeyboardKey.keyK): openPalette,
        primaryShortcut(LogicalKeyboardKey.keyU): upload,
        const SingleActivator(LogicalKeyboardKey.f1): () => unawaited(showKeyboardShortcuts(context)),
        const SingleActivator(LogicalKeyboardKey.keyS, control: true, meta: true): toggleSidebar,
        primaryShortcut(LogicalKeyboardKey.bracketLeft): back,
        primaryShortcut(LogicalKeyboardKey.bracketRight): forward,
        primaryShortcut(LogicalKeyboardKey.comma): () => context.go('/settings'),
        for (final (i, d) in main.indexed)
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
        onUpload: upload,
        onUploadFolder: () => unawaited(uploadFolder(context, into: ref.read(uploadScopeProvider))),
        onToggleSidebar: toggleSidebar,
        onFind: focusSearch,
        onPalette: openPalette,
        onNotifications: openNotifications,
        onShortcuts: () => unawaited(showKeyboardShortcuts(context)),
        onBack: back,
        onForward: forward,
        child: shell,
      );
    }
    return shell;
  }
}

/// / focuses the search field and ? opens the keyboard shortcuts, unless a text field has
/// the keyboard (the web's global keys).
class _ShellKeyAction extends Action<_NotTypingIntent> {
  _ShellKeyAction(this.shell);
  final DesktopShellState shell;

  @override
  bool isEnabled(_NotTypingIntent intent) => primaryFocus?.context?.widget is! EditableText;

  @override
  bool consumesKey(_NotTypingIntent intent) => isEnabled(intent);

  @override
  Object? invoke(_NotTypingIntent intent) {
    if (intent.id == 'search') {
      shell.focusSearch();
    } else {
      unawaited(showKeyboardShortcuts(shell.context));
    }
    return null;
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
    final main = destinations.where((d) => d.section != NavSection.bottom).toList();
    Widget row(NavDestination d) => _SidebarRow(
      destination: d,
      selected: d.route == selected?.route,
      badge: badges[d.route],
      shortcut: switch (main.indexOf(d)) {
        final i when i >= 0 && i < 9 => goToShortcut(i),
        _ => null,
      },
    );
    final local = destinations.where((d) => d.section == NavSection.local).toList();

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
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              children: [
                ...destinations.where((d) => d.section == NavSection.main).map(row),
                if (local.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 14, 8, 4),
                    child: Text(l10n.navSectionLocal, style: MamType.label(context)),
                  ),
                  ...local.map(row),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Column(children: destinations.where((d) => d.section == NavSection.bottom).map(row).toList()),
          ),
        ],
      ),
    );
  }
}

/// The logo in the sidebar's head where no traffic lights take the place (the web rail's
/// head: the logo in the toolbar's height, over a hairline).
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Container(
    height: MamSize.toolbar,
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.mam.hairline)),
    ),
    child: Row(
      children: [
        const SizedBox(width: 16),
        Semantics(
          label: context.l10n.homeLabel,
          button: true,
          child: GestureDetector(
            onTap: () => context.go('/search'),
            child: Image.asset('assets/brand/logo.png', width: 28, height: 28, filterQuality: FilterQuality.medium),
          ),
        ),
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

/// One place in the sidebar, coloured as the web's rail: faint until hovered, the current
/// one in the text colour on a soft grey with its icon in the accent colour; uploads (and
/// tasks) as a count in a capsule.
class _SidebarRow extends StatefulWidget {
  const _SidebarRow({required this.destination, required this.selected, this.badge, this.shortcut});

  final NavDestination destination;
  final bool selected;
  final NavBadge? badge;
  final String? shortcut;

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
    final on = widget.selected;
    final fg = on || _hover ? c.fg : c.fgFaint;
    final row = Semantics(
      button: true,
      selected: on,
      label: d.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.go(d.route),
          child: Container(
            height: desktop ? 28 : 44,
            margin: const EdgeInsets.only(bottom: 2),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: on
                  ? c.fg.withValues(alpha: 0.11)
                  : _hover
                  ? c.surface4
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.navIcon),
            ),
            child: Row(
              children: [
                Icon(d.icon, size: desktop ? 16 : 20, color: on ? c.accent : fg),
                SizedBox(width: desktop ? 8 : 12),
                Expanded(
                  child: Text(
                    d.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.base, fontWeight: FontWeight.w500, color: fg),
                  ),
                ),
                if (badge != null && badge.visible)
                  Container(
                    height: 16,
                    constraints: const BoxConstraints(minWidth: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: badge.alert ? c.danger : c.accent,
                      borderRadius: BorderRadius.circular(MamRadius.capsule),
                    ),
                    child: badge.count > 0
                        ? Text(
                            '${badge.count}',
                            style: MamType.mono(
                              size: 10,
                              color: Colors.white,
                              weight: FontWeight.w600,
                            ).copyWith(height: 1),
                          )
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    final shortcut = widget.shortcut;
    if (!desktop) return row;
    return Tooltip(
      message: shortcut == null ? d.label : '${d.label} · $shortcut',
      waitDuration: const Duration(milliseconds: 700),
      child: row,
    );
  }
}

// ---------------------------------------------------------------------------------------- toolbar

/// The unified toolbar: the sidebar switch and back/forward (macOS), then the web's top bar:
/// the search field in the middle, Upload, the plan chip, notifications, the theme switch
/// and the account.
class _Toolbar extends ConsumerStatefulWidget {
  const _Toolbar({
    super.key,
    required this.leadingInset,
    required this.history,
    required this.search,
    required this.bell,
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
  final GlobalKey bell;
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
  final _field = GlobalKey<ShellSearchState>();

  /// Searches [q] (a saved search from the palette).
  void submit(String q) => _field.currentState?.submit(q);

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final local = ref.watch(localLibraryProvider);
    // Dragging or double-clicking the empty toolbar moves or zooms the window; the buttons
    // sit above that (not inside it), so their clicks are not held back for a double-click.
    return Container(
      height: MamSize.toolbar,
      decoration: BoxDecoration(
        color: c.toolbar,
        border: Border(bottom: BorderSide(color: c.hairline)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => widget.onDrag(),
              onDoubleTap: widget.onZoom,
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: widget.leadingInset + 8, right: 16),
            child: Row(
              children: [
                MamButton.icon(
                  icon: LucideIcons.panelLeft,
                  tooltip: l10n.toggleSidebar,
                  onPressed: widget.onToggleSidebar,
                ),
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
                      child: ShellSearch(key: _field, focusNode: widget.search),
                    ),
                  ),
                ),
                const SizedBox(width: Gap.md),
                if (local)
                  MamButton.icon(icon: LucideIcons.plus, tooltip: l10n.addMedia, onPressed: widget.onImport)
                else
                  const UploadButton(),
                const SizedBox(width: 4),
                const PlanChip(),
                const SizedBox(width: 4),
                NotificationBell(key: widget.bell),
                const SizedBox(width: 4),
                const ThemeToggle(),
                const SizedBox(width: 4),
                const AccountButton(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------- menu bar

/// The macOS menu bar: the app menu, File, View, Go, Window and Help, with shortcuts (the
/// web's commands, where a Mac keeps them).
class _MacMenus extends StatelessWidget {
  const _MacMenus({
    required this.destinations,
    required this.sidebarShown,
    required this.onImport,
    required this.onUpload,
    required this.onUploadFolder,
    required this.onToggleSidebar,
    required this.onFind,
    required this.onPalette,
    required this.onNotifications,
    required this.onShortcuts,
    required this.onBack,
    required this.onForward,
    required this.child,
  });

  final List<NavDestination> destinations;
  final bool sidebarShown;
  final VoidCallback onImport;
  final VoidCallback onUpload;
  final VoidCallback onUploadFolder;
  final VoidCallback onToggleSidebar;
  final VoidCallback onFind;
  final VoidCallback onPalette;
  final VoidCallback onNotifications;
  final VoidCallback onShortcuts;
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
            PlatformMenuItemGroup(
              members: [
                PlatformMenuItem(
                  label: l10n.menuUploadFiles,
                  shortcut: const SingleActivator(LogicalKeyboardKey.keyU, meta: true),
                  onSelected: onUpload,
                ),
                PlatformMenuItem(label: l10n.menuUploadFolder, onSelected: onUploadFolder),
              ],
            ),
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
            PlatformMenuItemGroup(
              members: [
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
                PlatformMenuItem(
                  label: l10n.menuCommandPalette,
                  shortcut: const SingleActivator(LogicalKeyboardKey.keyK, meta: true),
                  onSelected: onPalette,
                ),
                PlatformMenuItem(label: l10n.menuNotifications, onSelected: onNotifications),
              ],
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
            PlatformMenuItemGroup(
              members: [
                for (final d in destinations.where((d) => d.section == NavSection.bottom))
                  PlatformMenuItem(label: d.label, onSelected: () => context.go(d.route)),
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
        PlatformMenu(
          label: l10n.menuHelp,
          menus: [
            PlatformMenuItem(
              label: l10n.keyboardShortcuts,
              shortcut: const SingleActivator(LogicalKeyboardKey.f1),
              onSelected: onShortcuts,
            ),
          ],
        ),
      ],
      child: child,
    );
  }
}
