import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../domain/services/media_player.dart';
import 'pcm_peak_meter.dart';

/// [MediaPlayer] backed by media_kit (libmpv): hardware decoding on every desktop OS.
class MediaKitPlayer implements MediaPlayer, VideoSizeSource {
  MediaKitPlayer() : _player = Player(configuration: const PlayerConfiguration(bufferSize: 64 * 1024 * 1024)) {
    _controller = VideoController(_player);
    final native = _player.platform;
    if (native is NativePlayer) {
      // Keep recently played data so seeking backwards does not re-read the file,
      // and drop frames rather than stall when an exact seek lands mid-GOP.
      for (final (name, value) in [('demuxer-max-back-bytes', '67108864'), ('hr-seek-framedrop', 'yes')]) {
        native.setProperty(name, value).ignore();
      }
    }
    _subs = [
      _player.stream.playing.listen((_) => _updateMeter()),
      _player.stream.tracks.listen((t) {
        final tracks = _audioOf(t);
        if (!_tracks.isClosed) _tracks.add(tracks);
        _updateMeter();
      }),
      _player.stream.width.listen((_) => _readSize()),
      _player.stream.height.listen((_) => _readSize()),
    ];
  }

  final Player _player;

  Media? _media;
  PcmPeakMeter? _pcmMeter;
  Duration? _meterCursor;
  int _meterGeneration = 0;
  int _pendingSeeks = 0;
  bool _awaitingSeek = false;
  bool _opening = false;
  bool _disposed = false;
  static const _meterPeriod = Duration(milliseconds: 33);

  bool get _hasAudio => _player.state.tracks.audio.any((track) => track.id != 'no' && track.id != 'auto');

  void _updateMeter() {
    if (_disposed || _opening || _media == null || !_levels.hasListener) return;
    // The demuxer can be idle while the audio device still has samples to play.
    // The audio clock itself stops advancing during a real underrun.
    if (isPlaying && _hasAudio) {
      if (_meterTimer == null) {
        _meterCursor = position;
        _meterTimer = Timer.periodic(_meterPeriod, (_) => unawaited(_readLevels()));
      }
    } else if (_meterTimer != null) {
      _meterTimer!.cancel();
      _meterTimer = null;
      final cursor = _meterCursor;
      if (_player.state.completed) {
        // EOF can arrive between meter ticks, including on a full-scale last sample.
        _meterGeneration++;
        _meterCursor = null;
        if (cursor != null && duration > cursor && duration - cursor < const Duration(seconds: 2)) {
          _levels.add(_pcmMeter?.between(cursor, duration, duration) ?? AudioLevels.unavailable);
        }
      } else {
        _resetLevels();
      }
    }
    // Warm the first window while the preview is paused.
    unawaited(_readLevels());
  }

  void _resetLevels() {
    _meterGeneration++;
    _meterCursor = null;
    if (_levels.hasListener && !_levels.isClosed) _levels.add(AudioLevels.reset);
  }

  void _closeMeter() {
    _meterTimer?.cancel();
    _meterTimer = null;
    _resetLevels();
    _pcmMeter?.close();
    _pcmMeter = null;
  }

  @override
  final ValueNotifier<Size?> videoSize = ValueNotifier(null);

  void _readSize() {
    final w = _player.state.width, h = _player.state.height;
    videoSize.value = w != null && h != null && w > 0 && h > 0 ? Size(w.toDouble(), h.toDouble()) : null;
  }

  late final VideoController _controller;
  late final List<StreamSubscription<Object?>> _subs;
  late final _levels = StreamController<AudioLevels>.broadcast(onListen: _updateMeter, onCancel: _closeMeter);
  final _tracks = StreamController<List<PlayerAudioTrack>>.broadcast();
  Timer? _meterTimer;
  bool _reading = false;

