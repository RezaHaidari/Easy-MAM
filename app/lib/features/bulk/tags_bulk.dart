import 'package:flutter/material.dart';

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_bulk.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_search.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/strings.dart';
import 'progress.dart';
import 'runner.dart';

/// The web's `lib/tags-bulk.ts`: renaming, merging and removing a tag across the library. The
/// API keeps tags per asset (no list of the project's tags and no rename), so this finds every
/// asset with the tag and changes each one: the new tag is added before the old one is
/// removed, so a failure never loses a tag.

bool sameTag(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

class Tagged {
  const Tagged(this.asset, this.tags);
  final CloudAsset asset;
  final List<CloudTag> tags;
}

/// Most assets one change will go through (the search pages through at most this many).
const tagScanLimit = 5000;

/// Every asset that has exactly this tag (any case). The search's tag filter matches parts
/// of words ("news" finds "breaking news"), so each hit's tags are read to keep the exact ones.
/// [within]: look only at these assets (a selection) instead of searching the library.
Future<({List<Tagged> found, bool truncated})> findTagged(
  CloudApi api,
  String tag, {
  List<CloudAsset>? within,
  BulkSignal? signal,
  void Function(int done, int total)? onProgress,
}) async {
  final candidates = <CloudAsset>[];
  var total = 0;
  if (within != null) {
    candidates.addAll(within);
    total = within.length;
  } else {
    for (var index = 0; candidates.length < tagScanLimit; index++) {
      final page = await api.searchStructured({'tag': tag.trim()}, index: index, limit: 100);
      signal?.check();
      total = page.total;
      candidates.addAll(page.items);
      if (page.items.length < 100 || candidates.length >= total) break;
    }
  }
  final found = <Tagged>[];
  final run = await runBulk(candidates, (asset, ctx) async {
    final tags = await api.tags(asset.id);
    ctx.signal.check();
    if (tags.any((x) => sameTag(x.value, tag))) found.add(Tagged(asset, tags));
    return null;
  }, concurrency: 6, signal: signal, onProgress: onProgress);
  if (run.failed.isNotEmpty) throw BulkError(run.failed.first.reason ?? '');
  found.sort((a, b) => a.asset.name.compareTo(b.asset.name));
  return (found: found, truncated: total > candidates.length);
}

/// What renaming does to one asset: whether the new tag must be added, and the old tags to
/// delete.
({bool add, List<CloudTag> remove}) renamePlan(List<CloudTag> tags, String from, String to) {
  final remove = tags.where((x) => sameTag(x.value, from) && x.value != to.trim()).toList();
  final has = tags.any((x) => x.value == to.trim());
  return (add: !has && remove.isNotEmpty, remove: remove);
}

/// Renames (or merges into an existing tag) on every asset found, with progress, Undo and
/// Retry.
Future<BulkRun<Tagged>> renameTag(
  ScaffoldMessengerState messenger,
  CloudApi api,
  List<Tagged> found,
  String from,
  String to,
  Future<void> Function() onSettled,
) {
  final next = to.trim();
  return runBulkWithProgress(
    messenger,
    BulkJob(
      title: tr.bulkRenamingTag(from, next),
      items: found,
      label: (x) => x.asset.name,
      undoable: true,
      work: (x, ctx) async {
        // Read again: the asset may have changed since the search.
        final plan = renamePlan(await api.tags(x.asset.id), from, next);
        ctx.signal.check();
        if (plan.remove.isEmpty) return BulkSkip(tr.bulkTagNotThere);
        if (plan.add) {
          final id = await api.addTagWithId(x.asset.id, next);
          ctx.undo(() async {
            final added = id != null && id > 1
                ? id
                : (await api.tags(x.asset.id)).where((g) => g.value == next).firstOrNull?.id;
            if (added != null) await api.deleteTag(added);
          });
        }
        for (final old in plan.remove) {
          await api.deleteTag(old.id);
          ctx.undo(() => api.addTag(x.asset.id, old.value));
        }
        return null;
      },
      success: (n) => tr.bulkRenamedTag(from, next, n),
      onSettled: onSettled,
    ),
  );
}

/// Removes the tag from every asset found.
Future<BulkRun<Tagged>> removeTag(
  ScaffoldMessengerState messenger,
  CloudApi api,
  List<Tagged> found,
  String tag,
  Future<void> Function() onSettled,
) => runBulkWithProgress(
  messenger,
  BulkJob(
    title: tr.bulkRemovingTag(tag),
    items: found,
    label: (x) => x.asset.name,
    undoable: true,
    work: (x, ctx) async {
      final old = (await api.tags(x.asset.id)).where((g) => sameTag(g.value, tag)).toList();
      ctx.signal.check();
      if (old.isEmpty) return BulkSkip(tr.bulkTagNotThere);
      for (final g in old) {
        await api.deleteTag(g.id);
        ctx.undo(() => api.addTag(x.asset.id, g.value));
      }
      return null;
    },
    success: (n) => tr.bulkRemovedTag(tag, n),
    onSettled: onSettled,
  ),
);
