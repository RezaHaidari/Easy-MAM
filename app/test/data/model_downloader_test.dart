import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:easy_mam/data/download/model_downloader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('dl'));
  tearDown(() => dir.deleteSync(recursive: true));

  final payload = utf8.encode('model-bytes-0123456789');

  MockClient server() => MockClient.streaming((request, body) async {
    final range = request.headers['range'];
    if (range != null) {
      final from = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      return http.StreamedResponse(Stream.value(payload.sublist(from)), 206, contentLength: payload.length - from);
    }
    return http.StreamedResponse(Stream.value(payload), 200, contentLength: payload.length);
  });

  test('downloads, verifies the checksum and reports progress', () async {
    final target = File('${dir.path}/m.bin');
    final progress = <int>[];
    await ModelDownloader(client: server()).download(
      Uri.parse('https://x/m.bin'),
      target,
      expectedSha256: sha256.convert(payload).toString(),
      onProgress: (r, t) => progress.add(r),
    );
    expect(target.readAsBytesSync(), payload);
    expect(progress.last, payload.length);
  });

  test('resumes a partial download with a Range request', () async {
    final target = File('${dir.path}/m.bin');
    File('${target.path}.part').writeAsBytesSync(payload.sublist(0, 5));
    await ModelDownloader(client: server()).download(Uri.parse('https://x/m.bin'), target);
    expect(target.readAsBytesSync(), payload);
  });

  test('rejects a checksum mismatch', () async {
    final target = File('${dir.path}/m.bin');
    await expectLater(
      ModelDownloader(client: server()).download(Uri.parse('https://x/m.bin'), target, expectedSha256: 'deadbeef'),
      throwsA(isA<DownloadException>()),
    );
    expect(target.existsSync(), isFalse);
  });
}
