import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/metadata_scope.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_bulk.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/strings.dart';
import '../cloud/cloud_asset_details.dart';
import '../cloud/cloud_drive.dart';
import '../cloud/cloud_folder.dart';
import '../cloud/cloud_search.dart';
import '../cloud/widgets/metadata_scope_ui.dart';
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

/// One field of a batch edit: its relation, its group (page, with the media types it is for),
/// its name and the value to set (null clears it).
typedef FieldChange = ({
  int relation,
  int group,
  String groupTitle,
  List<MediaScope>? mediaTypes,
  String name,
  String? value,
});

/// Sets (or clears) metadata fields on each asset, leaving its other fields as they are: one
/// save per group. A group made for other media types is skipped on that asset, with the reason.
Future<BulkRun<CloudAsset>> setFieldsMany(
  ScaffoldMessengerState messenger,
  CloudApi api,
  List<CloudAsset> assets,
  List<FieldChange> changes,
  Future<void> Function() onSettled,
) {
  final one = changes.length == 1 ? changes.single : null;
  final groups = {for (final c in changes) c.group};
  return runBulkWithProgress(
    messenger,
    BulkJob(
      title: one == null
          ? tr.msSettingNFields(changes.length, assets.length)
          : one.value == null
          ? tr.bulkClearingField(one.name, assets.length)
          : tr.bulkSettingField(one.name, assets.length),
      items: assets,
      label: (a) => a.name,
      undoable: true,
      work: (a, ctx) async {
        final pages = await api.metadata(a.id);
        ctx.signal.check();
        final reasons = <String>[];
        var saved = 0;
        for (final group in groups) {
          final mine = [
            for (final c in changes)
              if (c.group == group) c,
          ];
          final page = pages.where((p) => p.id == group).firstOrNull;
          if (page == null) {
            reasons.add(tr.bulkFieldNotInMetadata);
            continue;
          }
          if (!groupApplies(page.mediaTypes ?? mine.first.mediaTypes, a.assetType)) {
            reasons.add(tr.msGroupNotUsedFor(page.title, scopeNoun(tr, scopeOf(a.assetType))));
            continue;
          }
          if (!page.canEdit) {
            reasons.add(tr.bulkNoPermission);
            continue;
          }
          final values = <int, Object?>{};
          final old = <int, Object?>{};
          for (final f in page.fields) {
            final c = mine.where((x) => x.relation == f.relationId).firstOrNull;
            if (c == null || f.value == (c.value ?? '')) continue;
            values[f.relationId] = c.value;
            old[f.relationId] = f.raw.containsKey('value') ? f.raw['value'] : f.value;
          }
          if (values.isEmpty) {
            reasons.add(tr.bulkAlreadySetSo);
            continue;
          }
          await api.saveMetadataValues(a.id, page, values);
          ctx.undo(() => api.saveMetadataValues(a.id, page, old));
          saved++;
        }
        return saved > 0 ? null : BulkSkip(reasons.firstOrNull ?? tr.bulkAlreadySetSo);
      },
      success: (n) => one == null
          ? tr.msSetNFields(changes.length, n)
          : one.value == null
          ? tr.bulkClearedField(one.name, n)
          : tr.bulkSetField(one.name, n),
      onSettled: onSettled,
    ),
  );
}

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
