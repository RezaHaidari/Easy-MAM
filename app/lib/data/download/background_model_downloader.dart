import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';

import '../../domain/repositories/model_repository.dart';
import 'model_downloader.dart';

/// Phones and tablets: model files come through the system's background transfers
/// (URLSession on iOS), which keep going while the app is in the background or suspended;
/// multi-gigabyte models take a while. Checksums and the staged install work as on desktops.
class BackgroundModelDownloader extends ModelDownloader {
  BackgroundModelDownloader({required this.allowCellular});

  /// Whether mobile data may be used (a setting; Wi-Fi only by default).
  final bool Function() allowCellular;

  @override
  Future<void> download(
    Uri url,
    File target, {
    String? expectedSha256,
    int? expectedBytes,
    void Function(int received, int total)? onProgress,
    CancelSignal? cancel,
  }) async {
    final partial = File('${target.path}.part');
    await partial.parent.create(recursive: true);
    final (baseDirectory, directory, filename) = await Task.split(filePath: partial.path);
    final task = DownloadTask(
      url: url.toString(),
      baseDirectory: baseDirectory,
      directory: directory,
      filename: filename,
      updates: Updates.statusAndProgress,
      requiresWiFi: !allowCellular(),
      retries: 5,
      allowPause: true, // resumes after network changes instead of starting over
    );
    // Progress needs the size: from the catalog, else asked from the server (HEAD).
    var total = expectedBytes ?? 0;
    if (total <= 0) {
      try {
        total = await task.expectedFileSize();
      } catch (_) {
        total = 0; // unknown: progress shows once the file is done
      }
    }
    final watch = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (cancel?.isCancelled ?? false) unawaited(FileDownloader().cancelTaskWithId(task.taskId));
    });
    final TaskStatusUpdate result;
    try {
      result = await FileDownloader().download(
        task,
        onProgress: (f) {
          if (f >= 0 && total > 0) onProgress?.call((f * total).round(), total);
        },
      );
    } finally {
      watch.cancel();
    }
    switch (result.status) {
      case TaskStatus.complete:
        break;
      case TaskStatus.canceled:
        throw const DownloadException('cancelled');
      case TaskStatus.notFound:
        throw DownloadException('Download failed (HTTP 404) for $url');
      default:
        throw DownloadException(
          'Download failed for $url: ${result.exception?.description ?? result.status.name}'
          '${result.responseStatusCode != null ? ' (HTTP ${result.responseStatusCode})' : ''}',
        );
    }
    await verifyAndPlace(partial, target, expectedSha256);
  }
}
