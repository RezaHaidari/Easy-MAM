import 'package:flutter/widgets.dart';

/// Minimal video player abstraction so the UI does not depend on a specific
/// playback library (media_kit today) and widget tests can use a fake.
abstract interface class MediaPlayer {
  Future<void> open(String path);
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();
  Future<void> seek(Duration position);

  Stream<Duration> get positionStream;
  Stream<bool> get playingStream;
  Duration get position;
  Duration get duration;
  bool get isPlaying;

  /// The widget that renders the video.
  Widget buildView(BuildContext context);
  Future<void> dispose();
}
