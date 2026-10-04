import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/providers.dart';
import '../../../domain/entities/library_source.dart';
import '../../../shared/widgets/section_card.dart';
import '../../library/library_controller.dart';
import '../../library/sources_controller.dart';

/// Settings -> Library sources: the Photos library (iOS) or the whole Mac, and watched
/// folders. All off by default.
class SourceSettings extends ConsumerWidget {
  const SourceSettings({super.key});

  static Future<bool> confirmStop(BuildContext context, WidgetRef ref, LibrarySource source, String name) async {
    final l10n = context.l10n;
    final count = ref.read(libraryProvider).store.countWhere('source = ?', [source.id]);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.sourceStopTitle(name)),
        content: Text(l10n.sourceStopBody(count)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.sourceRemove)),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(sourcesProvider);
    final ctrl = ref.read(sourcesProvider.notifier);
    final mobile = ref.watch(platformServicesProvider).isMobile;

    Future<void> stop(LibrarySource source, String name) async {
      if (await confirmStop(context, ref, source, name)) await ctrl.remove(source.id);
    }

    Future<void> setPhotos(bool on) async {
      final photos = state.photos;
      if (!on) {
        if (photos != null) await stop(photos, l10n.sourcePhotosName);
        return;
      }
      final result = await ctrl.watchPhotos();
      if (result == PhotosWatchResult.denied && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.sourcePhotosDenied)));
      }
    }

    Future<void> setEverything(bool on) async {
      final everything = state.everything;
      if (on) return ctrl.watchEverything();
      if (everything != null) await stop(everything, l10n.sourceEverythingName);
    }

    return SectionCard(
      title: l10n.sectionSources,
      description: l10n.sectionSourcesDescription,
      children: [
        if (mobile)
          SettingRow(
            title: l10n.sourcePhotos,
            description: l10n.sourcePhotosDescription,
            keywords: const ['photos', 'camera', 'library', 'watch', 'sync'],
            control: Switch(value: state.photos != null, onChanged: (v) => unawaited(setPhotos(v))),
          )
        else if (Platform.isMacOS)
          SettingRow(
            title: l10n.sourceEverything,
            description: l10n.sourceEverythingDescription,
            keywords: const ['mac', 'all', 'watch', 'sync'],
            control: Switch(value: state.everything != null, onChanged: (v) => unawaited(setEverything(v))),
          ),
        SettingRow(
          title: l10n.sourceFolders,
          description: state.scanning ? l10n.sourceScanning : l10n.sourceFoldersDescription,
          keywords: const ['folder', 'watch', 'sync', 'auto'],
          control: OutlinedButton.icon(
            onPressed: () => unawaited(ctrl.addFolder()),
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: Text(l10n.sourceAddFolder),
          ),
        ),
        for (final folder in state.folders)
          SettingRow(
            title: folder.name,
            description: folder.path,
            keywords: const ['folder', 'watch', 'cloud', 'upload'],
            control: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Off unless turned on: new files here also go to the cloud, in a folder of
                // the same name inside the default upload folder.
                Tooltip(
                  message: l10n.sourceAutoUploadHint,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        folder.autoUpload ? Icons.cloud_sync_rounded : Icons.cloud_off_outlined,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(l10n.sourceAutoUpload, style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(width: 4),
                      Switch(value: folder.autoUpload, onChanged: (v) => unawaited(ctrl.setAutoUpload(folder.id, v))),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.sourceRemove,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => unawaited(stop(folder, folder.name)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