  Future<void> _readLevels() async {
    final native = _player.platform, media = _media;
    if (_reading ||
        _pendingSeeks > 0 ||
        native is! NativePlayer ||
        media == null ||
        _disposed ||
        !_levels.hasListener ||
        !_hasAudio) {
      return;
    }
    final generation = _meterGeneration;
    _reading = true;
    try {
      if (_pcmMeter == null) {
        // mpv resolves "auto" to the actual selected program/language.
        final selected = audioTrack;
        final id = selected != null && selected != 'auto' ? selected : await native.getProperty('aid');
        if (generation != _meterGeneration || int.tryParse(id) == null) return;
        _pcmMeter = PcmPeakMeter(media, id);
      }
      final meter = _pcmMeter!;
      if (_meterTimer == null) {
        meter.prepare(position, duration);
        return;
      }
      if (_awaitingSeek) {
        final seeking = await native.getProperty('seeking');
        if (generation != _meterGeneration || seeking == 'yes') return;
        _meterCursor = null;
        _awaitingSeek = false;
      }
      // audio-pts includes the output driver's latency. Video position may update
      // less often than this timer, particularly on low-frame-rate material.
      final seconds = double.tryParse(await native.getProperty('audio-pts'));
      if (generation != _meterGeneration || seconds == null || !seconds.isFinite || seconds < 0) return;
      final now = Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round());
      final previous = _meterCursor;
      if (previous == null || now < previous || now - previous > const Duration(seconds: 2)) {
        _resetLevels();
        _meterCursor = now;
        meter.prepare(now, duration);
        return;
      }
      if (now == previous) return;
      final peaks = meter.between(previous, now, duration);
      if (peaks == null) {
        // A slow remote window must not replay old peaks when it arrives.
        if (now - previous > const Duration(milliseconds: 150)) {
          _meterCursor = now;
          _levels.add(AudioLevels.unavailable);
        }
      } else {
        _meterCursor = now;
        _levels.add(peaks);
      }
    } finally {
      _reading = false;
    }
  }

  static List<PlayerAudioTrack> _audioOf(Tracks t) {
    final real = [
      for (final a in t.audio)
        if (a.id != 'auto' && a.id != 'no') a,
    ];
    return [
      for (final (i, a) in real.indexed)
        PlayerAudioTrack(
          a.id,
          [
            if ((a.title ?? '').isNotEmpty) a.title! else 'Track ${i + 1}',
            if ((a.language ?? '').isNotEmpty) a.language!,
          ].join(' · '),
        ),
    ];
  }

  Future<void> _open(Media media) async {
    _closeMeter();
    _media = media;
    _awaitingSeek = false;
    _opening = true;
    try {
      // mpv can retain an explicit aid from the last asset even though media_kit
      // resets its track state on open. The next asset may have fewer tracks.
      if (audioTrack != 'auto') await _player.setAudioTrack(AudioTrack.auto());
      await _player.open(media, play: false);
    } finally {
      if (identical(_media, media)) {
        _opening = false;
        _updateMeter();
      }
    }
  }

  @override
  Future<void> open(String path) => _open(Media(Uri.file(path).toString()));
  @override
  Future<void> openUrl(String url, {Map<String, String> headers = const {}}) => _open(Media(url, httpHeaders: headers));
  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> playOrPause() => _player.playOrPause();

  @override
  Future<void> seek(Duration position, {bool fast = false}) async {
    final native = _player.platform;
    _pendingSeeks++;
    _awaitingSeek = true;
    _resetLevels();
    try {
      if (fast && native is NativePlayer) {
        // A keyframe seek sent directly keeps scrubbing responsive.
        await native.command(['seek', (position.inMilliseconds / 1000).toStringAsFixed(3), 'absolute+keyframes']);
      } else {
        await _player.seek(position);
      }
    } finally {
      _pendingSeeks--;
      if (!fast && _pendingSeeks == 0) _pcmMeter?.prepare(position, duration);
    }
  }

  @override
  Future<void> stepFrame({bool forward = true}) async {
    _resetLevels();
    final native = _player.platform;
    if (native is NativePlayer) {
      await native.command([forward ? 'frame-step' : 'frame-back-step']);
    } else {
      await _player.seek(_player.state.position + Duration(milliseconds: forward ? 40 : -40));
    }
  }

  @override
  Future<void> setRate(double rate) => _player.setRate(rate);
  @override
  double get rate => _player.state.rate;

  @override
  Future<void> setVolume(double volume) => _player.setVolume((volume.clamp(0, 1) * 100).toDouble());
  @override
  double get volume => _player.state.volume / 100;

  @override
  Stream<Duration> get positionStream => _player.stream.position;
  @override
  Stream<bool> get playingStream => _player.stream.playing;
  @override
  Duration get position => _player.state.position;
  @override
  Duration get duration => _player.state.duration;
  @override
  bool get isPlaying => _player.state.playing;

  @override
  Stream<Duration> get durationStream => _player.stream.duration;
  @override
  Stream<bool> get bufferingStream => _player.stream.buffering;
  @override
  Stream<Duration> get bufferStream => _player.stream.buffer;
  @override
  Stream<String> get errorStream => _player.stream.error;
  @override
  Stream<AudioLevels> get levelsStream => _levels.stream;

  @override
  Stream<List<PlayerAudioTrack>> get audioTracksStream => _tracks.stream;
  @override
  List<PlayerAudioTrack> get audioTracks => _audioOf(_player.state.tracks);
  @override
  String? get audioTrack => _player.state.track.audio.id;
  @override
  Future<void> setAudioTrack(String id) async {
    final track = _player.state.tracks.audio.where((a) => a.id == id).firstOrNull;
    if (track == null) return;
    await _player.setAudioTrack(track);
    _closeMeter();
    _updateMeter();
  }

  @override
  Future<Uint8List?> screenshot() => _player.screenshot(format: 'image/png');

  @override
  Widget buildView(BuildContext context) => Video(
    controller: _controller,
    controls: null, // the workspace provides its own minimal controls
    fill: Colors.black,
  );

  @override
  Future<void> dispose() async {
    _disposed = true;
    _closeMeter();
    for (final s in _subs) {
      await s.cancel();
    }
    await _levels.close();
    await _tracks.close();
    await _player.dispose();
    videoSize.dispose();
  }
}
