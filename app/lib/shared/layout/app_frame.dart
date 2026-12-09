import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../features/activity/notifications.dart';
import '../../features/account/connect_ai.dart';
import '../../features/cloud/cloud_capabilities.dart';
import '../ui/ui.dart';
import 'breakpoints.dart';
import 'bottom_tabs.dart';
import 'command_palette.dart';
import 'compact_panel.dart';
import 'nav_rail.dart';
import 'navigation.dart';
import 'shell_search.dart';
import 'shell_commands.dart';
import 'status_strip.dart';
import 'top_bar.dart';
import 'upload_button.dart';

/// The web's app frame (`components/shell/app-frame.tsx`), by window width as on the web: the
/// nav rail, the top bar, the page and the status strip from 768 px up; on phones the top bar,
/// the page and the bottom tab bar. On macOS a 28 pt strip above it holds the window buttons
/// (and moves the window), and the menu bar holds the commands.
class AppFrame extends ConsumerStatefulWidget {
  const AppFrame({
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
  ConsumerState<AppFrame> createState() => AppFrameState();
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

class AppFrameState extends ConsumerState<AppFrame> {
  static const _window = MethodChannel('easymam/platform');
  /// The strip above the frame that holds the macOS window buttons (the window has a full-size
  /// content view with a transparent title bar).
  static double get titleStrip => defaultTargetPlatform == TargetPlatform.macOS ? 28 : 0;

  final _search = FocusNode(debugLabel: 'top bar search');
  final _bell = GlobalKey(debugLabel: 'bell');
  final _field = GlobalKey<ShellSearchState>();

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
    runSearch: (q) => _field.currentState?.submit(q),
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

  List<NavDestination> _destinations() => watchDestinations(context, ref, widget.location);

  List<MamMenuEntry> _panelActions() => [
    MamMenuItem(label: context.l10n.menuCommandPalette, icon: LucideIcons.command, onSelect: openPalette),
    MamMenuItem(
      label: context.l10n.uploadFolder,
      icon: LucideIcons.folderUp,
      onSelect: () => unawaited(uploadFolder(context, into: ref.read(uploadScopeProvider))),
    ),
    if (ref.watch(localLibraryProvider))
      MamMenuItem(label: context.l10n.menuImport, icon: LucideIcons.filePlus, onSelect: widget.onImport),
    if (ref.watch(apiTokensAvailableProvider))
      MamMenuItem(
        label: context.l10n.connectAi,
        icon: LucideIcons.bot,
        onSelect: () => openConnectAi(context),
      ),
    MamMenuItem(
      label: Theme.of(context).brightness == Brightness.dark
          ? context.l10n.themeLightTip
          : context.l10n.themeDarkTip,
      icon: LucideIcons.sun,
      onSelect: () => toggleTheme(context, ref),
    ),
    MamMenuItem(
      label: context.l10n.panelQuit,
      icon: LucideIcons.power,
      onSelect: () => CompactPanelHost.channel.invokeMethod<void>('quit'),
    ),
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final destinations = watchDestinations(context, ref, widget.location);
    final phone = context.breakpoint == Breakpoint.phone;
    final insets = MediaQuery.paddingOf(context);
    final strip = titleStrip;

    final top = TopBar(
      location: widget.location,
      search: _search,
      bell: _bell,
      searchKey: _field,
      onDrag: () => _windowCall('startWindowDrag'),
      onZoom: () => _windowCall('zoomWindow'),
    );
    // The bars take the system's insets (status bar, home indicator); the page gets none. The
    // frame's Scaffold already gives way to the keyboard, so the page's own Scaffold must not
    // shrink for it a second time (a page that needs to know reads the view's insets).
    final page = MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: Builder(
        builder: (context) => MediaQuery.removePadding(
          context: context,
          removeTop: true,
          removeBottom: phone,
          child: ColoredBox(
            color: c.surface0,
            child: ShellChrome(toolbar: true, child: widget.child),
          ),
        ),
      ),
    );
    // Typing on a phone: the keyboard takes the tab bar's place, as on iOS.
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;

    final panel = CompactPanelHost.active(context);
    Widget shell;
    if (phone) {
      shell = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: c.toolbar,
            child: Padding(padding: EdgeInsets.only(top: insets.top), child: top),
          ),
          Expanded(child: page),
          if (!panel && !keyboardUp) BottomTabs(location: widget.location),
        ],
      );
    } else {
      shell = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NavRail(location: widget.location, topInset: strip + insets.top),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: c.toolbar,
                  child: Padding(padding: EdgeInsets.only(top: strip + insets.top), child: top),
                ),
                Expanded(child: page),
                Padding(padding: EdgeInsets.only(bottom: insets.bottom), child: const StatusStrip()),
              ],
            ),
          ),
        ],
      );
      if (strip > 0) {
        // The window buttons sit in this strip; dragging it moves the window, a double-click
        // zooms it.
        shell = Stack(
          children: [
            shell,
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: strip,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) => _windowCall('startWindowDrag'),
                onDoubleTap: () => _windowCall('zoomWindow'),
              ),
            ),
          ],
        );
      }
    }
    shell = Scaffold(
      backgroundColor: c.surface0,
      body: shell,
      bottomNavigationBar: phone && panel ? BottomTabs(location: widget.location, actions: _panelActions()) : null,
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
                context.go(d.href),
      },
      child: shell,
    );
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      shell = _MacMenus(
        destinations: destinations,
        onImport: widget.onImport,
        onUpload: upload,
        onUploadFolder: () => unawaited(uploadFolder(context, into: ref.read(uploadScopeProvider))),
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
  final AppFrameState shell;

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

// ---------------------------------------------------------------------------------------- menu bar

/// The macOS menu bar: the app menu, File, View, Go, Window and Help, with shortcuts (the
/// web's commands, where a Mac keeps them).
class _MacMenus extends StatelessWidget {
  const _MacMenus({
    required this.destinations,
    required this.onImport,
    required this.onUpload,
    required this.onUploadFolder,
    required this.onFind,
    required this.onPalette,
    required this.onNotifications,
    required this.onShortcuts,
    required this.onBack,
    required this.onForward,
    required this.child,
  });

  final List<NavDestination> destinations;
  final VoidCallback onImport;
  final VoidCallback onUpload;
  final VoidCallback onUploadFolder;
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
                    onSelected: () => context.go(d.href),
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
