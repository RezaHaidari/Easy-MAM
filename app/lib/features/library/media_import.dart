import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../platform/platform_services.dart';
import 'library_controller.dart';

PlatformServices _platform(BuildContext context) => ProviderScope.containerOf(context).read(platformServicesProvider);

/// One way in for everything. Desktop: a panel where videos, images and folders can be
/// chosen together (macOS; elsewhere videos and images, folders can be dropped).
/// Phones and tablets: Photos or the Files app (files and folders); the choices are
/// copied into the app, with a notice while that takes time.
Future<List<String>> pickMedia(BuildContext context) async {
  final l10n = context.l10n;
  final platform = _platform(context);
  if (!platform.isMobile) {
    return platform.pickMedia(
      extensions: [...videoExtensions, ...imageExtensions],
      title: l10n.importPanelMessage,
      button: l10n.importPanelButton,
    );
  }
  final source = await showModalBottomSheet<_Source>(
    context: context,
    useRootNavigator: true, // over the navigation bar too
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(l10n.importFromPhotos),
            subtitle: Text(l10n.importFromPhotosHint),
            onTap: () => Navigator.pop(context, _Source.photos),
          ),
          ListTile(
            leading: const Icon(Icons.folder_open_outlined),
            title: Text(l10n.importFromFiles),
            subtitle: Text(l10n.importFromFilesHint),
            onTap: () => Navigator.pop(context, _Source.files),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return const [];
  return _withCopyNotice(
    context,
    platform,
    () => source == _Source.photos ? platform.pickPhotos() : platform.pickFiles(),
  );
}

enum _Source { photos, files }

/// Shows "Copying 3 of 40…" while the platform copies picked or dropped files into the app.
Future<List<String>> _withCopyNotice(
  BuildContext context,
  PlatformServices platform,
  Future<List<String>> Function() run,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final progress = ValueNotifier<(int, int)>((0, 0));
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? notice;
  final sub = platform.importProgress.listen((p) {
    progress.value = p;
    notice ??= messenger.showSnackBar(
      SnackBar(
        duration: const Duration(days: 1),
        content: ValueListenableBuilder<(int, int)>(
          valueListenable: progress,
          builder: (context, v, _) => Row(
            children: [
              Expanded(child: Text(l10n.copyingItems(v.$1, v.$2))),
              SizedBox(width: 120, child: LinearProgressIndicator(value: v.$2 == 0 ? null : v.$1 / v.$2)),
            ],
          ),
        ),
      ),
    );
  });
  try {
    return await run();
  } finally {
    await sub.cancel();
    notice?.close();
    progress.dispose();
  }
}

/// Imports files and folders (chosen, dropped or opened with the app) and reports
/// what happened. Everything found is analysed automatically.
Future<void> importMedia(BuildContext context, LibraryController library, List<String> paths) async {
  if (paths.isEmpty) return;
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  // Large imports: a notice that counts up while posters are made.
  final progress = ValueNotifier<(int, int)>((0, 0));
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? notice;
  void onProgress(int done, int total) {
    progress.value = (done, total);
    if (notice == null && total > 20) {
      notice = messenger.showSnackBar(
        SnackBar(
          duration: const Duration(days: 1),
          content: ValueListenableBuilder<(int, int)>(
            valueListenable: progress,
            builder: (context, v, _) => Row(
              children: [
                Expanded(child: Text(l10n.addingItems(v.$1, v.$2))),
                SizedBox(width: 120, child: LinearProgressIndicator(value: v.$2 == 0 ? null : v.$1 / v.$2)),
              ],
            ),
          ),
        ),
      );
    }
  }

  final outcome = await library.importPaths(paths, onProgress: onProgress);
  notice?.close();
  progress.dispose();
  if (!context.mounted) return;
  final String? message;
  if (outcome.found == 0) {
    message = outcome.folders > 0 ? l10n.folderHasNoMedia : l10n.someFilesSkipped(outcome.candidates);
  } else if (outcome.added == 0) {
    message = l10n.alreadyInLibrary(outcome.found);
  } else if (outcome.added < outcome.candidates) {
    message = l10n.importedSomeSkipped(outcome.added, outcome.candidates - outcome.added);
  } else if (outcome.added > 1 || outcome.folders > 0) {
    message = l10n.addedItems(outcome.added);
  } else {
    message = null;
  }
  if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
}

/// "Show in Finder" and its equivalents; "Share…" on phones and tablets.
String revealLabel(BuildContext context) {
  final l10n = context.l10n;
  if (_platform(context).isMobile) return l10n.shareItem;
  if (Platform.isMacOS) return l10n.showInFinder;
  if (Platform.isWindows) return l10n.showInExplorer;
  return l10n.showInFolder;
}

/// Shows [path] in the file manager, or offers it in the share sheet on phones and tablets.
Future<void> revealOrShare(BuildContext context, String path) {
  final platform = _platform(context);
  return platform.isMobile ? platform.share([path], origin: _originOf(context)) : platform.reveal(path);
}

Rect? _originOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}
