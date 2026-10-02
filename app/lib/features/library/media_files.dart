import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../core/app_paths.dart';
import '../../domain/entities/video_item.dart';
import '../../platform/platform_services.dart';

/// Photo formats the engine does not decode itself; they are converted to JPEG for it.
const convertedImageExtensions = {'heic', 'heif', 'avif', 'dng', 'cr2', 'cr3', 'nef', 'arw', 'raf', 'orf', 'rw2'};

/// The cache key of a Photos item (it has no file to fingerprint).
String photoKey(String assetId) => 'ph-${sha1.convert(assetId.codeUnits).toString().substring(0, 20)}';

final mediaFilesProvider = Provider<MediaFiles>(
  (ref) => MediaFiles(ref.watch(platformServicesProvider), ref.watch(appPathsProvider)),
);

/// A readable file for every library item, for the engine and the viewers: files are
/// used where they are (iCloud Drive files are downloaded first); Photos items are
/// written out from the library, and HEIC or RAW photos converted, into a cache that is
/// trimmed by size (the originals stay where they are).
class MediaFiles {
  MediaFiles(this.platform, this.paths);

  final PlatformServices platform;
  final AppPaths paths;

  /// Size the cache of written-out originals is trimmed to.
  static const cacheLimit = 2 << 30;

  final _pending = <String, Future<String?>>{};

  /// Library items by the cached file written for them (for the Activity page).
  final _items = <String, VideoItem>{};

  /// The item a cached file stands for.
  VideoItem? itemFor(String localPath) => _items[localPath];

  static bool needsConversion(String path) =>
      convertedImageExtensions.contains(p.extension(path).replaceFirst('.', '').toLowerCase());

  /// Whether [v] is read through the cache (a Photos item or a converted photo).
  static bool isCached(VideoItem v) => v.isPhotosAsset || (v.isImage && needsConversion(v.path));

  String _cacheName(VideoItem v) => sha1.convert(v.path.codeUnits).toString().substring(0, 16);

  /// A local file with [v]'s content, or null when it is gone.
  Future<String?> local(VideoItem v) {
    if (!isCached(v)) return _inPlace(v.path);
    final name = _cacheName(v);
    return _pending[name] ??= _cached(v, name)
        .then((path) {
          if (path != null) _items[path] = v;
          return path;
        })
        .whenComplete(() {
          _pending.remove(name); // (a block: returning the removed future would wait on itself)
        });
  }

  /// The file itself; an iCloud Drive file that is only in the cloud is downloaded
  /// first. (A missing file is reported by the engine.)
  Future<String?> _inPlace(String path) async {
    if (!File(path).existsSync()) await platform.ensureLocal(path);
    return path;
  }

  Future<String?> _cached(VideoItem v, String name) async {
    final dir = paths.originalsDir;
    if (dir.existsSync()) {
      for (final f in dir.listSync().whereType<File>()) {
        if (p.basenameWithoutExtension(f.path) == name) {
          f.setLastModifiedSync(DateTime.now()); // recently used: kept when trimming
          return f.path;
        }
      }
    }
    await dir.create(recursive: true);
    String? out;
    if (v.assetId case final id?) {
      out = await platform.materializePhoto(id, directory: dir.path, name: name);
    } else {
      final source = await _inPlace(v.path);
      final target = p.join(dir.path, '$name.jpg');
      if (source != null && await platform.convertImage(source, target)) out = target;
    }
    if (out != null) await trim(keep: out);
    return out;
  }

  /// Drops the least recently used files until the cache fits [cacheLimit].
  Future<void> trim({String? keep}) async {
    final dir = paths.originalsDir;
    if (!dir.existsSync()) return;
    final files = [
      for (final f in dir.listSync().whereType<File>())
        if (f.path != keep) (f, f.statSync()),
    ]..sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var total = files.fold<int>(0, (sum, f) => sum + f.$2.size);
    if (keep != null && File(keep).existsSync()) total += File(keep).lengthSync();
    for (final (f, stat) in files) {
      if (total <= cacheLimit) break;
      try {
        f.deleteSync();
        total -= stat.size;
      } on FileSystemException {
        // in use: try the next one
      }
    }
  }

  /// Forget the cached copy of [v] (it changed or left the library).
  void evict(VideoItem v) {
    final dir = paths.originalsDir;
    if (!dir.existsSync()) return;
    final name = _cacheName(v);
    for (final f in dir.listSync().whereType<File>()) {
      if (p.basenameWithoutExtension(f.path) == name) f.deleteSync();
    }
  }
}

/// A readable file for a library item (by id), for the viewers; null when it is gone.
final localMediaProvider = FutureProvider.autoDispose.family<String?, VideoItem>(
  (ref, item) => ref.watch(mediaFilesProvider).local(item),
);
