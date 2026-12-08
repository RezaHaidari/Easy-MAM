import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../domain/services/media_player.dart';
import 'pcm_level_tap.dart';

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
      _player.stream.playing.listen((_) => _meter.update()),
      _player.stream.tracks.listen((t) {
        final tracks = _audioOf(t);
        if (!_tracks.isClosed) _tracks.add(tracks);
        _meter.update();
      }),
      _player.stream.width.listen((_) => _readSize()),
      _player.stream.height.listen((_) => _readSize()),
    ];
  }

  final Player _player;
  late final _meter = PcmLevelTap(_player);

  @override
  final ValueNotifier<Size?> videoSize = ValueNotifier(null);

  void _readSize() {
    final w = _player.state.width, h = _player.state.height;
    videoSize.value = w != null && h != null && w > 0 && h > 0 ? Size(w.toDouble(), h.toDouble()) : null;
  }

  late final VideoController _controller;
  late final List<StreamSubscription<Object?>> _subs;
  final _tracks = StreamController<List<PlayerAudioTrack>>.broadcast();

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
    _meter.opening(media);
    try {
      // mpv can retain an explicit aid from the last asset even though media_kit
      // resets its track state on open. The next asset may have fewer tracks.
      if (audioTrack != 'auto') await _player.setAudioTrack(AudioTrack.auto());
      await _player.open(media, play: false);
    } finally {
      _meter.opened(media);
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
    _meter.seeking();
    try {
      if (fast && native is NativePlayer) {
        // A keyframe seek sent directly keeps scrubbing responsive.
        await native.command(['seek', (position.inMilliseconds / 1000).toStringAsFixed(3), 'absolute+keyframes']);
      } else {
        await _player.seek(position);
      }
    } finally {
      _meter.seeked(position, exact: !fast);
    }
  }

  @override
  Future<void> stepFrame({bool forward = true}) async {
    _meter.stepped();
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
  Stream<AudioLevels> get levelsStream => _meter.stream;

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
    _meter.trackChanged();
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
    for (final s in _subs) {
      await s.cancel();
    }
    await _meter.dispose();
    await _tracks.close();
    await _player.dispose();
    videoSize.dispose();
  }
}
