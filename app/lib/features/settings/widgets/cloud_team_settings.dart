import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../domain/entities/app_settings.dart';
import '../../../shared/widgets/section_card.dart';
import '../../cloud/widgets/cloud_widgets.dart';
import '../../library/sources_controller.dart';
import '../settings_controller.dart';
import '../../../shared/ui/ui.dart';

/// Settings → Cloud → Uploads: where uploads go when no folder is chosen, and which watched
/// folders follow into the cloud by themselves.
class CloudUploadSettings extends ConsumerWidget {
  const CloudUploadSettings({super.key});

  Future<void> _change(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final settings = ref.read(settingsProvider.notifier);
    final choice = await showMenu<int>(
      context: context,
      position: _menuPosition(context),
      items: [
        NativeMenuItem(value: 0, icon: Icons.folder_open_outlined, label: l10n.cloudUploadFolderChoose),
        NativeMenuItem(value: 1, icon: Icons.drive_file_rename_outline, label: l10n.cloudUploadFolderName),
        NativeMenu.divider,
        NativeMenuItem(value: 2, icon: Icons.restart_alt_rounded, label: l10n.cloudUploadFolderReset),
      ],
    );
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 0:
        final picked = await pickCloudFolder(context, ref, title: l10n.cloudUploadFolderTitle);
        if (picked == null) return;
        await settings.update((s) => s.copyWith(cloudUploadFolder: picked.$2, cloudUploadFolderId: () => picked.$1));
      case 1:
        final name = await _askName(context, ref.read(settingsProvider).cloudUploadFolder);
        if (name == null || name.isEmpty) return;
        // Made (or found) at the top of the project when the first file goes up.
        await settings.update((s) => s.copyWith(cloudUploadFolder: name, cloudUploadFolderId: () => null));
      default:
        await settings.update(
          (s) => s.copyWith(cloudUploadFolder: AppSettings.defaultUploadFolder, cloudUploadFolderId: () => null),
        );
    }
  }

  static Future<String?> _askName(BuildContext context, String current) {
    final l10n = context.l10n;
    final text = TextEditingController(text: current);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.cloudUploadFolderName),
        content: TextField(
          controller: text,
          autofocus: true,
          decoration: InputDecoration(helperText: l10n.cloudUploadFolderNameHelp),
          onSubmitted: (v) => Navigator.pop(context, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, text.text.trim()), child: Text(l10n.save)),
        ],
      ),
    ).whenComplete(text.dispose);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final folder = ref.watch(settingsProvider.select((s) => s.cloudUploadFolder));
    final folders = ref.watch(sourcesProvider.select((s) => s.folders));
    final sources = ref.read(sourcesProvider.notifier);
    return SectionCard(
      title: l10n.cloudUploadsSection,
      description: l10n.cloudUploadsSectionDescription,
      children: [
        SettingRow(
          title: l10n.cloudUploadFolderTitle,
          description: folder,
          keywords: const ['upload', 'default', 'folder', 'destination', 'cloud'],
          control: Builder(
            builder: (context) =>
                TextButton(onPressed: () => unawaited(_change(context, ref)), child: Text(l10n.change)),
          ),
        ),
        if (folders.isEmpty)
          SettingRow(
            title: l10n.cloudAutoUpload,
            description: l10n.cloudAutoUploadNone,
            keywords: const ['auto', 'upload', 'watch', 'sync'],
            control: const SizedBox.shrink(),
          ),
        for (final f in folders)
          SettingRow(
            title: l10n.cloudAutoUploadFolder(f.name),
            description: f.autoUpload ? l10n.cloudAutoUploadInto('$folder / ${f.name}') : f.path,
            keywords: const ['auto', 'upload', 'watch', 'sync'],
            control: MamSwitch(value: f.autoUpload, onChanged: (v) => unawaited(sources.setAutoUpload(f.id, v))),
          ),
      ],
    );
  }
}

/// Under the widget that opened it.
RelativeRect _menuPosition(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  return RelativeRect.fromRect(Rect.fromLTWH(rect.left, rect.bottom, rect.width, 0), Offset.zero & overlay.size);
}
