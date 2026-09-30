import 'package:emai_engine/emai_engine.dart' show ModelValidationReport;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/model_descriptor.dart';
import '../../../domain/repositories/model_repository.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/pill.dart';

class ModelCard extends StatelessWidget {
  ModelCard({
    super.key,
    required this.model,
    required this.installed,
    required this.active,
    required this.onDownload,
    required this.onCancel,
    required this.onUse,
    required this.onRemove,
    required this.onValidate,
    this.download,
    this.error,
    this.validation,
    bool? recommended,
    this.fits = true,
    this.onDevice = false,
  }) : recommended = recommended ?? model.recommended;

  final ModelDescriptor model;
  final bool installed;
  final bool active;
  final DownloadProgress? download;
  final String? error;
  final ModelValidationReport? validation;
  final VoidCallback onDownload;
  final VoidCallback onCancel;
  final VoidCallback onUse;
  final VoidCallback onRemove;
  final VoidCallback onValidate;

  /// Recommended for this device (the catalog's choice on desktops).
  final bool recommended;

  /// The model runs within the memory the device lets the app use.
  final bool fits;

  /// A phone or tablet: show whether the model fits instead of desktop hardware hints.
  final bool onDevice;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    const amber = Color(0xFFD97706);

    Widget actions;
    if (download != null) {
      final d = download!;
      actions = Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: d.fraction, minHeight: 6),
                ),
                const SizedBox(height: 4),
                Text(
                  d.totalBytes > 0
                      ? l10n.downloadProgress(formatBytes(d.receivedBytes), formatBytes(d.totalBytes))
                      : l10n.downloadStarting,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: Gap.md),
          TextButton(onPressed: onCancel, child: Text(l10n.cancel)),
        ],
      );
    } else if (installed) {
      actions = Wrap(
        spacing: Gap.sm,
        runSpacing: Gap.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (active)
            Pill(label: l10n.active, color: const Color(0xFF10B981), icon: Icons.check_rounded, filled: true)
          else
            FilledButton.tonal(onPressed: onUse, child: Text(l10n.useModel)),
          if (!model.isBuiltin) ...[
            TextButton(onPressed: onValidate, child: Text(l10n.validate)),
            TextButton(onPressed: onRemove, child: Text(l10n.remove)),
          ],
        ],
      );
    } else if (model.isDownloadable && !fits) {
      actions = Text(
        l10n.modelTooLarge(formatBytes(model.minMemoryMb << 20)),
        style: theme.textTheme.bodySmall?.copyWith(color: muted),
      );
    } else if (model.isDownloadable) {
      actions = Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: onDownload,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(model.sizeBytes > 0 ? l10n.downloadWithSize(formatBytes(model.sizeBytes)) : l10n.download),
        ),
      );
    } else {
      actions = Row(
        children: [
          Expanded(
            child: Text(l10n.exportRequired, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          ),
          if (model.exportCommand != null)
            TextButton.icon(
              onPressed: () => Clipboard.setData(ClipboardData(text: model.exportCommand!)),
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: Text(l10n.copyCommand),
            ),
        ],
      );
    }

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: active ? scheme.primary : scheme.outline, width: active ? 1.5 : 1),
      ),
      child: ConstrainedBox(
        // Side-by-side cards line up; a single column (phones) needs no filler.
        constraints: BoxConstraints(minHeight: WindowSize.of(context).isCompact ? 0 : 214),
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      model.name,
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (recommended) Pill(label: l10n.recommended, color: scheme.primary, filled: true),
                ],
              ),
              if (model.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  model.description,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: Gap.md),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (model.sizeBytes > 0) Pill(label: formatBytes(model.sizeBytes), icon: Icons.sd_storage_outlined),
                  if (onDevice)
                    Pill(
                      label: fits ? l10n.modelFitsDevice : l10n.modelNeedsMoreMemory,
                      icon: fits ? Icons.check_circle_outline_rounded : Icons.memory_rounded,
                      color: fits ? null : amber,
                    )
                  else if (model.hardware.isNotEmpty)
                    Pill(label: model.hardware, icon: Icons.developer_board_outlined),
                  if (model.licenseName.isNotEmpty)
                    Tooltip(
                      message: model.licenseStatus == 'review' ? l10n.licenseReview : '',
                      child: Pill(
                        label: model.licenseName,
                        icon: model.licenseStatus == 'review' ? Icons.gavel_rounded : Icons.balance_rounded,
                        color: model.licenseStatus == 'review' ? amber : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Gap.md),
              actions,
              if (error != null) ...[
                const SizedBox(height: Gap.sm),
                Text(switch (error!.split(':')) {
                  ['not_enough_space', final needed, final free] => l10n.notEnoughSpace(needed, free),
                  _ => error!,
                }, style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
              ],
              if (validation != null) ...[
                const SizedBox(height: Gap.sm),
                for (final c in validation!.checks)
                  Row(
                    children: [
                      Icon(
                        c.ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
                        size: 14,
                        color: c.ok ? const Color(0xFF10B981) : scheme.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${c.name}: ${c.detail}',
                          style: theme.textTheme.bodySmall?.copyWith(color: muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
