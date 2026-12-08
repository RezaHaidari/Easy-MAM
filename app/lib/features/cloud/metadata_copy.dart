import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/metadata_scope.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_bulk.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/strings.dart';
import '../bulk/progress.dart';
import '../bulk/runner.dart';
import 'cloud_account.dart';
import 'widgets/metadata_scope_ui.dart';

/// Copying an asset's metadata and pasting it onto other assets (or every asset in a folder),
/// the web's `lib/metadata-copy.ts`: kept in the app's clipboard so Paste knows what it holds.
/// Only fields with a value are copied. The paste dialog (`widgets/paste_metadata_dialog.dart`)
/// chooses which of them to paste, whether they replace values or only fill empty fields, and
/// skips assets of a media type the field's group is not for.

/// Metadata copied from one asset: its filled fields by group, each group with its media types.
class CopiedMetadata {
  const CopiedMetadata({required this.source, required this.pages, this.sourceType});
  final String source;

  /// The source's type ("Video" …), for its icon.
  final String? sourceType;
  final List<MetadataPage> pages;

  int get fieldCount => pages.fold(0, (n, g) => n + g.fields.length);
}

final copiedMetadataProvider = NotifierProvider<_CopiedMetadata, CopiedMetadata?>(_CopiedMetadata.new);

class _CopiedMetadata extends Notifier<CopiedMetadata?> {
  @override
  CopiedMetadata? build() => null;
  void put(CopiedMetadata? m) => state = m;
}

bool filled(MetadataField f) => f.value.trim().isNotEmpty;

/// A field's value as the server sent it (a number stays a number, a missing one null).
Object? _raw(MetadataField f) => f.raw.containsKey('value') ? f.raw['value'] : f.value;

/// Copies [asset]'s filled fields into the app's clipboard, and says so on [messenger].
Future<void> copyMetadataOf(ScaffoldMessengerState messenger, WidgetRef ref, CloudAsset asset) async {
  void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
  try {
    final pages = await ref.read(cloudApiProvider).metadata(asset.id);
    final groups = [
      for (final p in pages)
        if (p.fields.where(filled).toList() case final fields when fields.isNotEmpty) p.withFields(fields),
    ];
    if (groups.isEmpty) return say('${tr.msNothingToCopy(asset.name)}\n${tr.msFillInFirst}');
    ref
        .read(copiedMetadataProvider.notifier)
        .put(CopiedMetadata(source: asset.name, sourceType: asset.assetType, pages: groups));
    say(tr.libMetadataOfNCopied(asset.name));
  } on CloudException catch (e) {
    say(tr.libCouldNotCopyTheMetadataN(e.message));
  }
}

enum PasteMode { replace, fill }

class PasteOptions {
  const PasteOptions({required this.relations, required this.mode, this.includeOffType = false});

  /// The copied fields to paste, by relation id.
  final Set<int> relations;

  /// Replace the target's values, or only fill its empty fields.
  final PasteMode mode;

  /// Also paste onto assets of a media type the group is not for.
  final bool includeOffType;
}

/// One page to save: the target's page as it was (for Undo) and the new values by field.
class PasteSave {
  const PasteSave(this.before, this.values);
  final MetadataPage before;

  /// Relation id → the pasted value.
  final Map<int, Object?> values;

  /// The page's values after the paste, in its order.
  List<Object?> get after => [
    for (final f in before.fields) values.containsKey(f.relationId) ? values[f.relationId] : _raw(f),
  ];
}

/// What pasting does to one asset: the pages to save, or why nothing is saved.
typedef PastePlan = ({List<PasteSave> saves, String? skipped});

/// What pasting [copied] does to an asset of [targetType] with [pages]: pure, so it is tested
/// on its own (the web's `planPaste`).
PastePlan planPaste(List<MetadataPage> copied, String? targetType, List<MetadataPage> pages, PasteOptions o) {
  final saves = <PasteSave>[];
  final reasons = <String>{};
  for (final g in copied) {
    final wanted = [
      for (final f in g.fields)
        if (o.relations.contains(f.relationId)) f,
    ];
    if (wanted.isEmpty) continue;
    final page = pages.where((p) => p.id == g.id).firstOrNull;
    if (page == null) {
      reasons.add(tr.msFieldsNotInMetadata);
      continue;
    }
    if (!o.includeOffType && !groupApplies(page.mediaTypes ?? g.mediaTypes, targetType)) {
      reasons.add(tr.msGroupNotUsedFor(page.title, scopeNoun(tr, scopeOf(targetType))));
      continue;
    }
    if (!page.canEdit) {
      reasons.add(tr.bulkNoPermission);
      continue;
    }
    var matched = false;
    final values = <int, Object?>{};
    for (final f in page.fields) {
      final c = wanted.where((w) => w.relationId == f.relationId).firstOrNull;
      if (c == null) continue;
      matched = true;
      if (o.mode == PasteMode.fill && filled(f)) {
        reasons.add(tr.msAlreadyHaveValues);
        continue;
      }
      if (f.value == c.value) continue;
      values[f.relationId] = _raw(c);
    }
    if (values.isNotEmpty) {
      saves.add(PasteSave(page, values));
    } else if (!matched) {
      reasons.add(tr.msFieldsNotInMetadata);
    } else if (o.mode == PasteMode.replace) {
      reasons.add(tr.msAlreadyHasTheseValues);
    }
  }
  return (saves: saves, skipped: saves.isEmpty ? (reasons.firstOrNull ?? tr.msNothingToPaste) : null);
}

/// Pastes the chosen copied fields onto [targets], a few at a time, with progress, Cancel, Undo
/// (each page goes back to what it was) and Retry for the ones that failed.
Future<BulkRun<CloudAsset>> pasteMetadataOnto(
  ScaffoldMessengerState messenger,
  CloudApi api,
  CopiedMetadata copied,
  List<CloudAsset> targets,
  PasteOptions o,
  Future<void> Function() onSettled,
) => runBulkWithProgress(
  messenger,
  BulkJob(
    title: tr.msPastingMetadata,
    items: targets,
    label: (a) => a.name,
    undoable: true,
    work: (a, ctx) async {
      final plan = planPaste(copied.pages, a.assetType, await api.metadata(a.id), o);
      ctx.signal.check();
      if (plan.saves.isEmpty) return BulkSkip(plan.skipped ?? tr.msNothingToPaste);
      for (final s in plan.saves) {
        await api.saveMetadataValues(a.id, s.before, s.values);
        final old = {
          for (final f in s.before.fields)
            if (s.values.containsKey(f.relationId)) f.relationId: _raw(f),
        };
        ctx.undo(() => api.saveMetadataValues(a.id, s.before, old));
      }
      return null;
    },
    success: (n) => targets.length == 1 && n == 1 ? tr.msPastedOnto(targets.single.name) : tr.msPastedOntoN(n),
    onSettled: onSettled,
  ),
);
