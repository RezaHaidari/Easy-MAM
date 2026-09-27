import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../domain/services/media_player.dart';

/// [MediaPlayer] backed by media_kit (libmpv): hardware decoding on every desktop OS.
class MediaKitPlayer implements MediaPlayer {
  MediaKitPlayer() : _player = Player() {
    _controller = VideoController(_player);
  }

  final Player _player;
  late final VideoController _controller;

  @override
  Future<void> open(String path) => _player.open(Media(Uri.file(path).toString()), play: false);
  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> playOrPause() => _player.playOrPause();
  @override
  Future<void> seek(Duration position) => _player.seek(position);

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
