import '../../data/cloud/cloud_models.dart';

/// Image sequences (the web's `lib/sequence.ts`): numbered stills (shot_010.1001.exr,
/// frame_0001.png …) found among assets and played back as one clip. The API has no sequence
/// asset, so a sequence is worked out from the file names of a folder or a selection.

class SequenceFrame {
  const SequenceFrame(this.number, this.asset);
  final int number;
  final CloudAsset asset;
}

class ImageSequence {
  const ImageSequence({
    required this.key,
    required this.pattern,
    required this.first,
    required this.last,
    required this.frames,
    required this.missing,
  });

  /// Name prefix + extension, unique among the sequences found in one set of assets.
  final String key;

  /// How the files are named, the frame number as #: "shot_010_comp.####.png".
  final String pattern;
  final int first;
  final int last;

  /// The frames that exist, by frame number.
  final List<SequenceFrame> frames;

  /// Frame numbers between first and last that have no file.
  final List<int> missing;
}

/// One step of the frame bar: the frame number, the index in [ImageSequence.frames] shown
/// there, and whether its own file is missing (the frame before it is held).
typedef FrameSlot = ({int number, int frame, bool missing});

/// Fewest frames that count as a sequence.
const minSequenceFrames = 3;

/// A longer run of missing numbers starts another sequence (photos 12 and 45 are not one clip).
const maxSequenceGap = 10;

/// Most frames one sequence plays (every frame is held in memory).
const maxSequenceFrames = 1500;

/// Slideshow speeds first (3 s, 2 s and 1 s per frame, then 2, 5 and 10 a second), then film
/// and video rates.
const sequenceRates = <double>[1 / 3, 0.5, 1, 2, 5, 10, 12, 23.976, 24, 25, 29.97, 30, 50, 60];

/// Stills the app decodes at full size; others (EXR, DPX, TIFF…) play from their thumbnails.
const _decodable = {'.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp', '.wbmp'};

bool decodableStill(CloudAsset asset) => _decodable.contains(_extensionOf(asset));

String _extensionOf(CloudAsset asset) {
  final raw = asset.extension.isNotEmpty
      ? asset.extension
      : RegExp(r'\.[a-z0-9]{2,5}$', caseSensitive: false).firstMatch(asset.name)?.group(0) ?? '';
  final ext = raw.toLowerCase();
  return ext.isNotEmpty && !ext.startsWith('.') ? '.$ext' : ext;
}

/// The name split around its last number: "shot_010.1001.exr" → shot_010. + 1001 + .exr.
({String prefix, int number, int digits, String ext})? frameName(CloudAsset asset) {
  final ext = _extensionOf(asset);
  var base = asset.name.trim();
  if (ext.isNotEmpty && base.toLowerCase().endsWith(ext)) base = base.substring(0, base.length - ext.length);
  final m = RegExp(r'^(.*?)(\d+)$').firstMatch(base);
  final number = m == null ? null : int.tryParse(m.group(2)!);
  if (m == null || number == null) return null;
  return (prefix: m.group(1)!, number: number, digits: m.group(2)!.length, ext: ext);
}

/// The image sequences among these assets, the longest first.
List<ImageSequence> findSequences(Iterable<CloudAsset> assets) {
  final groups = <String, ({String prefix, String ext, Set<int> digits, List<SequenceFrame> frames})>{};
  for (final asset in assets) {
    if (asset.kind != CloudMediaKind.image) continue;
    final f = frameName(asset);
    if (f == null) continue;
    final g = groups.putIfAbsent(
      '${f.prefix}\u0000${f.ext}',
      () => (prefix: f.prefix, ext: f.ext, digits: <int>{}, frames: <SequenceFrame>[]),
    );
    g.digits.add(f.digits);
    g.frames.add(SequenceFrame(f.number, asset));
  }
  final out = <ImageSequence>[];
  for (final g in groups.values) {
    // One file per frame number (a re-upload keeps the newest).
    final byNumber = <int, SequenceFrame>{};
    for (final fr in g.frames) {
      final had = byNumber[fr.number];
      final now = fr.asset.created, then = had?.asset.created;
      if (had == null || (now != null && then != null && now.isAfter(then))) byNumber[fr.number] = fr;
    }
    final sorted = byNumber.values.toList()..sort((a, b) => a.number.compareTo(b.number));
    final hashes = g.digits.length == 1 ? '#' * g.digits.first : '#';
    var run = <SequenceFrame>[];
    void flush() {
      if (run.length >= minSequenceFrames) {
        final frames = run.take(maxSequenceFrames).toList();
        final first = frames.first.number, last = frames.last.number;
        final have = {for (final r in frames) r.number};
        final label = '${g.prefix}$hashes${g.ext}';
        out.add(
          ImageSequence(
            key: '$label@$first',
            pattern: label,
            first: first,
            last: last,
            frames: frames,
            missing: [
              for (var n = first; n <= last; n++)
                if (!have.contains(n)) n,
            ],
          ),
        );
      }
      run = [];
    }

    for (final fr in sorted) {
      if (run.isNotEmpty && fr.number - run.last.number > maxSequenceGap) flush();
      run.add(fr);
    }
    flush();
  }
  return out..sort((a, b) {
    final byLength = b.frames.length.compareTo(a.frames.length);
    return byLength != 0 ? byLength : a.pattern.compareTo(b.pattern);
  });
}

/// The asset to show at each frame slot first…last: missing frames hold the frame before them.
List<FrameSlot> frameSlots(ImageSequence seq) {
  final index = {for (final (i, f) in seq.frames.indexed) f.number: i};
  final slots = <FrameSlot>[];
  var held = 0;
  for (var n = seq.first; n <= seq.last; n++) {
    final i = index[n];
    if (i != null) held = i;
    slots.add((number: n, frame: held, missing: i == null));
  }
  return slots;
}

/// Whether these assets hold numbered image frames to play (for showing the menu entry).
bool hasImageSequence(Iterable<CloudAsset> assets) =>
    assets.where((a) => a.kind == CloudMediaKind.image).length >= minSequenceFrames &&
    findSequences(assets).isNotEmpty;
