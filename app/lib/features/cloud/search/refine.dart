import '../../../core/json.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../l10n/app_localizations.dart';
import 'search_query.dart';

/// "Refine" suggestions (the web's `lib/search/refine.ts`): a few next steps worked out from
/// the results on screen ("Only 4K (23)", "Longer than 10 min (8)"), so the user is guided
/// instead of shown every filter at once. A suggestion appears only when it would change the
/// results: some, but not all, match it.
///
/// API: `refinements(items, search, limit: 4)` → [Refinement]s; show `r.label(l10n)` with
/// `r.count`, and on a tap search `r.apply(search)`.
class Refinement {
  const Refinement(this.id, this.count, this.apply);

  /// video, image, document, uhd, long, short, recent, big.
  final String id;

  /// How many of the results on screen match it.
  final int count;

  /// The search with it.
  final SearchState Function(SearchState s) apply;

  String label(AppLocalizations l) => switch (id) {
    'video' => l.refineOnlyVideos,
    'image' => l.refineOnlyPhotos,
    'document' => l.refineOnlyDocuments,
    'uhd' => l.refineOnly4K,
    'long' => l.refineLongerThan10Min,
    'short' => l.refineShorterThan1Min,
    'recent' => l.refineLast7Days,
    _ => l.refineBiggerThan1GB,
  };
}

/// The server's type of an asset ("Video", "Document" …).
String? _type(CloudAsset a) =>
    asStringOrNull(a.raw['type']) ??
    switch (a.kind) {
      CloudMediaKind.video => 'Video',
      CloudMediaKind.image => 'Image',
      CloudMediaKind.audio => 'Audio',
      _ => null,
    };

List<Refinement> refinements(List<CloudAsset> items, SearchState state, {int limit = 5, DateTime? now}) {
  if (items.length < 2) return const [];
  final out = <Refinement>[];
  void offer(String id, int count, SearchState Function(SearchState s) apply) {
    if (count > 0 && count < items.length) out.add(Refinement(id, count, apply));
  }

  int count(bool Function(CloudAsset a) test) => items.where(test).length;
  if (state.type == MediaTab.all) {
    offer('video', count((a) => _type(a) == 'Video'), (s) => s.copyWith(type: MediaTab.video));
    offer('image', count((a) => _type(a) == 'Image'), (s) => s.copyWith(type: MediaTab.image));
    offer('document', count((a) => _type(a) == 'Document'), (s) => s.copyWith(type: MediaTab.document));
  }
  if (state.res == null) {
    final uhd = resolutions.firstWhere((r) => r.id == 'uhd').minHeight!;
    offer('uhd', count((a) => a.height >= uhd), (s) => s.copyWith(res: 'uhd'));
  }
  if (state.dur == null && state.type != MediaTab.image && state.type != MediaTab.document) {
    offer('long', count((a) => a.durationSec > 600), (s) => s.copyWith(dur: '600-'));
    offer('short', count((a) => a.durationSec > 0 && a.durationSec < 60), (s) => s.copyWith(dur: '-60'));
  }
  if (state.created == null) {
    final week = (now ?? DateTime.now()).subtract(const Duration(days: 7));
    offer('recent', count((a) => a.created != null && !a.created!.isBefore(week)), (s) => s.copyWith(created: '7d'));
  }
  if (state.size == null) offer('big', count((a) => a.size > 1e9), (s) => s.copyWith(size: '1000000000-'));
  // The most telling first: the ones that keep about half of the results.
  double weight(Refinement r) => (r.count / items.length - 0.5).abs();
  final sorted = [...out]..sort((x, y) => weight(x).compareTo(weight(y)));
  return sorted.take(limit).toList();
}
