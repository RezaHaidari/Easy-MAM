import 'dart:ffi';
import 'dart:io';

/// Locates and opens the native `emai` library.
///
/// Resolution order: [overridePath], the `EMAI_LIBRARY_PATH` environment
/// variable, then the platform's bundled location.
class EmaiLibrary {
  EmaiLibrary._();

  /// Set before creating an engine to load the library from a custom path.
  static String? overridePath;

  static String get defaultFileName {
    if (Platform.isWindows) return 'emai.dll';
    if (Platform.isMacOS) return 'libemai.dylib';
    if (Platform.isIOS) return 'emai.framework/emai';
    return 'libemai.so';
  }

  static List<String> candidates() {
    final list = <String>[];
    final override = overridePath ?? Platform.environment['EMAI_LIBRARY_PATH'];
    if (override != null && override.isNotEmpty) list.add(override);
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    if (Platform.isMacOS) {
      list.addAll(['@rpath/libemai.dylib', '$exeDir/../Frameworks/libemai.dylib', 'libemai.dylib']);
    } else if (Platform.isIOS) {
      // Embedded by CocoaPods from ios/Frameworks/emai.xcframework.
      list.addAll(['emai.framework/emai', '$exeDir/Frameworks/emai.framework/emai']);
    } else if (Platform.isLinux) {
      list.addAll(['libemai.so', '$exeDir/lib/libemai.so']);
    } else {
      list.addAll(['emai.dll', '$exeDir\\emai.dll']);
    }
    return list;
  }

  /// Opens the library, returning the handle and the path that worked.
  static (DynamicLibrary, String) open() {
    final errors = <String>[];
    for (final path in candidates()) {
      try {
        return (DynamicLibrary.open(path), path);
      } on ArgumentError catch (e) {
        errors.add('$path: ${e.message}');
      }
    }
    throw StateError('Could not load the emai native library.\n${errors.join('\n')}');
  }
}
