import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/ui.dart';
import 'cloud_asset_details.dart';

/// Star ratings (1–5), the web's lib/rating.ts: the API has no rating of its own, so a rating is
/// a project metadata field called "Rating" (a whole number), shown and saved like any other
/// field. Without that field there are no stars.
const ratingFieldName = 'Rating';
const _numeric = {MetaType.integer, MetaType.decimal, MetaType.list, MetaType.text};

/// The rating field among an asset's metadata pages: (page, field), or null.
(MetadataPage, MetadataField)? findRatingField(List<MetadataPage>? pages) {
  for (final page in pages ?? const <MetadataPage>[]) {
    for (final f in page.fields) {
      if (f.name.trim().toLowerCase() == ratingFieldName.toLowerCase() && _numeric.contains(f.type)) return (page, f);
    }
  }
  return null;
}

/// 1–5, or null for "not rated" (anything else stored in the field counts as not rated).
int? toRating(Object? value) {
  if (value == null || value == '') return null;
  final n = (value is num ? value : num.tryParse('$value'))?.round();
  return n != null && n >= 1 && n <= 5 ? n : null;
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
    if (undo) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(value != null ? l10n.assetRated(widget.name, value) : l10n.assetRatingCleared(widget.name)),
        action: SnackBarAction(
          label: l10n.assetUndo,
          onPressed: () {
            final again = findRatingField(ref.read(cloudAssetDetailsProvider(widget.assetId)).metadata.value);
            if (again != null) unawaited(_rate(again.$1, again.$2, before, undo: true));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = ref.watch(cloudAssetDetailsProvider(widget.assetId).select((d) => d.metadata.value));
    final found = findRatingField(pages);
    if (found == null) return const SizedBox.shrink();
    final (page, field) = found;
    final value = _pending != null ? _pending!.$1 : toRating(field.value);
    return RatingStars(
      value: value,
      disabled: !page.canEdit,
      onChanged: page.canEdit ? (v) => unawaited(_rate(page, field, v)) : null,
    );
  }
}
