import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../domain/services/media_player.dart';

/// [MediaPlayer] backed by media_kit (libmpv): hardware decoding on every desktop OS.
class MediaKitPlayer implements MediaPlayer {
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
  }

  final Player _player;
  late final VideoController _controller;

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
  Widget buildView(BuildContext context) => Video(
    controller: _controller,
    controls: null, // the workspace provides its own minimal controls
    fill: Colors.black,
  );

  @override
  Future<void> dispose() => _player.dispose();
}
