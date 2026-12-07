import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/layout/compact_panel.dart';
import '../../shared/ui/ui.dart';
import '../../shared/ui/results/rating.dart';
import 'cloud_asset_details.dart';

export '../../shared/ui/results/rating.dart' show toRating;

/// The rating field among an asset's metadata pages, as (page, field) (the shared
/// [findRatingField] in `shared/ui/results/rating.dart` finds it); null without one.
(MetadataPage, MetadataField)? ratingFieldIn(List<MetadataPage>? pages) {
  final found = findRatingField(pages);
  if (found == null) return null;
  final page = pages!.firstWhere((p) => p.id == found.group);
  return (page, page.fields.firstWhere((f) => f.relationId == found.relation));
}

/// The asset's rating in the page header (the web's `AssetRating`): editable where the user may
/// change its metadata; a change shows at once, with Undo in the message.
class AssetRating extends ConsumerStatefulWidget {
  const AssetRating({super.key, required this.assetId, required this.name});
  final int assetId;
  final String name;

  @override
  ConsumerState<AssetRating> createState() => _AssetRatingState();
}

class _AssetRatingState extends ConsumerState<AssetRating> {
  /// Shown while a change is saved (null: none pending).
  (int?,)? _pending;

  Future<void> _rate(MetadataPage page, MetadataField field, int? value, {bool undo = false}) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final before = toRating(field.value);
    setState(() => _pending = (value,));
    final error = await ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).saveMetadata(page, {
      field.metadataId: value == null ? '' : '$value',
    });
    if (!mounted) return;
    setState(() => _pending = null);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.assetRatingNotSaved}\n$error')));
      return;
    }
    // Cards and lists show it too.
    ref.read(ratingStoreProvider.notifier).put(widget.assetId, value);
    if (undo) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(value != null ? l10n.assetRated(widget.name, value) : l10n.assetRatingCleared(widget.name)),
        action: SnackBarAction(
          label: l10n.assetUndo,
          onPressed: () {
            final again = ratingFieldIn(ref.read(cloudAssetDetailsProvider(widget.assetId)).metadata.value);
            if (again != null) unawaited(_rate(again.$1, again.$2, before, undo: true));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = ref.watch(cloudAssetDetailsProvider(widget.assetId).select((d) => d.metadata.value));
    final found = ratingFieldIn(pages);
    if (found == null) return const SizedBox.shrink();
    final (page, field) = found;
    final value = _pending != null ? _pending!.$1 : toRating(field.value);
    if (CompactPanelHost.active(context)) {
      final l10n = context.l10n;
      return Builder(
        builder: (anchor) => MamButton(
          icon: LucideIcons.star,
          label: value?.toString(),
          tooltip: value == null ? l10n.browseRate : l10n.ratingStars(value),
          variant: MamButtonVariant.toolbar,
          size: MamButtonSize.sm,
          onPressed: !page.canEdit
              ? null
              : () => showMamMenuAt(
                  anchor,
                  entries: [
                    for (var n = 1; n <= 5; n++)
                      MamMenuItem(
                        label: l10n.ratingStars(n),
                        checked: value == n,
                        onSelect: () => unawaited(_rate(page, field, n)),
                      ),
                    if (value != null)
                      MamMenuItem(label: l10n.browseClearRating, onSelect: () => unawaited(_rate(page, field, null))),
                  ],
                ),
        ),
      );
    }
    return RatingStars(
      value: value,
      disabled: !page.canEdit,
      onChanged: page.canEdit ? (v) => unawaited(_rate(page, field, v)) : null,
    );
  }
}
