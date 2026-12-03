import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_client.dart' show CloudException;
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/player/logging.dart';
import '../../../shared/player/timecode.dart';
import '../../../shared/ui/mam_dialog.dart' show confirmAction;
import '../cloud_account.dart' show cloudApiProvider;
import '../cloud_asset_details.dart';
import 'mark_owner.dart';

/// A time range in seconds (an appearance of a person, a text, a spoken line).
typedef TrimRange = ({double start, double end});

/// Joins ranges closer than [gap] seconds, so one continuous appearance is one trim (the
/// web's `mergeRanges`).
List<TrimRange> mergeRanges(List<TrimRange> ranges, {double gap = 1}) {
  final sorted = ranges.where((r) => r.end > r.start).toList()..sort((a, b) => a.start.compareTo(b.start));
  final out = <TrimRange>[];
  for (final r in sorted) {
    if (out.isNotEmpty && r.start - out.last.end <= gap) {
      final last = out.removeLast();
      out.add((start: last.start, end: r.end > last.end ? r.end : last.end));
    } else {
      out.add((start: r.start, end: r.end));
    }
  }
  return out;
}

/// A trim's name: one line, short enough for the lists.
String trimName(String text) {
  final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return line.length > 40 ? '${line.substring(0, 39).trimRight()}…' : line;
}

/// "Make trims from all appearances" (the web's `makeTrims`): one trim per appearance (of a
/// person, of a text in the picture), named "`name` 1", "`name` 2" …, after a confirmation
/// that lists them. A single range (one spoken line) is made at once, under its own name. The
/// marks are read again afterwards; a toast says how it went.
Future<void> makeTrims(
  BuildContext context,
  WidgetRef ref, {
  required MarkOwner owner,
  required String name,
  required List<TrimRange> ranges,
  required double fps,
}) async {
  final l10n = context.l10n;
  void toast(LoggingNotice n) {
    if (context.mounted) showLoggingNotice(context, n);
  }

  final merged = mergeRanges(ranges);
  if (merged.isEmpty) {
    return toast(LoggingNotice(title: l10n.playerTrimsNothing, description: l10n.playerTrimsNoLength));
  }
  final label = trimName(name);
  String nameOf(int i) => merged.length > 1 ? '$label ${i + 1}' : label;
  if (merged.length > 1) {
    final list = [
      for (final r in merged.take(8)) '${toTimecode(r.start, fps)} – ${toTimecode(r.end, fps)}',
      if (merged.length > 8) '+${merged.length - 8}',
    ].join('\n');
    final ok = await confirmAction(
      context,
      title: l10n.playerTrimsConfirm(merged.length, label),
      message: list,
      confirmLabel: l10n.playerTrimsMake,
    );
    if (!ok || !context.mounted) return;
  }
  var made = 0;
  try {
    for (final (i, r) in merged.indexed) {
      final mark = CloudMark(id: 0, name: nameOf(i), start: r.start, end: r.end);
      switch (owner) {
        case CloudMarkOwner(:final assetId):
          await ref.read(cloudApiProvider).addMark(assetId, mark);
        case LocalMarkOwner(:final itemId):
          final error = ref.read(localMarksProvider(itemId).notifier).save(mark);
          if (error != null) throw CloudException(error);
      }
      made++;
    }
    toast(
      LoggingNotice(
        tone: LoggingTone.success,
        title: made == 1 ? l10n.playerTrimsMadeOne(label) : l10n.playerTrimsMade(made),
        description: l10n.playerTrimsWhere,
      ),
    );
  } on Object catch (e) {
    toast(
      LoggingNotice(
        tone: LoggingTone.error,
        title: made > 0 ? l10n.playerTrimsPartial(made, merged.length) : l10n.playerTrimsFailed,
        description: e is CloudException ? e.message : '$e',
      ),
    );
  }
  if (owner case CloudMarkOwner(:final assetId)) {
    await ref.read(cloudAssetDetailsProvider(assetId).notifier).loadMarks();
  }
}
