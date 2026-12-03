import '../../data/cloud/cloud_models.dart';

/// The web's `lib/bulk/edit-plan.ts` and `lib/tags.ts`: what a batch rename and a batch tag
/// change will do, worked out before anything is sent.
///
/// Batch rename by pattern: tokens are replaced per asset, in the order shown.
///   {name}  the current name
///   {n}     a running number (start and zero padding chosen by the user)
///   {date}  the day the file was added, YYYY-MM-DD
///   {type}  video, image, audio, document…
const renameTokens = ['{name}', '{n}', '{date}', '{type}'];

/// What renaming needs to know of an asset.
class RenameItem {
  const RenameItem({required this.id, required this.name, this.created, this.type = ''});

  factory RenameItem.of(CloudAsset a) => RenameItem(
    id: a.id,
    name: a.name,
    created: a.created,
    type: switch (a.raw['type']) {
      final String t when t.isNotEmpty => t,
      _ => switch (a.kind) {
        CloudMediaKind.video => 'Video',
        CloudMediaKind.image => 'Image',
        CloudMediaKind.audio => 'Audio',
        CloudMediaKind.other => 'Document',
      },
    },
  );

  final int id;
  final String name;
  final DateTime? created;

  /// The server's type (`Video`, `CG_Item` …).
  final String type;
}

class Renamed {
  Renamed({required this.id, required this.from, required this.to, required this.unchanged, required this.empty});

  final int id;
  final String from;
  final String to;
  bool duplicate = false;
  final bool unchanged;
  final bool empty;
}

String _pad2(int n) => '$n'.padLeft(2, '0');

String _ymd(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  return '${l.year}-${_pad2(l.month)}-${_pad2(l.day)}';
}

final _badChars = RegExp(r'[\\/:*?"<>|\x00-\x1f]');
final _spaces = RegExp(r'\s+');

/// Characters no file system accepts, and spaces at the ends.
String cleanName(String s) => s.replaceAll(_badChars, '').replaceAll(_spaces, ' ').trim();

List<Renamed> renamePreview(List<RenameItem> assets, String pattern, {int start = 1, int padding = 3}) {
  final out = [
    for (final (i, a) in assets.indexed)
      () {
        final to = cleanName(
          pattern
              .replaceAll('{name}', a.name)
              .replaceAll('{n}', '${start + i}'.padLeft(padding < 0 ? 0 : padding, '0'))
              .replaceAll('{date}', _ymd(a.created))
              .replaceAll('{type}', a.type.toLowerCase().replaceFirst('_', ' ')),
        );
        return Renamed(id: a.id, from: a.name, to: to, unchanged: to == a.name, empty: to.isEmpty);
      }(),
  ];
  final counts = <String, int>{};
  for (final r in out) {
    counts.update(r.to.toLowerCase(), (n) => n + 1, ifAbsent: () => 1);
  }
  for (final r in out) {
    r.duplicate = !r.empty && (counts[r.to.toLowerCase()] ?? 0) > 1;
  }
  return out;
}

/// Tags to add and remove on one asset, given what it has (case-insensitive, nothing twice).
({List<String> add, List<CloudTag> remove}) tagChanges(List<CloudTag> current, List<String> add, List<String> remove) {
  final has = {for (final x in current) x.value.toLowerCase()};
  final removing = {for (final x in remove) x.toLowerCase()};
  return (
    add: [
      for (final x in add)
        if (!has.contains(x.toLowerCase()) && !removing.contains(x.toLowerCase())) x,
    ],
    remove: [
      for (final x in current)
        if (removing.contains(x.value.toLowerCase())) x,
    ],
  );
}

/// Tags typed into the tag box: "news, sport, News" → ["news", "sport"]. Comma-separated,
/// trimmed, at least two characters, and none twice (ignoring case, including tags the asset
/// already has), as the previous UI accepted them.
({List<String> tags, List<String> skipped}) parseTags(String input, [List<String> existing = const []]) {
  final seen = {for (final t in existing) t.trim().toLowerCase()};
  final tags = <String>[];
  final skipped = <String>[];
  for (final raw in input.split(',')) {
    final tag = raw.trim();
    if (tag.isEmpty) continue;
    final key = tag.toLowerCase();
    if (tag.length < 2 || seen.contains(key)) {
      skipped.add(tag);
      continue;
    }
    seen.add(key);
    tags.add(tag);
  }
  return (tags: tags, skipped: skipped);
}
