import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_ask.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_models.dart';
import '../ai/ai_run.dart' show clipSource;
import '../cloud/cloud_account.dart';
import '../cloud/cloud_capabilities.dart';
import '../cloud/cloud_clipboard.dart' show refreshCloudFrom;
import 'ask_actions.dart';
import 'logic/assist.dart' hide clipSource;

/// A clip's words (`loadClipText`): what is said, what is written in the picture, its markers and
/// tags; a failure only leaves a part empty.
Future<ClipText> loadClipText(CloudApi api, CloudAsset asset, {required bool speech, required bool ocr}) async {
  final hearable = isTimed(asset) && asset.ready && speech;
  final file = fileIdOf(asset);
  final seeable = (asset.kind == CloudMediaKind.video || asset.kind == CloudMediaKind.image) && file != null && ocr;
  Future<T> safe<T>(Future<T> Function() f, T empty) async {
    try {
      return await f();
    } catch (_) {
      return empty;
    }
  }

  final said = hearable
      ? await safe(() => api.askTranscript(asset.id), const <AskTranscriptLine>[])
      : const <AskTranscriptLine>[];
  final shown = seeable ? await safe(() => api.askOcr(file), const <AskOcrLine>[]) : const <AskOcrLine>[];
  final marks = await safe(() => api.marks(asset.id), const <CloudMark>[]);
  final tags = await safe(() => api.tags(asset.id), const <CloudTag>[]);
  final s = [for (final x in said) TimedLine(text: x.text, start: x.start, end: x.end)];
  final o = [for (final x in shown) TimedLine(text: x.text, start: x.start, end: x.end)];
  final markers = [
    for (final m in marks) [m.name, m.description].where((x) => x.isNotEmpty).join(': '),
  ];
  final plain = [
    ...s.map((x) => x.text),
    ...o.map((x) => x.text),
    ...markers,
  ].map((x) => x.trim()).where((x) => x.isNotEmpty).map((x) => RegExp(r'[.!?…]$').hasMatch(x) ? x : '$x.').join(' ');
  return ClipText(
    asset: asset,
    said: s,
    shown: o,
    tags: [for (final t in tags) t.value],
    lines: s.isNotEmpty ? s : o,
    plain: plain,
    source: clipSource(
      title: asset.name,
      description: asset.description,
      transcript: [for (final x in s) x.text],
      onScreen: [for (final x in o) x.text],
      markers: markers,
      metadata: tags.isEmpty ? const [] : ['Tags: ${tags.map((x) => x.value).join(', ')}'],
    ),
  );
}

/// The words of up to [maxClips] results, loaded once per set of assets.
final clipTextsProvider = FutureProvider.autoDispose.family<List<ClipText>, List<int>>((ref, ids) async {
  final api = ref.watch(cloudApiProvider);
  final caps = ref.watch(cloudCapabilitiesProvider).value;
  final assets = ref.watch(_clipAssetsProvider);
  return Future.wait([
    for (final id in ids)
      if (assets[id] case final a?)
        loadClipText(api, a, speech: caps?.speechModule ?? false, ocr: caps?.ocrModule ?? false),
  ]);
});

/// The assets the assist cards read, by id (filled as cards ask).
final _clipAssetsProvider = NotifierProvider<_ClipAssets, Map<int, CloudAsset>>(_ClipAssets.new);

class _ClipAssets extends Notifier<Map<int, CloudAsset>> {
  @override
  Map<int, CloudAsset> build() => const {};

  void add(Iterable<CloudAsset> list) {
    if (list.every((a) => state.containsKey(a.id))) return;
    state = {...state, for (final a in list) a.id: a};
  }
}

/// Registers [assets] for [clipTextsProvider] (call before watching it).
void rememberClipAssets(WidgetRef ref, Iterable<CloudAsset> assets) =>
    ref.read(_clipAssetsProvider.notifier).add(assets);

