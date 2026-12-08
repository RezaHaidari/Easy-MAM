/// Which media types a metadata group is for: a document has no "Director", a photo no "Audio
/// channels" (the web's `lib/metadata-scope.ts`). The API keeps no such setting, so it lives at
/// the end of the group's name, readable in any client: "Production [Video, Audio]". The app
/// shows the name without it. A server that sends `media_types` on the group wins over the name.
///
/// The scopes are the groups of `shared/ui/results/type_groups.dart`, in the same order.
enum MediaScope {
  video('Video', ['video', 'videos'], ['Video']),
  image('Photo', ['photo', 'photos', 'image', 'images', 'picture', 'pictures'], ['Image']),
  audio('Audio', ['audio'], ['Audio']),
  document('Document', ['document', 'documents', 'doc', 'docs'], ['Document']),
  graphics('Graphics', ['graphics', 'graphic'], ['CG_Item', 'VGX', 'VMY']),
  caption('Caption', ['caption', 'captions', 'subtitle', 'subtitles'], ['Subtitle', 'Closed_Caption']),
  file('Other', ['other', 'others', 'file', 'files'], ['File', 'Bin']);

  const MediaScope(this.tag, this.reads, this.types);

  /// The word written in the group name.
  final String tag;

  /// The words also read back (any case).
  final List<String> reads;

  /// The server's asset types (`type`) of the scope.
  final List<String> types;
}

final _wordToScope = {
  for (final s in MediaScope.values)
    for (final w in s.reads) w: s,
};
final _tag = RegExp(r'\s*\[([^\][]+)\]\s*$');

MediaScope? _scopeOfWord(String x) =>
    _wordToScope[x.trim().toLowerCase()] ?? MediaScope.values.where((s) => s.name == x).firstOrNull;

/// Sorted, distinct, and `null` when it means every type (or none was set).
List<MediaScope>? _normal(Iterable<String>? types) {
  if (types == null) return null;
  final set = <MediaScope>{for (final x in types) ?_scopeOfWord(x)};
  if (set.isEmpty || set.length == MediaScope.values.length) return null;
  return [for (final s in MediaScope.values) if (set.contains(s)) s];
}

/// "Production [Video, Audio]" → label "Production", types video + audio. Brackets holding a
/// word that is not a media type are part of the name ("Rights [EU]"). `types: null` = every
/// type. [serverTypes] (the group's `media_types`, when the server keeps them) win over the tag.
({String label, List<MediaScope>? types}) parseGroupName(String name, [List<String>? serverTypes]) {
  final m = _tag.firstMatch(name);
  final words = m == null
      ? const <String>[]
      : [
          for (final w in m[1]!.split(RegExp('[,;/|]')))
            if (w.trim().isNotEmpty) w.trim(),
        ];
  final tagged = m != null && words.isNotEmpty && words.every((w) => _wordToScope.containsKey(w.toLowerCase()));
  final cut = tagged ? name.substring(0, m.start).trim() : '';
  final label = tagged ? (cut.isEmpty ? name : cut) : name;
  if (serverTypes != null) return (label: label, types: _normal(serverTypes));
  return (label: label, types: tagged ? _normal(words) : null);
}

/// The name to save: the label, plus the tag unless the group is for every type.
String formatGroupName(String label, List<MediaScope>? types) {
  final clean = parseGroupName(label.trim()).label;
  final n = _normal(types?.map((s) => s.name));
  return n == null ? clean : '$clean [${n.map((s) => s.tag).join(', ')}]';
}

/// The scope of an asset type (unknown types, and none, are other files).
MediaScope scopeOf(String? type) =>
    MediaScope.values.where((s) => s.types.contains(type ?? 'File')).firstOrNull ?? MediaScope.file;

/// A group with no types set is for every asset.
bool groupApplies(List<MediaScope>? types, String? type) => types == null || types.contains(scopeOf(type));

/// How many assets of each scope, in the usual order: "12 videos, 3 photos".
List<({MediaScope scope, int n})> countByScope(Iterable<String?> types) {
  final n = <MediaScope, int>{};
  for (final type in types) {
    n.update(scopeOf(type), (v) => v + 1, ifAbsent: () => 1);
  }
  return [
    for (final s in MediaScope.values)
      if (n[s] case final count?) (scope: s, n: count),
  ];
}
