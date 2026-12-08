import 'dart:io';
import 'dart:typed_data';

import 'package:easy_mam/data/player/pcm_peak_meter.dart';
import 'package:easy_mam/domain/services/media_player.dart';
import 'package:easy_mam/shared/player/audio_meter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  test('the display captures peaks between paints and clips from -0.5 dBFS, as the web', () {
    final channel = PeakMeterChannel();
    channel.add(-0.51);
    channel.add(-30);
    channel.advance(Duration.zero);
    expect(channel.level, -0.51);
    expect(channel.hold, -0.51);
    expect(channel.clipped, isFalse);
    channel.add(0);
    channel.add(double.negativeInfinity);
    channel.advance(const Duration(milliseconds: 16));
    expect(channel.level, 0);
    expect(channel.clipped, isTrue);
    channel.advance(const Duration(milliseconds: 2016));
    expect(channel.clipped, isFalse);
    expect(channel.hold, -40);
  });

  test('release uses elapsed time at both 30 and 120 fps', () {
    for (final hz in [30, 120]) {
      final channel = PeakMeterChannel();
      channel.add(-6);
      channel.advance(Duration.zero);
      channel.add(double.negativeInfinity);
      for (var frame = 1; frame <= hz; frame++) {
        channel.advance(Duration(microseconds: (1000000 * frame / hz).round()));
      }
      expect(channel.level, closeTo(-26, 1e-8));
      expect(channel.hold, -6);
    }
  });

  test('a channel rests once its bar, hold and lamp have fallen and no reading comes', () {
    final channel = PeakMeterChannel();
    expect(channel.idleAt(Duration.zero), isTrue);
    channel.add(0);
    expect(channel.idleAt(Duration.zero), isFalse);
    channel.advance(Duration.zero);
    expect(channel.idleAt(Duration.zero), isFalse);
    for (var ms = 16; ms <= 3200; ms += 16) {
      channel.advance(Duration(milliseconds: ms));
    }
    expect(channel.idleAt(const Duration(milliseconds: 3200)), isTrue);
    channel.add(double.negativeInfinity);
    expect(channel.idleAt(const Duration(milliseconds: 3216)), isFalse);
  });

  final library = Platform.environment['TEST_MPV_LIBRARY'];
  group('native selected-track peak measurement', () {
    setUpAll(() => MediaKit.ensureInitialized(libmpv: library));

    test('a 44.1 kHz single-sample pulse appears only in its played interval', () async {
      const rate = 44100;
      final meter = await _source(rate, 2, 10, (frame, ch) {
        if (ch == 0 && frame == 1235) return -1; // 28.005 ms, between old poll bins.
        if (ch == 1 && frame == 1236) return 1e-6;
        if (ch == 0 && frame == 8 * rate - 1) return -0.5;
        if (ch == 1 && frame == 8 * rate) return 0.25;
        return 0;
      });
      Future<AudioLevels> read(int from, int to) => _read(meter, from, to, 10);
      final before = await read(0, 28004);
      expect(before.left, double.negativeInfinity);
      final pulse = await read(28004, 28005);
      expect(pulse.left, 0);
      expect(pulse.right, double.negativeInfinity);
      final after = await read(28005, 33000);
      expect(after.left, double.negativeInfinity);
      expect(after.right, closeTo(-120, 0.00001));

      final edge = await read(7999970, 8000020);
      expect(edge.left, closeTo(-6.020599913, 0.00001));
      expect(edge.right, closeTo(-12.041199827, 0.00001));
      final right = await read(8000000, 8033000);
      expect(right.left, double.negativeInfinity);
      expect(right.right, closeTo(-12.041199827, 0.00001));
      final back = await read(0, 33000);
      expect(back.left, 0);
    });

    test('96 kHz mono is measured at source level on both sides', () async {
      final meter = await _source(96000, 1, 1, (i, _) => i == 48000 ? -0.125 : 0);
      final peak = await _read(meter, 500000, 500010, 1);
      expect(peak.left, closeTo(-18.06179974, 0.00001));
      expect(peak.right, peak.left);
    });
  }, skip: library == null ? 'Set TEST_MPV_LIBRARY to the playback build to exercise native PCM metering.' : false);
}

Future<PcmPeakMeter> _source(int rate, int channels, int seconds, double Function(int, int) sample) async {
  final dir = await Directory.systemTemp.createTemp('easy-mam-meter-test-');
  addTearDown(() => dir.delete(recursive: true));
  final size = rate * seconds * channels * 4;
  final wav = ByteData(44 + size);
  void tag(int offset, String value) => wav.buffer.asUint8List().setAll(offset, value.codeUnits);
  void u16(int at, int value) => wav.setUint16(at, value, Endian.little);
  void u32(int at, int value) => wav.setUint32(at, value, Endian.little);
  tag(0, 'RIFF');
  u32(4, size + 36);
  tag(8, 'WAVEfmt ');
  u32(16, 16);
  u16(20, 3);
  u16(22, channels);
  u32(24, rate);
  u32(28, rate * channels * 4);
  u16(32, channels * 4);
  u16(34, 32);
  tag(36, 'data');
  u32(40, size);
  for (var i = 0; i < rate * seconds; i++) {
    for (var ch = 0; ch < channels; ch++) {
      wav.setFloat32(44 + 4 * (i * channels + ch), sample(i, ch), Endian.little);
    }
  }
  final file = await File('${dir.path}/reference.wav').writeAsBytes(wav.buffer.asUint8List());
  final meter = PcmPeakMeter(Media(file.uri.toString()), 'auto');
  addTearDown(meter.close);
  return meter;
}

Future<AudioLevels> _read(PcmPeakMeter meter, int from, int to, int seconds) async {
  final timeout = DateTime.now().add(const Duration(seconds: 8));
  do {
    final levels = meter.between(Duration(microseconds: from), Duration(microseconds: to), Duration(seconds: seconds));
    if (levels != null) return levels;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  } while (DateTime.now().isBefore(timeout));
  fail('No samples for [$from, $to) µs');
}