/// Saves after review, with a notification that offers Undo (`runBulkWithProgress`).
Future<void> _saveEach<T>(
  BuildContext context,
  WidgetRef ref,
  List<T> items,
  Future<String?> Function(T item, BulkContext ctx) work, {
  required String Function(int n) success,
  required String undoLabel,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final run = await runBulk<T>(items, work);
  if (context.mounted) refreshCloudFrom(ref);
  final failed = run.failed;
  messenger?.showSnackBar(
    SnackBar(
      content: Text(
        failed.isEmpty
            ? success(run.done.length)
            : '${success(run.done.length)} ${failed.length} failed: ${failed.first.reason}',
      ),
      action: run.undo.isEmpty
          ? null
          : SnackBarAction(
              label: undoLabel,
              onPressed: () => unawaited(
                replayUndo(run.undo).then((_) {
                  if (context.mounted) refreshCloudFrom(ref);
                }),
              ),
            ),
    ),
  );
}

/// Adds each clip's own chosen tags.
Future<void> addTagsEach(BuildContext context, WidgetRef ref, List<({CloudAsset asset, List<String> tags})> list) {
  final api = ref.read(cloudApiProvider);
  return _saveEach(
    context,
    ref,
    [
      for (final x in list)
        if (x.tags.isNotEmpty) x,
    ],
    (x, ctx) async {
      final have = {for (final g in await api.tags(x.asset.id)) g.value.toLowerCase()};
      var added = 0;
      for (final tag in x.tags) {
        if (have.contains(tag.toLowerCase())) continue;
        final id = await api.askAddTag(x.asset.id, tag);
        added++;
        ctx.undo(() async {
          final found = id != null && id > 1
              ? id
              : (await api.tags(x.asset.id)).where((g) => g.value == tag).firstOrNull?.id;
          if (found != null) await api.deleteTag(found);
        });
      }
      return added > 0 ? null : 'already tagged';
    },
    success: (n) => 'Tags added to $n assets',
    undoLabel: 'Undo',
  );
}

/// Gives each clip its chosen name or description (the other is kept).
Future<void> writeEach(
  BuildContext context,
  WidgetRef ref,
  List<({CloudAsset asset, String? name, String? description})> list,
) {
  final api = ref.read(cloudApiProvider);
  return _saveEach(
    context,
    ref,
    list,
    (x, ctx) async {
      final name = x.name ?? x.asset.name;
      final description = x.description ?? x.asset.description;
      if (name == x.asset.name && description == x.asset.description) return 'already set so';
      await api.askEditAsset(x.asset.id, name, description);
      ctx.undo(() => api.askEditAsset(x.asset.id, x.asset.name, x.asset.description));
      return null;
    },
    success: (n) => list.any((x) => x.name != null) ? 'Renamed $n assets' : 'Description saved on $n assets',
    undoLabel: 'Undo',
  );
}

/// Adds markers at the chosen points of each clip.
Future<void> addMarkersEach(
  BuildContext context,
  WidgetRef ref,
  List<({CloudAsset asset, List<TimedLine> points})> list,
) {
  final api = ref.read(cloudApiProvider);
  return _saveEach(
    context,
    ref,
    [
      for (final x in list)
        if (x.points.isNotEmpty) x,
    ],
    (x, ctx) async {
      for (final p in x.points) {
        final name = p.text.length > 60 ? '${p.text.substring(0, 59).trimRight()}…' : p.text;
        final at = (p.start * 1000).round();
        final answer = await api.askAddTrimPoint(
          assetId: x.asset.id,
          name: name,
          description: p.text != name ? p.text : '',
          markIn: at,
          markOut: at,
          type: 1,
        );
        ctx.undo(() async {
          final id = answer is num && answer > 1
              ? answer.toInt()
              : (await api.marks(x.asset.id))
                    .where((m) => m.name == name && ((m.start * 1000).round() - at).abs() < 2)
                    .firstOrNull
                    ?.id;
          if (id != null) await api.deleteMark(id);
        });
      }
      return null;
    },
    success: (n) => 'Markers added to $n assets',
    undoLabel: 'Undo',
  );
}
