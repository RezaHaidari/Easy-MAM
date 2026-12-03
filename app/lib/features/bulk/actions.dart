import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_bulk.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/strings.dart';
import '../cloud/cloud_asset_details.dart';
import '../cloud/cloud_drive.dart';
import '../cloud/cloud_folder.dart';
import '../cloud/cloud_search.dart';
import '../../shared/ui/results/rating.dart';
import 'edit_plan.dart';
import 'progress.dart';
import 'runner.dart';

/// The web's `lib/bulk/actions.ts`: the batch edits, each asset by asset with progress, Undo
/// and Retry in the toasts.

/// After a batch: the folders, the open asset panels (tags, metadata) and the search read
/// again (the web's tags/metadata query invalidation and `useInvalidateAssets`).
Future<void> refreshAfterBulk(ProviderContainer c) async {
  c.invalidate(cloudFolderProvider);
  c.invalidate(cloudBinsProvider);
  c.invalidate(cloudAssetDetailsProvider);
  c.read(cloudDriveProvider.notifier).changed();
  if (!c.read(cloudSearchProvider).search.isEmpty) unawaited(c.read(cloudSearchProvider.notifier).refresh());
}

/// Rates several assets; Undo puts each back to its own earlier rating.
Future<BulkRun<CloudAsset>> rateMany(
  ScaffoldMessengerState messenger,
  CloudApi api,
  List<CloudAsset> assets,
  RatingField field,
  int? rating,
  Future<void> Function() onSettled, {
  RatingStore? store,
}) => runBulkWithProgress(
  messenger,
  BulkJob(
    title: rating != null ? tr.bulkRatingN(assets.length, rating) : tr.bulkClearingRatingN(assets.length),
    items: assets,
    label: (a) => a.name,
    undoable: true,
    work: (a, ctx) async {
      final before = await saveRating(api, a.id, field, rating, store: store);
      if (before == rating) return BulkSkip(tr.bulkAlreadyRatedSo);
      ctx.undo(() => saveRating(api, a.id, field, before, store: store));
      return null;
    },
    success: (n) => rating != null ? tr.bulkRatedN(n, rating) : tr.bulkClearedRatingN(n),
    onSettled: onSettled,
  ),
);

/// Adds and removes tags on each asset; Undo puts each asset's tags back.
Future<BulkRun<CloudAsset>> editTagsMany(
  ScaffoldMessengerState messenger,
  CloudApi api,
  List<CloudAsset> assets,
  List<String> add,
  List<String> remove,
  Future<void> Function() onSettled,
) => runBulkWithProgress(
  messenger,
  BulkJob(
    title: tr.bulkUpdatingTagsN(assets.length),
    items: assets,
    label: (a) => a.name,
    undoable: true,
    work: (a, ctx) async {
      final change = tagChanges(await api.tags(a.id), add, remove);
      ctx.signal.check();
      if (change.add.isEmpty && change.remove.isEmpty) return BulkSkip(tr.bulkAlreadyUpToDate);
      for (final tag in change.add) {
        final id = await api.addTagWithId(a.id, tag);
        ctx.undo(() async {
          final added = id != null && id > 1
              ? id
              : (await api.tags(a.id)).where((g) => g.value == tag).firstOrNull?.id;
          if (added != null) await api.deleteTag(added);
        });
      }
      for (final old in change.remove) {
        await api.deleteTag(old.id);
        ctx.undo(() => api.addTag(a.id, old.value));
      }
      return null;
    },
    success: tr.bulkTagsUpdatedN,
    onSettled: onSettled,
  ),
);

/// One metadata field of the schema: its relation, its group (page) and its name.
typedef BulkField = ({int relation, int group, String name});

/// Sets (or clears, [value] null) one metadata field on each asset, leaving its other
/// fields as they are.
Future<BulkRun<CloudAsset>> setFieldMany(
  ScaffoldMessengerState messenger,
  CloudApi api,
  List<CloudAsset> assets,
  BulkField field,
  String? value,
  Future<void> Function() onSettled,
) => runBulkWithProgress(
  messenger,
  BulkJob(
    title: value == null
        ? tr.bulkClearingField(field.name, assets.length)
        : tr.bulkSettingField(field.name, assets.length),
    items: assets,
    label: (a) => a.name,
    undoable: true,
    work: (a, ctx) async {
      final page = (await api.metadata(a.id)).where((p) => p.id == field.group).firstOrNull;
      ctx.signal.check();
      if (page == null) return BulkSkip(tr.bulkFieldNotInMetadata);
      if (!page.canEdit) return BulkSkip(tr.bulkNoPermission);
      final before = page.fields.where((f) => f.relationId == field.relation).firstOrNull;
      if (before == null) return BulkSkip(tr.bulkFieldNotInMetadata);
      if (before.value == (value ?? '')) return BulkSkip(tr.bulkAlreadySetSo);
      final old = before.raw.containsKey('value') ? before.raw['value'] : before.value;
      await api.saveMetadataValues(a.id, page, {field.relation: value});
      ctx.undo(() => api.saveMetadataValues(a.id, page, {field.relation: old}));
      return null;
    },
    success: (n) => value == null ? tr.bulkClearedField(field.name, n) : tr.bulkSetField(field.name, n),
    onSettled: onSettled,
  ),
);

/// Renames each asset to its new name (the description is kept); Undo renames back.
Future<BulkRun<CloudAsset>> renameMany(
  ScaffoldMessengerState messenger,
  CloudApi api,
  List<CloudAsset> assets,
  List<Renamed> plan,
  Future<void> Function() onSettled,
) {
  final byId = {for (final r in plan) r.id: r};
  return runBulkWithProgress(
    messenger,
    BulkJob(
      title: tr.bulkRenamingN(assets.length),
      items: [
        for (final a in assets)
          if (byId[a.id] case final r? when !r.unchanged && !r.empty) a,
      ],
      label: (a) => a.name,
      undoable: true,
      work: (a, ctx) async {
        await api.renameAsset(a.id, byId[a.id]!.to, description: a.description);
        ctx.undo(() => api.renameAsset(a.id, a.name, description: a.description));
        return null;
      },
      success: tr.bulkRenamedN,
      onSettled: onSettled,
    ),
  );
}
