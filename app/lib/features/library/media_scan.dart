import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'media_files.dart' show convertedImageExtensions;

const videoExtensions = {
  'mp4', 'mov', 'mkv', 'avi', 'webm', 'm4v', 'mpg', 'mpeg', 'wmv', 'flv', 'ts', 'mts', 'm2ts', '3gp', 'ogv', //
};

/// Images the engine reads, and photo formats converted for it (HEIC, RAW …).
const imageExtensions = {'jpg', 'jpeg', 'png', 'webp', 'tif', 'tiff', 'bmp', 'gif', ...convertedImageExtensions};

String _extension(String path) => p.extension(path).replaceFirst('.', '').toLowerCase();

bool isVideoPath(String path) => videoExtensions.contains(_extension(path));
bool isImagePath(String path) => imageExtensions.contains(_extension(path));
bool isMediaPath(String path) => isVideoPath(path) || isImagePath(path);

/// Folders never worth looking into: other apps' data, developer trees (node_modules
/// alone can hold hundreds of thousands of `.ts` TypeScript files), caches and packages.
const _skippedFolders = {
  'node_modules', 'bower_components', '.git', '.svn', '.hg', 'Pods', 'DerivedData', 'build', '.build', '.gradle', //
  '.dart_tool', '.pub-cache', 'venv', '.venv', '__pycache__', 'site-packages', '.tox', 'vendor', 'target', //
  '.cargo', '.rustup', '.npm', '.yarn', '.cache', 'Caches', 'cache', 'tmp', 'temp', '.Trash', '.Trashes', //
  '.Spotlight-V100', '.fseventsd', '.DocumentRevisions-V100', 'System Volume Information', r'$RECYCLE.BIN', //
};

/// Packages that look like folders but belong to an app.
const _skippedSuffixes = {
  '.app', '.bundle', '.framework', '.plugin', '.kext', '.xcassets', '.xcodeproj', '.xcworkspace', '.photoslibrary', //
  '.lproj', '.appex', '.dSYM', '.pkg', '.docset', '.fcpbundle', '.imovielibrary', '.tvlibrary', '.musiclibrary', //
};

/// How a source is read.
class ScanRules {
  const ScanRules({this.everything = false, this.ownData});

  /// Every photo and video of a whole home folder: also skips the home's Library and
  /// small images (icons, artwork of apps and websites), which are not the user's media.
  final bool everything;

  /// The app's own data folder (never scanned).
  final String? ownData;

  static const minImageBytes = 24 * 1024;
  static const minVideoBytes = 64 * 1024;

  bool skipsFolder(String path, String name, {required bool top}) {
    if (name.startsWith('.') || _skippedFolders.contains(name)) return true;
    for (final s in _skippedSuffixes) {
      if (name.endsWith(s)) return true;
    }
    if (everything && top && (name == 'Library' || name == 'Applications' || name == 'AppData')) return true;
    final own = ownData;
    return own != null && (path == own || p.isWithin(own, path));
  }

  /// Whether a change at [path] under the watched folder [root] can concern the library:
  /// not inside a folder scans skip, and a photo, a video or (no extension) maybe a folder.
  /// A whole home folder changes all the time (caches, downloads in progress, app data):
  /// everything else is dropped as it arrives, before any file is looked at.
  bool watches(String root, String path) {
    if (!p.isWithin(root, path)) return false;
    final parts = p.split(p.relative(path, from: root));
    var current = root;
    for (final (i, part) in parts.indexed) {
      if (part.startsWith('.')) return false;
      current = p.join(current, part);
      if (i < parts.length - 1 && skipsFolder(current, part, top: i == 0)) return false;
    }
    return p.extension(path).isEmpty || isMediaPath(path);
  }
}

/// A media file found by a scan.
class ScannedFile {
  const ScannedFile(this.path, this.size, this.modified);
  final String path;
  final int size;
  final int modified; // ms since epoch
}

/// Every photo and video under [root]: depth first, never entering skipped folders or
/// following links. Files whose name says video but whose bytes do not (TypeScript `.ts`)
/// are left out. Meant for a background isolate.
List<ScannedFile> scanFolder(String root, ScanRules rules) {
  final out = <ScannedFile>[];
  final stack = <(String, bool)>[(root, true)];
  while (stack.isNotEmpty) {
    final (dir, top) = stack.removeLast();
    List<FileSystemEntity> entries;
    try {
      entries = Directory(dir).listSync(followLinks: false);
    } on FileSystemException {
      continue; // unreadable: skip it
    }
    for (final e in entries) {
      final name = p.basename(e.path);
      if (e is Directory) {
        if (!rules.skipsFolder(e.path, name, top: top && dir == root)) stack.add((e.path, false));
        continue;
      }
      if (e is! File || name.startsWith('.')) continue;
      final file = acceptMedia(e.path, rules);
      if (file != null) out.add(file);
    }
  }
  return out;
}

/// [path] as a media file when it is one the library takes (see [scanFolder]).
ScannedFile? acceptMedia(String path, ScanRules rules) {
  final video = isVideoPath(path);
  if (!video && !isImagePath(path)) return null;
  FileStat stat;
  try {
    stat = File(path).statSync();
  } on FileSystemException {
    return null;
  }
  if (stat.type != FileSystemEntityType.file) return null;
  if (rules.everything && stat.size < (video ? ScanRules.minVideoBytes : ScanRules.minImageBytes)) return null;
  if (video && _ambiguous.contains(_extension(path)) && !_looksLikeTransportStream(path)) return null;
  return ScannedFile(path, stat.size, stat.modified.millisecondsSinceEpoch);
}

/// Extensions shared with other kinds of files (`.ts` is also TypeScript).
const _ambiguous = {'ts', 'mts', 'm2ts'};

/// MPEG transport streams start with the sync byte 0x47 (every 188 bytes; 192-byte
/// packets of M2TS/AVCHD carry a 4-byte time code before it).
bool _looksLikeTransportStream(String path) {
  RandomAccessFile? f;
  try {
    f = File(path).openSync();
    final head = f.readSync(392);
    bool syncAt(int offset, int stride) =>
        head.length > offset + stride && head[offset] == 0x47 && head[offset + stride] == 0x47;
    return syncAt(0, 188) || syncAt(4, 192);
  } on FileSystemException {
    return false;
  } finally {
    f?.closeSync();
  }
}

/// For tests: a fake transport-stream header.
Uint8List transportStreamHeader() {
  final b = Uint8List(400);
  b[0] = 0x47;
  b[188] = 0x47;
  b[376] = 0x47;
  return b;
}
