import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../platform/platform_services.dart';
import '../../domain/entities/video_item.dart';
import 'library_controller.dart';
import 'media_files.dart';

PlatformServices _platform(BuildContext context) => ProviderScope.containerOf(context).read(platformServicesProvider);

/// What was chosen: files and folders (used where they are), and Photos items.
class MediaPick {
  const MediaPick({this.paths = const [], this.assets = const []});
  final List<String> paths;
  final List<PhotoAsset> assets;
  bool get isEmpty => paths.isEmpty && assets.isEmpty;
}

/// One way in for everything. Desktop: a panel where videos, images and folders can be
/// chosen together (macOS; elsewhere videos and images, folders can be dropped).
/// Phones and tablets: Photos or the Files app (files and folders). Nothing is copied:
/// Photos items stay in the library and files where they are (only what iOS hands over
/// as a copy is kept, in Received, with a notice while that takes time).
Future<MediaPick> pickMedia(BuildContext context) async {
  final l10n = context.l10n;
  final platform = _platform(context);
  if (!platform.isMobile) {
    return MediaPick(
      paths: await platform.pickMedia(
        extensions: [...videoExtensions, ...imageExtensions],
        title: l10n.importPanelMessage,
        button: l10n.importPanelButton,
      ),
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
  if (source == null || !context.mounted) return const MediaPick();
  if (source == _Source.files) return MediaPick(paths: await platform.pickFiles());
  final picked = await _withCopyNotice(context, platform, platform.pickPhotos);
  return MediaPick(paths: picked.files, assets: picked.assets);
}

enum _Source { photos, files }

/// Shows "Copying 3 of 40…" while the platform copies picked or dropped files into the app.
Future<T> _withCopyNotice<T>(BuildContext context, PlatformServices platform, Future<T> Function() run) async {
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
Future<void> importMedia(BuildContext context, LibraryController library, MediaPick pick) async {
  if (pick.isEmpty) return;
  final messenger0 = ScaffoldMessenger.of(context);
  final l10n0 = context.l10n;
  if (pick.assets.isNotEmpty) {
    final added = await library.addAssets(pick.assets);
    if (pick.paths.isEmpty) {
      final skipped = pick.assets.length - added;
      final message = added == 0
          ? l10n0.alreadyInLibrary(pick.assets.length)
          : skipped > 0
          ? l10n0.importedSomeSkipped(added, skipped)
          : added > 1
          ? l10n0.addedItems(added)
          : null;
      if (message != null) messenger0.showSnackBar(SnackBar(content: Text(message)));
      return;
    }
  }
  if (!context.mounted) return;
  final paths = pick.paths;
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

/// Shows [item] in the file manager, or offers it in the share sheet on phones and tablets
/// (a Photos item is written out to share it).
Future<void> revealOrShare(BuildContext context, VideoItem item) async {
  final platform = _platform(context);
  if (!platform.isMobile) return platform.reveal(item.path);
  final origin = _originOf(context);
  final path = await ProviderScope.containerOf(context).read(mediaFilesProvider).local(item);
  if (path != null) await platform.share([path], origin: origin);
}

Rect? _originOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}
