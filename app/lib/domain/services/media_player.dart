import 'package:flutter/widgets.dart';

/// Minimal video player abstraction so the UI does not depend on a specific
/// playback library (media_kit today) and widget tests can use a fake.
abstract interface class MediaPlayer {
  Future<void> open(String path);

  /// Streams [url] (an HLS playlist or a file on a server) with [headers] (the account's
  /// token for the cloud's media).
  Future<void> openUrl(String url, {Map<String, String> headers = const {}});
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();

  /// Seeks to [position]. [fast] lands on the nearest keyframe instead of the exact
  /// frame: much quicker on long-GOP video, used while scrubbing.
  Future<void> seek(Duration position, {bool fast = false});

  /// Shows the next (or previous) frame and pauses.
  Future<void> stepFrame({bool forward = true});

  /// Playback speed (1.0 = normal).
  Future<void> setRate(double rate);
  double get rate;

  /// Loudness from 0 (muted) to 1 (full).
  Future<void> setVolume(double volume);
  double get volume;

  Stream<Duration> get positionStream;
  Stream<bool> get playingStream;
  Duration get position;
  Duration get duration;
  bool get isPlaying;

  /// The widget that renders the video.
  Widget buildView(BuildContext context);
  Future<void> dispose();
}
