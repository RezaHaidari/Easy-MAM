import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';

import '../../domain/services/media_player.dart';

/// Decodes the selected track before playback volume. Each cached window keeps the
/// original sample rate so even a one-sample transient has a defined time and level.
class PcmPeakMeter {
  static const _windowMs = 8000;
  static const _windowUs = _windowMs * 1000;
  final _windows = <int, _PcmWindow>{};
  Player? _reader;
  Directory? _directory;
  bool _closed = false;
  bool _reading = false;
  int _lastFailed = -1;
  DateTime _retryAfter = DateTime.fromMillisecondsSinceEpoch(0);
  final _cancel = Completer<void>();
  final Media media;
  final String track;

  PcmPeakMeter(this.media, this.track);

  void prepare(Duration position, Duration duration) {
    final us = math.max(0, position.inMicroseconds);
    final start = us ~/ _windowUs * _windowMs;
    if (!_windows.containsKey(start)) {
      _request(start);
    } else if (us >= (start + _windowMs - 2000) * 1000 &&
        (duration == Duration.zero || start + _windowMs < duration.inMilliseconds)) {
      _request(start + _windowMs);
    }
  }

  /// Peak over the half-open interval actually played. Null means samples are
  /// unavailable, distinct from a measured interval containing digital silence.
  AudioLevels? between(Duration from, Duration to, Duration duration) {
    final end = duration > Duration.zero ? math.min(to.inMicroseconds, duration.inMicroseconds) : to.inMicroseconds;
    var us = math.max(0, from.inMicroseconds);
    if (us >= end) return null;
    var left = 0.0, right = 0.0;
    while (us < end) {
      final start = us ~/ _windowUs * _windowMs;
      final window = _windows[start];
      if (window == null) {
        _request(start);
        return null;
      }
      final origin = start * 1000;
      final stop = math.min(end, origin + _windowUs);
      final (l, r) = window.peaks(us, stop);
      left = math.max(left, l);
      right = math.max(right, r);
      us = stop;
    }
    prepare(Duration(microseconds: end - 1), duration);
    double db(double peak) => peak == 0 ? double.negativeInfinity : 20 * math.log(peak) / math.ln10;
    return AudioLevels(db(left), db(right));
  }

  void _request(int start) {
    if (!_closed &&
        !_reading &&
        !_windows.containsKey(start) &&
        (start != _lastFailed || DateTime.now().isAfter(_retryAfter))) {
      unawaited(_read(start));
    }
  }

