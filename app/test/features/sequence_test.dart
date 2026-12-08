import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/sequence/sequence.dart';
import 'package:flutter_test/flutter_test.dart';

// The web's tests/unit/sequence.test.ts.
void main() {
  var id = 1;
  CloudAsset img(String name, [String extension = '.png', CloudMediaKind kind = CloudMediaKind.image]) => CloudAsset(
    id: id++,
    name: name,
    extension: extension,
    kind: kind,
    created: DateTime.utc(2026),
  );

  group('image sequences', () {
    test('splits a name around its last number, with or without the extension in the name', () {
      expect(frameName(img('shot_010.1001')), (prefix: 'shot_010.', number: 1001, digits: 4, ext: '.png'));
      expect(frameName(img('shot_010.1001.EXR', '.EXR')), (prefix: 'shot_010.', number: 1001, digits: 4, ext: '.exr'));
      expect(frameName(img('frame_7', '')), (prefix: 'frame_', number: 7, digits: 1, ext: ''));
      expect(frameName(img('Sunset over the bay')), isNull);
    });

    test('groups numbered images by name and type, flags missing frames, ignores other media', () {
      final list = [
        for (final n in [1001, 1002, 1004, 1003, 1006]) img('shot_010.$n'),
        img('shot_010.1005', '.jpg'),
        img('shot_010.1007', '.png', CloudMediaKind.video),
        img('cover'),
        img('b_01'),
        img('b_02'),
      ];
      final [seq, ...rest] = findSequences(list);
      expect(rest, isEmpty);
      expect(seq.pattern, 'shot_010.####.png');
      expect([seq.first, seq.last], [1001, 1006]);
      expect([for (final f in seq.frames) f.number], [1001, 1002, 1003, 1004, 1006]);
      expect(seq.missing, [1005]);
    });

    test('starts a new sequence after a long gap, and needs three frames', () {
      final list = [for (final n in [1, 2, 3, 40, 41, 42, 43, 90, 91]) img('take ${'$n'.padLeft(3, '0')}', '.jpg')];
      expect(
        [for (final s in findSequences(list)) (s.pattern, s.first, s.last)],
        [('take ###.jpg', 40, 43), ('take ###.jpg', 1, 3)],
      );
    });

    test('holds the frame before a missing one', () {
      final [seq] = findSequences([for (final n in [1, 2, 4]) img('f$n')]);
      expect(frameSlots(seq), [
        (number: 1, frame: 0, missing: false),
        (number: 2, frame: 1, missing: false),
        (number: 3, frame: 1, missing: true),
        (number: 4, frame: 2, missing: false),
      ]);
    });

    test('knows which stills the app can draw', () {
      expect(decodableStill(img('a.0001', '.JPG')), isTrue);
      expect(decodableStill(img('a.0001', '.exr')), isFalse);
      expect(decodableStill(img('a.0001.dpx', '')), isFalse);
    });

    test('a re-upload of a frame keeps the newest; a selection needs three images', () {
      final older = CloudAsset(id: 900, name: 'f2', extension: '.png', kind: CloudMediaKind.image, created: DateTime.utc(2025));
      final newer = CloudAsset(id: 901, name: 'f2', extension: '.png', kind: CloudMediaKind.image, created: DateTime.utc(2027));
      final [seq] = findSequences([img('f1'), older, newer, img('f3')]);
      expect(seq.frames[1].asset.id, 901);
      expect(hasImageSequence([img('f1'), img('f2')]), isFalse);
      expect(hasImageSequence([img('f1'), img('f2'), img('f3')]), isTrue);
    });
  });

  test('slideshow speeds come before film and video rates, slowest first', () {
    expect(sequenceRates.take(6), [1 / 3, 0.5, 1, 2, 5, 10]);
    expect([...sequenceRates]..sort(), sequenceRates);
    expect(sequenceRates, contains(25));
  });
}
