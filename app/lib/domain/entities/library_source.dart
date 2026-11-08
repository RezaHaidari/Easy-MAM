import '../../core/json.dart';

/// What a watched source is.
enum SourceKind {
  /// The device's Photos library (iOS).
  photos,

  /// A folder and its subfolders.
  folder,

  /// Every photo and video on this Mac (found with Spotlight).
  everything,
}

/// Somewhere the library keeps up with by itself: new photos and videos there are added
/// and analysed, deleted ones leave the library. Files stay where they are.
class LibrarySource {
  const LibrarySource({
    required this.id,
    required this.kind,
    required this.name,
    required this.addedAt,
    this.path,
    this.token,
    this.excluded = const {},
    this.autoUpload = false,
  });

  factory LibrarySource.fromJson(JsonMap j) => LibrarySource(
    id: j['id'] as String? ?? '',
    kind: SourceKind.values.asNameMap()[j['kind']] ?? SourceKind.folder,
    name: j['name'] as String? ?? '',
    path: asStringOrNull(j['path']),
    addedAt: DateTime.tryParse(j['added_at'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    token: asStringOrNull(j['token']),
    excluded: {
      for (final e in asJsonList(j['excluded']))
        if (e is String) e,
    },
    autoUpload: j['auto_upload'] == true,
  );

  final String id;
  final SourceKind kind;

  /// Folder name ("Holiday 2025"); empty for the Photos library and "everything".
  final String name;

  /// The folder (kind [SourceKind.folder]).
  final String? path;
  final DateTime addedAt;

  /// Where the Photos library was last read up to (its change token).
  final String? token;

  /// Items the user removed from the library: not added again (paths or Photos ids).
  final Set<String> excluded;

  /// Its files are also uploaded to Easy MAM Cloud, into a folder of its name (watched
  /// folders; off unless turned on).
  final bool autoUpload;

  LibrarySource copyWith({String? path, String? Function()? token, Set<String>? excluded, bool? autoUpload}) =>
      LibrarySource(
        id: id,
        kind: kind,
        name: name,
        addedAt: addedAt,
        path: path ?? this.path,
        token: token != null ? token() : this.token,
        excluded: excluded ?? this.excluded,
        autoUpload: autoUpload ?? this.autoUpload,
      );

  JsonMap toJson() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    if (path != null) 'path': path,
    'added_at': addedAt.toIso8601String(),
    if (token != null) 'token': token,
    if (excluded.isNotEmpty) 'excluded': excluded.toList(),
    if (autoUpload) 'auto_upload': true,
  };
}
