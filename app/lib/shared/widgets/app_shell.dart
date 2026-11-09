import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../features/cloud/cloud_actions.dart';
import '../../features/cloud/upload_progress.dart';
import '../../features/library/library_controller.dart';
import '../../features/settings/settings_controller.dart';
import '../../features/library/media_import.dart';
import '../../features/library/widgets/drop_zone.dart';
import '../../app/providers.dart';
import '../layout/breakpoints.dart';
import '../layout/desktop_shell.dart';
import '../layout/navigation.dart';
import '../layout/phone_shell.dart';

/// Navigation + content. iPhones get the iOS tab bar (hidden on the full-screen video and
/// image pages); Macs, iPads and other desktops a sidebar, a toolbar with the search field
/// and (macOS) the menu bar. Video and image pages keep "Library" highlighted.
/// Models only appear in developer mode.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _history = NavHistory();

  bool get _isDetail =>
      widget.location.startsWith('/video/') ||
      widget.location.startsWith('/image/') ||
      widget.location.startsWith('/cloud/asset/');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _history.visit(GoRouterState.of(context).uri.toString());
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _history.visit(GoRouterState.of(context).uri.toString());
  }

  @override
  void dispose() {
    _history.dispose();
    super.dispose();
  }

  /// Phones (touch screens under 600 pt on their short side) get tabs; everything else the
  /// sidebar window.
  static bool usesTabs(BuildContext context) =>
      isTouchPlatform(context) && MediaQuery.sizeOf(context).shortestSide < 600;

  @override
  Widget build(BuildContext context) {
    final child = _ImportDropTarget(child: widget.child);
    // A phone on its side showing a video or image: all of the screen for it (the page
    // keeps its own controls clear of the notch).
    final screen = MediaQuery.sizeOf(context);
    final Widget shell;
    if (_isDetail && screen.shortestSide < 600 && screen.width > screen.height) {
      shell = Scaffold(body: child);
    } else if (usesTabs(context)) {
      shell = PhoneShell(location: widget.location, showTabs: !_isDetail, child: child);
    } else {
      shell = DesktopShell(
        location: widget.location,
        history: _history,
        onImport: () => unawaited(_ImportDropTarget.pickAndImport(context)),
        // Clear of the iPad's status bar and home indicator.
        child: isTouchPlatform(context) ? SafeArea(top: false, child: child) : child,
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
      // Upload progress at the bottom right, over every page (the web's upload tray).
      child: Stack(
        children: [
          shell,
          UploadTray(location: widget.location),
        ],
      ),
    );
  }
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
    final container = ProviderScope.containerOf(context);
    // Fully in the cloud (the default): what comes in goes up to the cloud.
    if (!container.read(settingsProvider).localLibrary) {
      await uploadPickToCloud(context, container, pick);
      return;
    }
    context.go('/');
    await importMedia(context, container.read(libraryProvider.notifier), pick);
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
