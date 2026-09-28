import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../shared/widgets/page_header.dart';
import 'models_controller.dart';
import 'widgets/model_card.dart';

class ModelsPage extends ConsumerWidget {
  const ModelsPage({super.key});

  Future<void> _addFolder(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final dir = await getDirectoryPath(confirmButtonText: l10n.addFolderConfirm);
    if (dir == null) return;
    try {
      final model = await ref.read(modelsProvider.notifier).addFolder(dir);
      messenger.showSnackBar(SnackBar(content: Text(l10n.modelAdded(model.name))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(modelsProvider);
    final controller = ref.read(modelsProvider.notifier);
    final sections = [
      (ModelRole.frameEncoder, l10n.roleEncoder, l10n.roleEncoderDescription),
      (ModelRole.verifier, l10n.roleVerifier, l10n.roleVerifierDescription),
      (ModelRole.transcriber, l10n.roleTranscriber, l10n.roleTranscriberDescription),
      (ModelRole.segmenter, l10n.roleSegmenter, l10n.roleSegmenterDescription),
      (ModelRole.shotDetector, l10n.roleShots, l10n.roleShotsDescription),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: l10n.navModels,
          subtitle: l10n.modelsSubtitle,
          actions: [
            OutlinedButton.icon(
              onPressed: () => _addFolder(context, ref),
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: Text(l10n.addFromFolder),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
            children: [
              for (final (role, title, description) in sections) ...[
                _RoleHeader(title: title, description: description),
                LayoutBuilder(
                  builder: (context, c) {
                    final active = ref.watch(activeModelProvider(role));
                    final models = state.forRole(role);
                    final columns = (c.maxWidth / 360).floor().clamp(1, 3);
                    final width = (c.maxWidth - (columns - 1) * Gap.lg) / columns;
                    return Wrap(
                      spacing: Gap.lg,
                      runSpacing: Gap.lg,
                      children: [
                        for (final m in models)
                          SizedBox(
                            width: width,
                            child: ModelCard(
                              model: m,
                              installed: state.isInstalled(m),
                              active: active?.id == m.id,
                              download: state.downloads[m.id],
                              error: state.errors[m.id],
                              validation: state.validations[m.id],
                              onDownload: () => unawaited(controller.download(m)),
                              onCancel: () => controller.cancelDownload(m.id),
                              onUse: () => unawaited(controller.activate(m)),
                              onRemove: () => unawaited(controller.remove(m)),
                              onValidate: () => unawaited(controller.validate(m)),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: Gap.xxl),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RoleHeader extends StatelessWidget {
  const _RoleHeader({required this.title, required this.description});
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md, left: Gap.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(description, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}
