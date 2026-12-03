// Files attached to Ask requests ("find clips like this one"), as the web's lib/ask/media.ts. A
// file is kept in memory for this run only, never stored; the request keeps its name and a small
// preview, so an older topic shows what it searched with and asks for the file again to search
// once more. Making the preview (`makeThumb`) is the app's: it needs a decoder.

import 'json.dart';

enum AskMediaKind {
  image,
  video,
  audio;

  static AskMediaKind? byId(String? id) => values.where((k) => k.name == id).firstOrNull;
}

/// A file a request searched with.
class AskMedia with JsonValue {
  const AskMedia({required this.ref, required this.name, required this.kind, required this.size, this.thumb});

  factory AskMedia.fromJson(AskJson j) => AskMedia(
    ref: asString(j['ref']) ?? '',
    name: asString(j['name']) ?? '',
    kind: AskMediaKind.byId(asString(j['kind'])) ?? AskMediaKind.image,
    size: asInt(j['size']) ?? 0,
    thumb: asString(j['thumb']),
  );

  /// Key of the file in this run's memory.
  final String ref;
  final String name;
  final AskMediaKind kind;
  final int size;

  /// A small JPEG of the picture (data URL), when there is one.
  final String? thumb;

  @override
  AskJson toJson() => compact({'ref': ref, 'name': name, 'kind': kind.name, 'size': size, 'thumb': thumb});
}

final _files = <String, Object>{};

/// The file kept under [ref] (whatever the app kept: a path, an XFile …), null after a restart.
Object? mediaFile(String ref) => _files[ref];

void rememberFile(String ref, Object file) => _files[ref] = file;

/// Visual search takes up to 20 MB; the fingerprint has no such limit.
const visualLimit = 20 * 1024 * 1024;

final _videoName = RegExp(r'\.(mxf|mov|mkv|mp4|avi)$', caseSensitive: false);
final _audioName = RegExp(r'\.(wav|mp3|aac|m4a)$', caseSensitive: false);
final _imageName = RegExp(r'\.(jpe?g|png|gif|webp|heic|heif|tiff?|bmp|avif)$', caseSensitive: false);

/// What a file is, by its MIME type (as the web) and its name. Without a MIME type, photos are
/// known by their extension too (the web always has a type for them).
AskMediaKind? mediaKind(String name, {String? mimeType}) {
  final type = mimeType ?? '';
  if (type.startsWith('image/') || (mimeType == null && _imageName.hasMatch(name))) return AskMediaKind.image;
  if (type.startsWith('video/') || _videoName.hasMatch(name)) return AskMediaKind.video;
  if (type.startsWith('audio/') || _audioName.hasMatch(name)) return AskMediaKind.audio;
  return null;
}

/// How a file can be searched here: the same footage (fingerprint) and/or what it looks like.
/// [canFingerprint] and [vectorSearch] are what the server offers.
({bool fingerprint, bool visual}) mediaEngines(
  AskMediaKind kind,
  int size, {
  required bool canFingerprint,
  required bool vectorSearch,
}) => (
  fingerprint: kind != AskMediaKind.image && canFingerprint,
  visual: kind != AskMediaKind.audio && size <= visualLimit && vectorSearch,
);

/// Why a file cannot be searched, in words (English, as the web); null when it can.
String? mediaProblem(
  String name,
  int size, {
  String? mimeType,
  required bool canFingerprint,
  required bool vectorSearch,
}) {
  final kind = mediaKind(name, mimeType: mimeType);
  if (kind == null) return 'Attach a photo, a video or an audio file.';
  final e = mediaEngines(kind, size, canFingerprint: canFingerprint, vectorSearch: vectorSearch);
  if (e.fingerprint || e.visual) return null;
  if (kind == AskMediaKind.audio) return 'This server cannot search by sound.';
  if (size > visualLimit && kind != AskMediaKind.image) {
    return 'Videos larger than 20 MB cannot be searched by picture here. Trim it, or attach a still.';
  }
  if (size > visualLimit) return 'Photos larger than 20 MB cannot be searched. Attach a smaller one.';
  return 'This server cannot search by media.';
}

/// "1.2 GB", "34.5 MB", "12 KB" (binary units, as the web).
String formatSize(num bytes) {
  const mb = 1024 * 1024, gb = 1024 * 1024 * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  final kb = ((bytes / 1024) + 0.5).floor();
  return '${kb < 1 ? 1 : kb} KB';
}
