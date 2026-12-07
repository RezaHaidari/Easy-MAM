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
import '../../features/cloud/upload_drop.dart';
import '../../features/library/widgets/drop_zone.dart';
import '../../app/providers.dart';
import '../layout/app_frame.dart';
import '../layout/compact_panel.dart';
import '../layout/navigation.dart';

/// Navigation + content: the web's app frame ([AppFrame]: nav rail or bottom tabs by window
/// width), files dropped or opened anywhere, and the upload tray over every page. A phone held
/// sideways on a video or image page gives all of the screen to it.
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
      widget.location.startsWith('/local/video/') ||
      widget.location.startsWith('/local/image/') ||
      widget.location == '/asset';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visit();
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visit();
  }

  void _visit() {
    final uri = GoRouterState.of(context).uri;
    _history.visit(uri.toString());
    // The Library item of the rail opens where the Library was left.
    if (uri.path == '/library') {
      final place = uri.toString();
      Future.microtask(() {
        if (mounted) ref.read(libraryPlaceProvider.notifier).visit(place);
      });
    }
  }

  @override
  void dispose() {
    _history.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = _ImportDropTarget(child: widget.child);
    // A phone on its side showing a video or image: all of the screen for it (the page
    // keeps its own controls clear of the notch).
    final screen = MediaQuery.sizeOf(context);
    final Widget shell;
    if (_isDetail && screen.shortestSide < 600 && screen.width > screen.height) {
      shell = Scaffold(body: child);
    } else {
      shell = AppFrame(
        location: widget.location,
        history: _history,
        onImport: () => unawaited(_ImportDropTarget.pickAndImport(context)),
        child: child,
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
          if (!CompactPanelHost.active(context)) UploadTray(location: widget.location),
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
    context.go('/local');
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
    // Fully in the cloud: the web's drop overlay and upload dialog.
    if (!ref.watch(settingsProvider.select((s) => s.localLibrary))) {
      return UploadDropTarget(nativeDragging: platform.isMobile ? platform.dragging : null, child: widget.child);
    }
    return VideoDropTarget(
      hint: context.l10n.dropHint,
      nativeDragging: platform.isMobile ? platform.dragging : null,
      onFiles: (paths) => unawaited(_ImportDropTarget._import(context, MediaPick(paths: paths))),
      child: widget.child,
    );
  }
}