  Future<void> _read(int start) async {
    _reading = true;
    File? file;
    StreamSubscription<bool>? completion;
    try {
      final dir = _directory ??= await Directory.systemTemp.createTemp('easy-mam-meter-');
      if (_closed) return;
      file = File('${dir.path}/audio.wav');
      final fresh = _reader == null;
      final reader = _reader ??= Player(
        configuration: const PlayerConfiguration(vo: 'null', bufferSize: 1024 * 1024),
      );
      final native = reader.platform as NativePlayer;
      if (fresh) {
        // 'pcm' selects only the file output. The meter must never open a sound device.
        for (final (name, value) in [
          ('ao', 'pcm'),
          ('ao-pcm-file', file.path),
          ('ao-pcm-waveheader', 'yes'),
          ('audio-format', 'float'),
          ('audio-channels', 'stereo,mono'),
          ('hr-seek', 'yes'),
          ('vid', 'no'),
          ('sid', 'no'),
          ('aid', track),
          ('keep-open', 'yes'),
          ('demuxer-readahead-secs', '1'),
        ]) {
          await native.setProperty(name, value);
        }
      }
      if (_closed) return;
      if (await native.getProperty('ao') != 'pcm') throw StateError('PCM output unavailable');
      final ended = Completer<void>();
      completion = reader.stream.completed.listen((done) {
        if (done && !ended.isCompleted) ended.complete();
      });
      final started = Stopwatch()..start();
      double? firstPts;
      try {
        // A codec may seek one sample before the nominal time or need preroll.
        // Capture the first decoded timestamp while paused; WAVE carries no PTS.
        await reader.open(
          media.copyWith(
            start: Duration(milliseconds: math.max(0, start - 250)),
            end: Duration(milliseconds: start + _windowMs + 250),
          ),
          play: false,
        );
        while (!_closed && !ended.isCompleted && started.elapsed < const Duration(seconds: 12)) {
          firstPts = double.tryParse(await native.getProperty('audio-pts'));
          if (firstPts != null && firstPts.isFinite) break;
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        if (_closed) return;
        if (firstPts == null || !firstPts.isFinite) throw const FormatException('Missing audio timestamp');
        await reader.play();
        await Future.any([ended.future, _cancel.future]).timeout(const Duration(seconds: 12));
      } finally {
        // Flush the last block and stop fetching even on a timeout or cancellation.
        await reader.stop();
      }
      if (_closed) return;
      final data = await file.readAsBytes();
      if (data.isEmpty) throw const FormatException('Empty PCM window');
      final window = _PcmWindow.fromWave(data, firstPts);
      _windows.removeWhere((key, _) => (key - start).abs() >= 2 * _windowMs);
      _windows[start] = window;
      _lastFailed = -1;
    } catch (_) {
      // A stream may be briefly unavailable during a seek. Playback is independent.
      _lastFailed = start;
      _retryAfter = DateTime.now().add(const Duration(seconds: 4));
    } finally {
      await completion?.cancel();
      if (file != null) {
        try {
          await file.delete();
        } on FileSystemException {
          // No PCM is written for a missing track.
        }
      }
      _reading = false;
      if (_closed) await _dispose();
    }
  }

  Future<void> _dispose() async {
    await _reader?.dispose();
    if (_directory case final dir?) {
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        // The system can purge temporary files independently.
      }
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    if (!_cancel.isCompleted) _cancel.complete();
    _windows.clear();
    if (!_reading) unawaited(_dispose());
  }
}

/// The PCM output driver writes a little-endian RIFF/WAVE file. Read its
/// negotiated layout and rate, including WAVE_FORMAT_EXTENSIBLE on desktop.
class _PcmWindow {
  const _PcmWindow(this.pcm, this.rate, this.channels, this.firstFrame);
  final ByteData pcm;
  final int rate;
  final int channels;
  final int firstFrame;

  factory _PcmWindow.fromWave(Uint8List bytes, double firstPts) {
    final wave = ByteData.sublistView(bytes);
    int u16(int at) => wave.getUint16(at, Endian.little);
    int u32(int at) => wave.getUint32(at, Endian.little);
    if (wave.lengthInBytes < 12 || u32(0) != 0x46464952 || u32(8) != 0x45564157) {
      throw const FormatException('Expected RIFF/WAVE');
    }
    var rate = 0, channels = 0;
    for (var at = 12; at + 8 <= bytes.length;) {
      final tag = u32(at), size = u32(at + 4), body = at + 8;
      if (body + size > bytes.length) break;
      if (tag == 0x20746d66 && size >= 16) {
        // fmt
        final format = u16(body);
        final float = format == 3 || (format == 0xfffe && size >= 40 && u32(body + 24) == 3);
        channels = u16(body + 2);
        rate = u32(body + 4);
        if (!float || u16(body + 14) != 32 || (channels != 1 && channels != 2)) {
          throw const FormatException('Expected mono or stereo float PCM');
        }
      } else if (tag == 0x61746164 && rate > 0 && size > 0) {
        // data
        return _PcmWindow(ByteData.sublistView(bytes, body, body + size), rate, channels, (firstPts * rate).round());
      }
      at = body + size + (size & 1);
    }
    throw const FormatException('Missing PCM data');
  }

  (double, double) peaks(int fromUs, int toUs) {
    // Ceil at both ends: include precisely the samples whose timestamps fall
    // inside [from, to), including when polls split a frame at 44.1 kHz.
    int offset(int us) {
      final frame = (us * rate + 999999) ~/ 1000000 - firstFrame;
      return (frame * channels * 4).clamp(0, pcm.lengthInBytes);
    }

    final end = offset(toUs);
    var left = 0.0, right = 0.0;
    for (var at = offset(fromUs); at < end; at += channels * 4) {
      left = math.max(left, pcm.getFloat32(at, Endian.little).abs());
      if (channels == 2) right = math.max(right, pcm.getFloat32(at + 4, Endian.little).abs());
    }
    return (left, channels == 1 ? left : right);
  }
}
