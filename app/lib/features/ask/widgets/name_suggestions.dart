import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_ask.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';
import '../../cloud/cloud_capabilities.dart';
import '../ask_actions.dart' show fileIdOf, isTimed;
import '../logic/names.dart';
import '../logic/query.dart';
import '../logic/reply.dart';
import 'ask_kit.dart';

/// A clip's transcript, text and faces, for names (each loaded once, an error leaves it empty).
final _clipWordsProvider = FutureProvider.autoDispose.family<MomentSources, CloudAsset>((ref, asset) async {
  final api = ref.watch(cloudApiProvider);
  final caps = ref.watch(cloudCapabilitiesProvider).value;
  final faces = ref.watch(faceAvailableProvider).value ?? false;
  final file = fileIdOf(asset);
  final seeable = asset.kind == CloudMediaKind.video && file != null;
  Future<T?> safe<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (_) {
      return null;
    }
  }

  final transcript = isTimed(asset) && (caps?.speechModule ?? false)
      ? await safe(() => api.askTranscript(asset.id))
      : null;
  final ocr = seeable && (caps?.ocrModule ?? false) ? await safe(() => api.askOcr(file)) : null;
  final people = seeable && faces ? await safe(() => api.askFacesOfFile(file)) : null;
  return MomentSources(
    transcript: transcript == null
        ? null
        : [for (final s in transcript) TimedLine(text: s.text, start: s.start, end: s.end)],
    ocr: ocr == null ? null : [for (final s in ocr) TimedLine(text: s.text, start: s.start, end: s.end)],
    faces: people == null
        ? null
        : [for (final f in people) MomentFace(start: f.start, end: f.end, personName: f.personName)],
  );
});

/// What the names are for: a clip and a moment or range, the search, and whether it is a new
/// library clip (source title and what is in it) rather than a logger's note.
typedef NameRequest = ({CloudAsset? asset, double? start, double? end, AskQuery? query, bool clip});

/// Names for a marker or range from what happens there (people, words said, text, the search):
/// the web's `useNameSuggestions`.
final nameSuggestionsProvider = Provider.autoDispose.family<List<String>, NameRequest>((ref, r) {
  final asset = r.asset;
  final start = r.start;
  if (asset == null || start == null) return const [];
  final words = ref.watch(_clipWordsProvider(asset)).value ?? const MomentSources();
  final sources = words.copyWith(query: r.query);
  return r.clip ? clipNames(sources, asset.name, start, r.end ?? start) : suggestNames(sources, start, r.end ?? start);
});

/// Name chips: one click puts the name in the box.
class NameChips extends StatelessWidget {
  const NameChips({super.key, required this.names, required this.current, required this.onPick, required this.say});

  final List<String> names;
  final String current;
  final ValueChanged<String> onPick;
  final Say say;

  @override
  Widget build(BuildContext context) {
    // Nothing to choose when the only name is the one in the box already.
    if (names.isEmpty || (names.length == 1 && names.first == current)) return const SizedBox.shrink();
    final c = context.mam;
    return Semantics(
      label: say('Suggested names'),
      container: true,
      child: Wrap(
        spacing: tw(4),
        runSpacing: tw(4),
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(LucideIcons.sparkles, size: tw(12), color: c.accent),
          for (final n in names)
            Tooltip(
              message: n,
              child: Hover(
                onTap: () => onPick(n),
                builder: (context, hover) => Container(
                  padding: EdgeInsets.symmetric(horizontal: tw(8), vertical: tw(2)),
                  decoration: BoxDecoration(
                    color: current == n ? c.accent.withValues(alpha: 0.1) : null,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: current == n || hover ? c.accent : c.line),
                  ),
                  child: Text(
                    n,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: askText(MamType.xs2, color: current == n || hover ? c.fg : c.fgMuted),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
