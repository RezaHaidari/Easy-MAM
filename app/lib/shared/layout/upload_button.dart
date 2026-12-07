import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../features/cloud/cloud_actions.dart';
import '../../features/cloud/upload_dialog.dart';
import '../../app/theme/mam_metrics.dart';
import '../../features/library/media_import.dart';
import '../ui/ui.dart';

/// The library folder open now (id, name): the toolbar's Upload goes straight into it, as
/// the web's `useUi().scope`. Set by the library page with [UploadScope].
final uploadScopeProvider = NotifierProvider<UploadScopeState, (int, String)?>(UploadScopeState.new);

class UploadScopeState extends Notifier<(int, String)?> {
  @override
  (int, String)? build() => null;

  void set((int, String)? folder) {
    if (ref.mounted && state != folder) state = folder;
  }
}

/// Makes [folder] the upload scope while this widget is shown.
class UploadScope extends ConsumerStatefulWidget {
  const UploadScope({super.key, required this.folder, required this.child});

  final (int, String)? folder;
  final Widget child;

  @override
  ConsumerState<UploadScope> createState() => _UploadScopeState();
}

class _UploadScopeState extends ConsumerState<UploadScope> {
  late final UploadScopeState _scope = ref.read(uploadScopeProvider.notifier);

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _scope.set(widget.folder));
  }

  @override
  void didUpdateWidget(UploadScope old) {
    super.didUpdateWidget(old);
    if (old.folder != widget.folder) Future.microtask(() => _scope.set(widget.folder));
  }

  @override
  void dispose() {
    Future.microtask(() => _scope.set(null));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Files chosen in the system's panel, uploaded into [into] (or a folder asked for).
Future<void> uploadFiles(BuildContext context, {(int, String)? into}) async {
  // Desktops: the upload dialog (files, folders, a destination), as on the web.
  if (isDesktopPlatform) return showUploadDialog(context, folder: into);
  final pick = await pickMedia(context);
  if (pick.isEmpty || !context.mounted) return;
  await uploadPickToCloud(context, ProviderScope.containerOf(context), pick, into: into);
}

/// A folder chosen in the system's panel, uploaded with its structure into [into].
Future<void> uploadFolder(BuildContext context, {(int, String)? into}) async {
  final container = ProviderScope.containerOf(context);
  final folder = await container.read(platformServicesProvider).pickFolder();
  if (folder == null || !context.mounted) return;
  await uploadPickToCloud(context, container, MediaPick(paths: [folder]), into: into);
}

/// The toolbar's Upload (the web's top bar): one click asks for files (and where they go);
/// in a library folder they go into it, and the chevron offers a folder or another
/// destination.
class UploadButton extends ConsumerWidget {
  const UploadButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scope = ref.watch(uploadScopeProvider);
    return Tooltip(
      message: scope == null ? l10n.uploadFiles : l10n.uploadFilesTo(scope.$2),
      child: MamSplitButton(
        icon: LucideIcons.upload,
        label: l10n.cloudUpload,
        menuTooltip: l10n.uploadMoreOptions,
        onPressed: () => unawaited(uploadFiles(context, into: scope)),
        onMenu: (chevron) async {
          final pick = await NativeMenu.showAt<int>(
            chevron,
            entries: [
              NativeMenuItem(
                value: 0,
                icon: LucideIcons.fileUp,
                label: l10n.uploadFiles,
                shortcut: isApplePlatform ? '⌘U' : 'Ctrl+U',
              ),
              NativeMenuItem(value: 1, icon: LucideIcons.folderUp, label: l10n.uploadFolder),
              if (scope != null) ...[
                NativeMenu.divider,
                NativeMenuItem(value: 2, icon: LucideIcons.folderInput, label: l10n.uploadToAnotherFolder),
              ],
            ],
          );
          if (!context.mounted) return;
          switch (pick) {
            case 0:
              await uploadFiles(context, into: scope);
            case 1:
              await uploadFolder(context, into: scope);
            case 2:
              await uploadFiles(context);
          }
        },
      ),
    );
  }
}
