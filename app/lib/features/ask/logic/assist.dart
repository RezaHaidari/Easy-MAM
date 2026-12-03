// Work's answers from a clip's own words (the web's lib/ask/assist.ts, pure parts): what is said
// (transcript), what is written in the picture (OCR), its markers and tags. Everything here works
// without a model (key lines, topics, key phrases). Loading the words (`loadClipText`) and saving
// (`addTagsEach`, `writeEach`, `addMarkersEach`) are the app's; [clipTextOf] builds the result
// of a load.

import '../../../data/cloud/cloud_models.dart';
import '../../ai/logic/extract.dart';

export '../../ai/logic/extract.dart' show Line, TimedLine;

/// How many clips one answer reads (each needs its transcript and text).
const maxClips = 20;

/// A clip's words.
class ClipText {
  const ClipText({
    required this.asset,
    this.said = const [],
    this.shown = const [],
    this.tags = const [],
    this.lines = const [],
    this.plain = '',
    this.source = '',
  });

  final CloudAsset asset;

  /// What is said, line by line.
  final List<TimedLine> said;

  /// What is written in the picture.
  final List<TimedLine> shown;
  final List<String> tags;

  /// Said, else shown: the lines key moments and topics come from.
  final List<TimedLine> lines;

  /// All of it as sentences, for key phrases.
  final String plain;

  /// Everything, labelled, for the on-device model.
  final String source;
}

final _sentenceEnd = RegExp(r'[.!?…]$');

/// Everything the clip says and shows, as one text for the models (the web's `clipSource`).
String clipSource({
  String? title,
  String? description,
  List<TimedLine> transcript = const [],
  List<String> onScreen = const [],
  List<String> markers = const [],
  List<String> metadata = const [],
  int max = 24000,
}) {
  final text = [
    if (title?.isNotEmpty ?? false) 'Title: $title',
    if (description?.isNotEmpty ?? false) 'Description: $description',
    if (markers.isNotEmpty) 'Markers: ${markers.join('; ')}',
    if (onScreen.isNotEmpty) 'Text on screen: ${onScreen.toSet().join('; ')}',
    if (metadata.isNotEmpty) 'Details: ${metadata.join('; ')}',
    if (transcript.isNotEmpty) 'What is said: ${transcript.map((s) => s.text.trim()).join(' ')}',
  ].join('\n');
  return text.length > max ? text.substring(0, max) : text;
}

/// A clip's words from what was loaded: what is said, what is shown, its markers
/// (`name: description`) and tags.
ClipText clipTextOf(
  CloudAsset asset, {
  List<TimedLine> said = const [],
  List<TimedLine> shown = const [],
  List<({String name, String description})> marks = const [],
  List<String> tags = const [],
}) {
  final markers = [
    for (final m in marks) [m.name, m.description].where((x) => x.isNotEmpty).join(': '),
  ];
  final plain = [
    ...said.map((x) => x.text),
    ...shown.map((x) => x.text),
    ...markers,
  ].map((x) => x.trim()).where((x) => x.isNotEmpty).map((x) => _sentenceEnd.hasMatch(x) ? x : '$x.').join(' ');
  return ClipText(
    asset: asset,
    said: said,
    shown: shown,
    tags: tags,
    lines: said.isNotEmpty ? said : shown,
    plain: plain,
    source: clipSource(
      title: asset.name,
      description: asset.description,
      transcript: said,
      onScreen: [for (final x in shown) x.text],
      markers: markers,
      metadata: tags.isNotEmpty ? ['Tags: ${tags.join(', ')}'] : const [],
    ),
  );
}

/// Enough words for a summary or suggestions that say more than the file name.
bool hasWords(ClipText c) => c.plain.length >= 80;

/// The key lines of a clip (each playable), and a short paragraph made of them.
({List<Line> moments, String text}) instantSummary(ClipText c, [int count = 4]) {
  final moments = keyMoments(c.lines, count);
  return (moments: moments, text: describeFrom(moments));
}

/// Tags from the clip's own words that it does not have yet.
List<String> instantTags(ClipText c, [int count = 8]) {
  final have = {for (final x in c.tags) x.toLowerCase()};
  return keyPhrases(
    c.plain,
    count: count + have.length,
  ).where((x) => !have.contains(x.toLowerCase())).take(count).toList();
}

List<String> instantTitles(ClipText c) => titleIdeas(c.plain, 3);

String instantDescription(ClipText c) => describeFrom(keyMoments(c.lines, 3));

/// Markers at the clip's topics (chapters), or at its key lines.
List<TimedLine> chapterPoints(ClipText c, bool key) {
  if (key) return [for (final m in keyMoments(c.lines, 5)) TimedLine(text: m.text, start: m.start, end: m.start)];
  return [
    for (final s in topicSections(c.lines, max: 8))
      TimedLine(
        text: s.title,
        start: s.start < c.lines.length ? c.lines[s.start].start : 0,
        end: s.start < c.lines.length ? c.lines[s.start].start : 0,
      ),
  ];
}
