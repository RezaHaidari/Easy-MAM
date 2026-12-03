import 'dart:async';
import 'dart:typed_data';

import 'package:easy_mam/features/ask/voice_input.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';

/// A microphone that plays what the test feeds it.
class _Mic implements MicCapture {
  _Mic({this.allow = true});
  final bool allow;
  StreamController<Float32List>? _feed;
  var stopped = 0;

  @override
  Future<bool> allowed() async => allow;

  @override
  Future<Stream<Float32List>> start() async => (_feed = StreamController<Float32List>()).stream;

  @override
  Future<void> stop() async {
    stopped++;
    unawaited(_feed?.close());
    _feed = null;
  }

  /// 0.1 s of speech (loud) or quiet.
  void feed({required bool loud}) => _feed?.add(Float32List.fromList(List.filled(1600, loud ? 0.3 : 0.0)));
}

class _Ai extends FakeLocalAi {
  var transcribed = 0;
  String words = 'tag these as archive';

  @override
  Future<Transcript> transcribe(Float32List pcm, {String language = 'auto', Future<void>? abort}) async {
    transcribed++;
    return Transcript(
      segments: [TranscriptSegment(start: 0, end: 1, text: ' $words ')],
      language: 'en',
    );
  }
}

void main() {
  test('pcm16 bytes become samples in -1..1', () {
    final bytes = ByteData(4)
      ..setInt16(0, 16384, Endian.little)
      ..setInt16(2, -32768, Endian.little);
    final out = pcm16ToFloat(bytes.buffer.asUint8List());
    expect(out[0], closeTo(0.5, 1e-6));
    expect(out[1], -1);
    expect(rms(Float32List.fromList([0.5, -0.5])), closeTo(0.5, 1e-6));
  });

  test('speech, then a pause, sends the words; cancel throws them away', () async {
    final mic = _Mic();
    final ai = _Ai();
    final texts = <String>[];
    final done = <String>[];
    var cancelled = 0;
    final voice = VoiceController(ai: ai, mic: mic, onText: texts.add, onDone: done.add, onCancel: () => cancelled++);
    Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));
    await voice.start('en-US');
    expect(voice.state, VoiceState.listening);
    expect(voice.lang, 'en-US');
    for (var i = 0; i < 18; i++) {
      mic.feed(loud: true);
      await wait(100);
    }
    expect(voice.speaking, isTrue);
    // The words so far appear while speaking.
    expect(texts, contains('tag these as archive'));
    mic.feed(loud: false);
    await wait(VoiceController.pause.inMilliseconds + 400);
    expect(voice.error, isNull);
    expect(done, ['tag these as archive']);
    expect(voice.listening, isFalse);
    expect(mic.stopped, greaterThan(0));

    await voice.start('');
    mic.feed(loud: true);
    await wait(50);
    await voice.cancel();
    expect(cancelled, 1);
    expect(done, hasLength(1));
    voice.dispose();
  });

  test('a blocked microphone says so, and nothing heard is not sent', () async {
    final blocked = VoiceController(ai: _Ai(), mic: _Mic(allow: false), onText: (_) {}, onDone: (_) => fail('sent'));
    await blocked.start('');
    expect(blocked.listening, isFalse);
    expect(blocked.error, const VoiceMessages().blocked);

    final quiet = VoiceController(ai: _Ai(), mic: _Mic(), onText: (_) {}, onDone: (_) => fail('sent'));
    await quiet.start('');
    await quiet.finish();
    expect(quiet.error, const VoiceMessages().nothingHeard);
    blocked.dispose();
    quiet.dispose();
  });
}
