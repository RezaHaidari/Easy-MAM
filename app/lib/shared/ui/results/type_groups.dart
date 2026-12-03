import '../../../l10n/app_localizations.dart';

/// Media types as people sort them: video, photos, audio, documents, then the rest (the web's
/// `lib/media/type-groups.ts`).
///
/// API: [typeGroups], [typeGroupOf] (`'Video'` → its index), [groupByMediaType] (a list put
/// under each other by group, with where each group's run starts).
class TypeGroup {
  const TypeGroup(this.id, this.types);
  final String id;

  /// The server's asset types (`type`) in the group.
  final List<String> types;

  String label(AppLocalizations l) => switch (id) {
    'video' => l.searchTabVideo,
    'image' => l.searchPhotos,
    'audio' => l.searchTabAudio,
    'document' => l.searchTabDocuments,
    'graphics' => l.searchTabGraphics,
    'caption' => l.searchTabCaptions,
    _ => l.typeGroupOtherFiles,
  };
}

const typeGroups = [
  TypeGroup('video', ['Video']),
  TypeGroup('image', ['Image']),
  TypeGroup('audio', ['Audio']),
  TypeGroup('document', ['Document']),
  TypeGroup('graphics', ['CG_Item', 'VGX', 'VMY']),
  TypeGroup('caption', ['Subtitle', 'Closed_Caption']),
  TypeGroup('file', ['File', 'Bin']),
];

/// The index in [typeGroups] of a media type (unknown types are "Other files").
int typeGroupOf(String? type) {
  final i = typeGroups.indexWhere((g) => g.types.contains(type ?? 'File'));
  return i < 0 ? typeGroups.length - 1 : i;
}

/// A run of items of one group: [start] is the index of its first item.
typedef TypeRun = ({int group, int start, int count});

/// "Group by media type": the items by group, each group in the order it had (the chosen sort
/// holds inside a group), and where each group's run starts. [typeOf] reads an item's type.
({List<T> items, List<TypeRun> runs}) groupByMediaType<T>(List<T> list, String? Function(T item) typeOf) {
  final buckets = [for (final _ in typeGroups) <T>[]];
  for (final a in list) {
    buckets[typeGroupOf(typeOf(a))].add(a);
  }
  final runs = <TypeRun>[];
  var start = 0;
  for (final (group, b) in buckets.indexed) {
    if (b.isNotEmpty) runs.add((group: group, start: start, count: b.length));
    start += b.length;
  }
  return (items: [for (final b in buckets) ...b], runs: runs);
}
