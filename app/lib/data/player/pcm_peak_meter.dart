import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/services/media_player.dart';

/// Decodes the selected track before playback volume with a second, silent mpv whose `pcm`
/// output writes a WAVE file (the bundled ffmpeg has no `astats` to measure in the player).
///
/// The reader streams: it starts just before the playhead, decodes faster than real time while
/// the file grows, and is read as it goes, so the first samples arrive within a moment (one
/// network segment for HLS) and there is never a boundary to wait at. It pauses once [_ahead]
/// is decoded beyond the playhead and goes on when playback catches up. A position outside
/// what is decoded (a seek, or playback outrunning a slow network) starts it again there.
/// Samples keep the original rate, so even a one-sample transient has a defined time and level.
class PcmPeakMeter {
  PcmPeakMeter(this.media, this.track);

  final Media media;
  final String track;

  /// Decoded beyond the playhead before the reader pauses, and when it goes on again.
  static const _ahead = Duration(seconds: 20);
  static const _resume = Duration(seconds: 10);

  /// Kept behind the playhead, for a short step back.
  static const _behind = Duration(seconds: 4);

  /// Past what is decoded, this far is "coming soon" (the reader catches up faster than real
  /// time); further is a jump, quicker to start again at.
  static const _reach = Duration(seconds: 10);

  /// A run still starting (a slow network) keeps positions this far past its start: starting
  /// again would only start over.
  static const _starting = Duration(seconds: 20);

  /// Started this much early: a codec may need preroll, and a seek can land a sample early.
  static const _preroll = Duration(milliseconds: 250);
  static const _timeout = Duration(seconds: 12);
  static const _retry = Duration(seconds: 4);

  Player? _reader;
  Directory? _directory;
  StreamSubscription<bool>? _completion;
  Timer? _pump;
  _Run? _run;
  final _spent = <_Run>[];
  int _runs = 0;
  bool _closed = false;
  bool _draining = false;

  /// Starts and stops of the reader, one after another.
  Future<void> _queue = Future.value();

  /// The latest position asked about (µs): where playback is.
  int _playhead = 0;

  /// Makes sure the audio under [position] is (being) decoded.
  void prepare(Duration position, Duration duration) {
    final us = math.max(0, position.inMicroseconds);
    _playhead = us;
    _ensure(us);
  }

  /// Peak over the half-open interval actually played. Null means samples are
  /// unavailable, distinct from a measured interval containing digital silence.
  AudioLevels? between(Duration from, Duration to, Duration duration) {
    final end = duration > Duration.zero ? math.min(to.inMicroseconds, duration.inMicroseconds) : to.inMicroseconds;
    final start = math.max(0, from.inMicroseconds);
    if (start >= end) return null;
    _playhead = end;
    _ensure(start);
    final run = _run;
    if (run == null || !run.ready) return null;
    // Ceil at both ends: include precisely the samples whose timestamps fall inside
    // [from, to), including when polls split a frame at 44.1 kHz.
    final a = math.max(run.frameAt(start), run.firstFrame), b = run.frameAt(end);
    if (b > run.endFrame && !run.ended) return null;
    final (left, right) = run.peaks(a, math.min(b, run.endFrame));
    double db(double peak) => peak == 0 ? double.negativeInfinity : 20 * math.log(peak) / math.ln10;
    return AudioLevels(db(left), db(right));
  }

  void _ensure(int us) {
    if (_closed) return;
    final run = _run;
    if (run != null && _covers(run, us)) return;
    if (run != null) _spent.add(run);
    final next = _run = _Run(math.max(0, us - _preroll.inMicroseconds));
    _queue = _queue.then((_) => _start(next));
  }

  bool _covers(_Run run, int us) {
    if (us < run.startUs) return false;
    if (run.failedAt case final at?) {
      // Not again at once for the same place (the stream may be briefly unavailable).
      return DateTime.now().difference(at) < _retry && us - run.startUs < _starting.inMicroseconds;
    }
    if (!run.ready) return us - run.startUs <= _starting.inMicroseconds;
    final frame = run.frameAt(us);
    if (frame < run.keptFrom) return false;
    return run.ended || frame <= run.endFrame + _reach.inSeconds * run.rate;
  }

  /// The app's temporary folder (Android's system one is not writable by apps).
  static Future<Directory> _scratch() async {
    try {
      return await (await getTemporaryDirectory()).createTemp('easy-mam-meter-');
    } catch (_) {
      // No plugin (tests, a bare isolate).
      return Directory.systemTemp.createTemp('easy-mam-meter-');
    }
  }

