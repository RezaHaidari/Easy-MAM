import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../data/cloud/cloud_client.dart';
import '../../domain/entities/video_item.dart';
import '../library/library_controller.dart';
import '../library/media_files.dart';
import '../library/media_import.dart';

import 'dart:io';

import 'cloud_account.dart';
import 'cloud_uploads.dart';
import 'upload_dialog.dart';
import '../../app/theme.dart' show isDesktopPlatform;
import 'widgets/cloud_widgets.dart';

/// Sends library [items] to the cloud: into the default folder, or ([choose]) one the
/// person picks. Asks to sign in first when needed.
Future<void> uploadItemsToCloud(
  BuildContext context,
  WidgetRef ref,
  List<VideoItem> items, {
  bool choose = false,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  // The menu that asked may be gone when a toast's button is pressed.
  final router = GoRouter.of(context);
  if (items.isEmpty) return;
  if (!ref.read(cloudAccountProvider).signedIn) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.cloudSignInToUpload),
        persist: false,
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: l10n.cloudSignIn, onPressed: () => router.go('/cloud')),
      ),
    );
    return;
  }
  try {
    final uploads = ref.read(cloudUploadsProvider.notifier);
    final destination = choose ? await pickCloudFolder(context, ref) : await uploads.defaultDestination();
    if (destination == null) return;
    await uploads.uploadItems(items, binId: destination.$1, binName: destination.$2);
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.cloudUploadStarted(items.length, destination.$2)),
        persist: false,
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: l10n.cloudShowUploads, onPressed: () => unawaited(router.push('/cloud/uploads'))),
      ),
    );
  } on CloudException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// Opens [item]'s cloud copy (when it has one on the server signed in to).
void showItemInCloud(BuildContext context, WidgetRef ref, VideoItem item) {
  final link = ref.read(libraryProvider).store.cloudLink(item.id);
  if (link != null) unawaited(context.push('/cloud/asset/${link.asset}'));
}

/// Whether [item] has a copy on the cloud server signed in to.
bool isInCloud(WidgetRef ref, VideoItem item) {
  final link = ref.read(libraryProvider).store.cloudLink(item.id);
  return link != null && link.server == ref.read(cloudClientProvider).server;
}

/// Opens [item] in the app the system uses for its kind of file.
Future<void> openWithDefaultApp(WidgetRef ref, VideoItem item) async {
  final path = await ref.read(mediaFilesProvider).local(item);
  if (path != null) await ref.read(platformServicesProvider).openFile(path);
}

Future<void> copyText(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.of(context);
  final copied = context.l10n.copied;
  await Clipboard.setData(ClipboardData(text: text));
  messenger.showSnackBar(SnackBar(content: Text(copied), duration: const Duration(seconds: 1)));
}

/// Files and folders chosen or dropped, sent to the cloud: into [into], else a folder the
/// person picks (the default upload folder first). Folders send the photos and videos in
/// them; Photos items (phones) go through the library, as an upload from there does. The
/// way in when the app works fully in the cloud.
Future<void> uploadPickToCloud(BuildContext context, ProviderContainer c, MediaPick pick, {(int, String)? into}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  if (pick.isEmpty) return;
  if (!c.read(cloudAccountProvider).signedIn) {
    router.go('/cloud');
    messenger.showSnackBar(SnackBar(content: Text(l10n.cloudSignInToUpload)));
    return;
  }
  // Files and folders from disk: the upload dialog, as on the web (Photos items go below).
  if (pick.assets.isEmpty && isDesktopPlatform) {
    await showUploadDialog(context, paths: pick.paths, folder: into);
    return;
  }
  final destination = into ?? await chooseCloudFolder(context);
  if (destination == null) return;
  final uploads = c.read(cloudUploadsProvider.notifier);
  final paths = <String>[];
  for (final path in pick.paths) {
    if (FileSystemEntity.isDirectorySync(path)) {
      paths.addAll(await LibraryController.mediaInFolder(path));
    } else {
      paths.add(path);
    }
  }
  try {
    await uploads.uploadFiles(paths, binId: destination.$1, binName: destination.$2);
    if (pick.assets.isNotEmpty) {
      final library = c.read(libraryProvider.notifier);
      await library.addAssets(pick.assets);
      final store = c.read(libraryProvider).store;
      final items = [for (final a in pick.assets) ?store.byPath('${VideoItem.photosScheme}${a.id}')];
      await uploads.uploadItems(items, binId: destination.$1, binName: destination.$2);
    }
  } on CloudException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return;
  }
  final count = paths.length + pick.assets.length;
  if (count == 0) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(l10n.cloudUploadStarted(count, destination.$2)),
      persist: false,
      duration: const Duration(seconds: 6),
      action: SnackBarAction(label: l10n.cloudShowUploads, onPressed: () => unawaited(router.push('/cloud/uploads'))),
    ),
  );
}
