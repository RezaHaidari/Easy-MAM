import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../domain/services/media_player.dart';

/// [MediaPlayer] backed by media_kit (libmpv): hardware decoding on every desktop OS.
class MediaKitPlayer implements MediaPlayer, VideoSizeSource {
  MediaKitPlayer() : _player = Player(configuration: const PlayerConfiguration(bufferSize: 64 * 1024 * 1024)) {
    _controller = VideoController(_player);
    final native = _player.platform;
    if (native is NativePlayer) {
      // Keep recently played data so seeking backwards does not re-read the file,
      // and drop frames rather than stall when an exact seek lands mid-GOP.
      // The meter: ffmpeg's astats puts each audio frame's peak per channel in the filter's
      // metadata, read below (before mpv's volume, so it shows the signal like PFL).
      for (final (name, value) in [
        ('demuxer-max-back-bytes', '67108864'),
        ('hr-seek-framedrop', 'yes'),
        ('af', '@meter:lavfi=[astats=metadata=1:reset=1]'),
      ]) {
        native.setProperty(name, value).ignore();
      }
    }
    _subs = [
      _player.stream.playing.listen((playing) {
        _meterTimer?.cancel();
        _meterTimer = playing
            ? Timer.periodic(const Duration(milliseconds: 33), (_) => unawaited(_readLevels()))
            : null;
        if (!playing && !_levels.isClosed) _levels.add(AudioLevels.silence);
      }),
      _player.stream.tracks.listen((t) {
        final tracks = _audioOf(t);
        if (!_tracks.isClosed) _tracks.add(tracks);
      }),
      _player.stream.audioParams.listen((p) => _channels = p.channelCount ?? _channels),
      _player.stream.width.listen((_) => _readSize()),
      _player.stream.height.listen((_) => _readSize()),
    ];
  }

  final Player _player;

  @override
  final ValueNotifier<Size?> videoSize = ValueNotifier(null);

  void _readSize() {
    final w = _player.state.width, h = _player.state.height;
    videoSize.value = w != null && h != null && w > 0 && h > 0 ? Size(w.toDouble(), h.toDouble()) : null;
  }
  late final VideoController _controller;
  late final List<StreamSubscription<Object?>> _subs;
  final _levels = StreamController<AudioLevels>.broadcast();
  final _tracks = StreamController<List<PlayerAudioTrack>>.broadcast();
  Timer? _meterTimer;
  int _channels = 2;
  bool _reading = false;

  /// Reads the last audio frame's peaks and folds them to L / R (centre and surrounds
  /// count 3 dB down on both sides, as a downmix does; mono reads on both).
  Future<void> _readLevels() async {
    final native = _player.platform;
    if (_reading || native is! NativePlayer || _levels.isClosed) return;
    _reading = true;
    try {
      final n = _channels.clamp(1, 8);
      final peaks = <double>[];
      for (var i = 1; i <= n; i++) {
        final raw = await native.getProperty('af-metadata/meter/by-key/lavfi.astats.$i.Peak_level');
        peaks.add(double.tryParse(raw) ?? double.negativeInfinity);
      }
      if (peaks.isEmpty || _levels.isClosed) return;
      double side(List<int> main, List<int> mixed) => [
        for (final i in main)
          if (i < peaks.length) peaks[i],
        for (final i in mixed)
          if (i < peaks.length) peaks[i] - 3,
      ].fold(double.negativeInfinity, math.max);
      // FL FR FC LFE BL BR (SL SR): the LFE stays out of the fold.
      _levels.add(n == 1 ? AudioLevels(peaks[0], peaks[0]) : AudioLevels(side([0], [2, 4, 6]), side([1], [2, 5, 7])));
    } catch (_) {
      // No metadata yet (opening, no audio): nothing to show.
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

  @override
  Future<void> open(String path) => _player.open(Media(Uri.file(path).toString()), play: false);
  @override
  Future<void> openUrl(String url, {Map<String, String> headers = const {}}) =>
      _player.open(Media(url, httpHeaders: headers), play: false);
  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> playOrPause() => _player.playOrPause();

  @override
  Future<void> seek(Duration position, {bool fast = false}) {
    final native = _player.platform;
    if (fast && native is NativePlayer) {
      // Player.seek() is exact and queued behind a lock; a keyframe seek sent directly keeps scrubbing responsive.
      return native.command(['seek', (position.inMilliseconds / 1000).toStringAsFixed(3), 'absolute+keyframes']);
    }
    return _player.seek(position);
  }

  @override
  Future<void> stepFrame({bool forward = true}) async {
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
    if (track != null) await _player.setAudioTrack(track);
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
    _meterTimer?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    await _levels.close();
    await _tracks.close();
    await _player.dispose();
    videoSize.dispose();
  }
}
