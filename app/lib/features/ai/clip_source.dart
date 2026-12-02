import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api_ask.dart';
import '../../data/cloud/cloud_models.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_asset_details.dart';
import '../cloud/cloud_capabilities.dart';
import 'ai_hooks.dart';
import 'ai_run.dart';
import 'logic/extract.dart';

/// Below this much said or shown text, a model would only paraphrase the file name.
const minSource = 200;

/// A clip's transcript in playing order; empty when it has none or it cannot be read.
final clipTranscriptProvider = FutureProvider.autoDispose.family<List<AskTranscriptLine>, int>((ref, assetId) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  try {
    return await ref.read(cloudApiProvider).askTranscript(assetId);
  } on Object {
    return const [];
  }
});

/// The text read in a file's pictures; empty when there is none or OCR is off.
final clipOcrProvider = FutureProvider.autoDispose.family<List<AskOcrLine>, int>((ref, fileId) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  try {
    return await ref.read(cloudApiProvider).askOcr(fileId);
  } on Object {
    return const [];
  }
});

/// The asset's media file (for the text read in its pictures).
int? clipFileId(CloudAsset asset) => switch (asset.raw['id_file']) {
  final num id when id > 0 => id.toInt(),
  _ => null,
};

/// Its speech can be heard: audio or video, with speech to text on the server.
bool clipHearable(WidgetRef ref, CloudAsset asset) =>
    (asset.kind == CloudMediaKind.video || asset.kind == CloudMediaKind.audio) &&
    (ref.watch(cloudCapabilitiesProvider).value?.speechModule ?? true);

/// Everything one clip says and shows (transcript, text in the picture, markers, title,
/// tags), as the text the write-up helpers work from (the web's `useClipSource`).
class ClipSource {
  const ClipSource({
    required this.text,
    required this.lines,
    required this.plain,
    required this.enough,
    required this.tags,
    required Future<String> Function() language,
  }) : _detect = language;

  /// For the models: [clipSource] of the clip.
  final String text;

  /// What is said, line by line (else what is shown).
  final List<TimedLine> lines;

  /// All of it as sentences, for the instant helpers.
  final String plain;

  /// Enough said or shown for a useful suggestion ([minSource]).
  final bool enough;

  /// The asset's tags.
  final List<CloudTag> tags;

  final Future<String> Function() _detect;

  /// The clip's language: detected now, or on first use.
  Future<String> language() => _detect();
}

/// The [ClipSource] of [asset], read through the asset's providers (call from `build`).
ClipSource watchClipSource(WidgetRef ref, CloudAsset asset) {
  final caps = ref.watch(cloudCapabilitiesProvider).value;
  final hearable = clipHearable(ref, asset);
  final fileId = clipFileId(asset);
  final seeable =
      (asset.kind == CloudMediaKind.video || asset.kind == CloudMediaKind.image) &&
      fileId != null &&
      (caps?.ocrModule ?? true);
  final transcript = hearable
      ? ref.watch(clipTranscriptProvider(asset.id)).value ?? const []
      : const <AskTranscriptLine>[];
  final ocr = seeable ? ref.watch(clipOcrProvider(fileId)).value ?? const [] : const <AskOcrLine>[];
  final details = ref.watch(cloudAssetDetailsProvider(asset.id));
  final marks = details.marks.value ?? const <CloudMark>[];
  final tags = details.tags.value ?? const <CloudTag>[];

  final said = [for (final s in transcript) s.text];
  final shown = [for (final l in ocr) l.text];
  final marked = [
    for (final m in marks) ...[m.name, m.description],
  ];
  final content = [...said, ...shown, ...marked].join(' ').trim();
  final text = clipSource(
    title: asset.name,
    transcript: said,
    onScreen: shown,
    markers: [
      for (final m in marks) [m.name, m.description].where((x) => x.isNotEmpty).join(': '),
    ],
    metadata: tags.isEmpty ? const [] : ['Tags: ${tags.map((t) => t.value).join(', ')}'],
  );
  final lines = transcript.isNotEmpty
      ? [for (final s in transcript) TimedLine(text: s.text, start: s.start, end: s.end)]
      : [for (final l in ocr) TimedLine(text: l.text, start: l.start, end: l.end)];
  final plain = [
    ...said,
    ...shown,
    ...marked,
  ].map((x) => x.trim()).where((x) => x.isNotEmpty).map((x) => RegExp(r'[.!?…]$').hasMatch(x) ? x : '$x.').join(' ');
  final detected = watchDetectedLanguage(ref, content.isEmpty ? null : content);
  final run = ref.watch(aiRunProvider);
  return ClipSource(
    text: text,
    lines: lines,
    plain: plain,
    enough: content.length >= minSource,
    tags: tags,
    language: () async =>
        detected?.language ?? (await run.detectLanguage(content.isNotEmpty ? content : text))?.language ?? 'en',
  );
}
