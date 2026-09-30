import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../domain/repositories/model_repository.dart';

class DownloadException implements Exception {
  const DownloadException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Streams a file to disk with resume support (HTTP Range) and optional
/// SHA-256 verification. The HTTP client is injectable for tests.
class ModelDownloader {
  ModelDownloader({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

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
    var existing = await partial.exists() ? await partial.length() : 0;

    final request = http.Request('GET', url);
    if (existing > 0) request.headers['Range'] = 'bytes=$existing-';
    final response = await _client.send(request);
    if (response.statusCode == 200) {
      existing = 0; // server ignored the range: start over
    } else if (response.statusCode != 206) {
      throw DownloadException('Download failed (HTTP ${response.statusCode}) for $url');
    }
    final total = response.contentLength == null ? 0 : response.contentLength! + existing;
    final sink = partial.openWrite(mode: existing > 0 ? FileMode.append : FileMode.write);
    var received = existing;
    try {
      await for (final chunk in response.stream) {
        if (cancel?.isCancelled ?? false) throw const DownloadException('cancelled');
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
    } finally {
      await sink.close();
    }

    await verifyAndPlace(partial, target, expectedSha256);
  }

  /// Checks the downloaded [partial] file against [expectedSha256] (when given) and moves
  /// it to [target]; a mismatch deletes it.
  Future<void> verifyAndPlace(File partial, File target, String? expectedSha256) async {
    if (expectedSha256 != null && expectedSha256.isNotEmpty) {
      final digest = await sha256.bind(partial.openRead()).first;
      if (digest.toString() != expectedSha256.toLowerCase()) {
        await partial.delete();
        throw DownloadException('Checksum mismatch for ${target.uri.pathSegments.last}');
      }
    }
    if (await target.exists()) await target.delete();
    await partial.rename(target.path);
  }

  void close() => _client.close();
}