  bool _current(_Run run) => !_closed && identical(run, _run);

  Future<void> _start(_Run run) async {
    if (!_current(run)) return;
    try {
      final dir = _directory ??= await _scratch();
      final fresh = _reader == null;
      final reader = _reader ??= Player(
        configuration: const PlayerConfiguration(vo: 'null', bufferSize: 1024 * 1024),
      );
      final native = reader.platform as NativePlayer;
      if (fresh) {
        // 'pcm' selects only the file output. The meter must never open a sound device.
        for (final (name, value) in [
          ('ao', 'pcm'),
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
        _completion = reader.stream.completed.listen((done) {
          final run = _run;
          if (done && run != null && run.started) run.eof = true;
        });
      }
      // Stopping closes (and flushes) the last run's file.
      await reader.stop();
      await _forget();
      if (!_current(run)) return;
      final file = run.file = File('${dir.path}/audio-${++_runs}.wav');
      await native.setProperty('ao-pcm-file', file.path);
      if (await native.getProperty('ao') != 'pcm') throw StateError('PCM output unavailable');
      // From the top, no start: on HLS a start position probes the first segment and then
      // fetches again where it lands.
      await reader.open(
        run.startUs > 0 ? media.copyWith(start: Duration(microseconds: run.startUs)) : media,
        play: false,
      );
      // WAVE carries no timestamps: the first decoded one, read while paused, places them all.
      final waited = Stopwatch()..start();
      double? pts;
      while (_current(run) && waited.elapsed < _timeout) {
        pts = double.tryParse(await native.getProperty('audio-pts'));
        if (pts != null && pts.isFinite) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      if (!_current(run)) return;
      if (pts == null || !pts.isFinite) throw const FormatException('Missing audio timestamp');
      run
        ..firstPts = pts
        ..started = true;
      await reader.play();
      _pump ??= Timer.periodic(const Duration(milliseconds: 20), (_) => unawaited(_drain()));
    } catch (_) {
      // A stream may be briefly unavailable during a seek. Playback is independent.
      run.failedAt = DateTime.now();
    }
  }

  /// Closes and deletes the files of runs that were replaced.
  Future<void> _forget() async {
    while (_draining) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    for (final run in [..._spent]) {
      _spent.remove(run);
      await run.dispose();
    }
  }

  /// Reads what the reader wrote since the last time, and paces it.
  Future<void> _drain() async {
    final run = _run;
    if (_draining || run == null || !run.started || run.ended || run.failedAt != null) return;
    _draining = true;
    try {
      if (run.ready) {
        final playhead = run.frameAt(_playhead);
        final ahead = run.endFrame - playhead;
        if (!_current(run)) return;
        if (!run.held && !run.eof && ahead > _ahead.inSeconds * run.rate) {
          run.held = true;
          await _reader?.pause();
        } else if (run.held && ahead < _resume.inSeconds * run.rate) {
          run.held = false;
          await _reader?.play();
        }
        run.trim(playhead - _behind.inSeconds * run.rate);
      }
      if (run.eof && !run.flushed) {
        // The end: stopping writes out what the output still buffers.
        if (_current(run)) await _reader?.stop();
        run.flushed = true;
      }
      if (!_current(run)) return;
      final raf = run.raf ??= await run.file!.open();
      final length = await raf.length();
      if (run.dataAt < 0) {
        await raf.setPosition(0);
        if (!run.readHeader(await raf.read(math.min(length, 4096)))) return;
      }
      final frameBytes = run.channels * 4;
      var size = math.min(length - run.dataAt - run.consumed, 8 << 20);
      size -= size % frameBytes;
      if (size <= 0) {
        if (run.flushed) run.ended = true;
        return;
      }
      await raf.setPosition(run.dataAt + run.consumed);
      final bytes = await raf.read(size);
      if (!_current(run)) return;
      run.add(bytes);
    } catch (_) {
      // Not written yet (the output opens with the first samples), or replaced meanwhile.
    } finally {
      _draining = false;
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _pump?.cancel();
    if (_run case final run?) _spent.add(run);
    _run = null;
    _queue = _queue.then((_) async {
      await _completion?.cancel();
      await _forget();
      await _reader?.dispose();
      if (_directory case final dir?) {
        try {
          await dir.delete(recursive: true);
        } on FileSystemException {
          // The system can purge temporary files independently.
        }
      }
    });
  }
}

/// One stretch the reader decodes from [startUs] on, as its WAVE file grows.
class _Run {
  _Run(this.startUs);

  final int startUs;
  File? file;
  RandomAccessFile? raf;

  /// The first decoded sample's time, in seconds.
  double? firstPts;
  int rate = 0;
  int channels = 0;

  /// Where the samples start in the file (-1: header not read yet), and how much is read.
  int dataAt = -1;
  int consumed = 0;
  final _chunks = <_Chunk>[];

  /// The first frame still kept (0 while nothing was dropped).
  int keptFrom = 0;
  bool started = false;
  bool held = false;
  bool eof = false;
  bool flushed = false;
  bool ended = false;
  DateTime? failedAt;

  bool get ready => dataAt >= 0 && firstPts != null;
  late final int firstFrame = (firstPts! * rate).round();
  int get endFrame => firstFrame + consumed ~/ (channels * 4);

  /// The frame at [us] (ceiling).
  int frameAt(int us) => (us * rate + 999999) ~/ 1000000;

  /// The PCM output writes a little-endian RIFF/WAVE header, WAVE_FORMAT_EXTENSIBLE on
  /// desktop; its data size stays a placeholder while the file grows. False: not all there yet.
  bool readHeader(Uint8List bytes) {
    final wave = ByteData.sublistView(bytes);
    int u16(int at) => wave.getUint16(at, Endian.little);
    int u32(int at) => wave.getUint32(at, Endian.little);
    if (bytes.length < 12) return false;
    if (u32(0) != 0x46464952 || u32(8) != 0x45564157) throw const FormatException('Expected RIFF/WAVE');
    for (var at = 12; at + 8 <= bytes.length;) {
      final tag = u32(at), size = u32(at + 4), body = at + 8;
      if (tag == 0x61746164) {
        // data
        if (rate == 0) throw const FormatException('Missing format');
        dataAt = body;
        return true;
      }
      if (body + size > bytes.length) return false;
      if (tag == 0x20746d66 && size >= 16) {
        // fmt
        final format = u16(body);
        final float = format == 3 || (format == 0xfffe && size >= 40 && u32(body + 24) == 3);
        channels = u16(body + 2);
        rate = u32(body + 4);
        if (!float || u16(body + 14) != 32 || (channels != 1 && channels != 2) || rate <= 0) {
          throw const FormatException('Expected mono or stereo float PCM');
        }
      }
      at = body + size + (size & 1);
    }
    return false;
  }

  void add(Uint8List bytes) {
    final usable = bytes.length - bytes.length % (channels * 4);
    if (usable <= 0) return;
    // A view needs 4-byte alignment; a fresh read is aligned, a copy makes sure.
    final aligned = bytes.offsetInBytes % 4 == 0 ? bytes : Uint8List.fromList(bytes);
    final samples = Float32List.view(aligned.buffer, aligned.offsetInBytes, usable ~/ 4);
    _chunks.add(_Chunk(endFrame, samples));
    consumed += usable;
  }

  /// Drops what ends before [frame].
  void trim(int frame) {
    var drop = 0;
    while (drop < _chunks.length && _chunks[drop].start + _chunks[drop].samples.length ~/ channels <= frame) {
      drop++;
    }
    if (drop == 0) return;
    _chunks.removeRange(0, drop);
    keptFrom = _chunks.isEmpty ? endFrame : _chunks.first.start;
  }

  /// The largest absolute sample of each side over frames [from, to).
  (double, double) peaks(int from, int to) {
    var left = 0.0, right = 0.0;
    for (final chunk in _chunks) {
      final frames = chunk.samples.length ~/ channels;
      if (chunk.start + frames <= from) continue;
      if (chunk.start >= to) break;
      final s = chunk.samples;
      final end = (math.min(to, chunk.start + frames) - chunk.start) * channels;
      for (var i = (math.max(from, chunk.start) - chunk.start) * channels; i < end; i += channels) {
        left = math.max(left, s[i].abs());
        if (channels == 2) right = math.max(right, s[i + 1].abs());
      }
    }
    return (left, channels == 1 ? left : right);
  }

  Future<void> dispose() async {
    try {
      await raf?.close();
    } on FileSystemException {
      // Already closed.
    }
    raf = null;
    try {
      await file?.delete();
    } on FileSystemException {
      // Never written (no audio), or already gone.
    }
  }
}

class _Chunk {
  const _Chunk(this.start, this.samples);

  /// The first frame's index on the media's timeline (seconds × rate).
  final int start;

  /// Interleaved float samples.
  final Float32List samples;
}
