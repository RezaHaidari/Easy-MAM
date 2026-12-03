import '../../features/timeline/timeline_model.dart';
import 'cloud_api.dart';
import 'cloud_api_search.dart';
import 'cloud_models.dart';

/// What the timeline shows: one media type (the API's name, e.g. `Video`) and/or one folder
/// with its subfolders.
typedef TimelineFilter = ({String? type, int? bin});

/// The library by the day things were added (`/timeline`, the web's `lib/timeline/queries.ts`).
extension CloudTimelineApi on CloudApi {
  static const timelinePage = 60;

  Map<String, Object?> _body(TimelineFilter f, Map<String, String> range) => {
    if (f.type != null) 'type': f.type,
    ...range,
  };

  /// How many assets match (the smallest page the API allows; only the total is used).
  Future<int> countAssets(TimelineFilter f, Map<String, String> range) async =>
      (await searchStructured(_body(f, range), limit: 10, parentBin: f.bin)).total;

  /// One page of the timeline. A month with nothing in it is skipped (checking first whether
  /// anything older exists at all, then whether the rest of that year is empty).
  Future<TimelineChunk<CloudAsset>> timelinePageAt(TimelineFilter f, TimelineCursor cursor) async {
    var month = cursor.month;
    var index = cursor.index;
    for (var guard = 0; guard < 120; guard++) {
      final page = await searchStructured(
        _body(f, monthRange(month)),
        index: index,
        limit: timelinePage,
        parentBin: f.bin,
      );
      final items = page.items;
      final exhausted = !(items.length >= timelinePage && index * timelinePage + items.length < page.total);
      if (items.isNotEmpty || index > 0) {
        // Only when this month is used up does it matter whether anything older exists.
        final more = exhausted ? await countAssets(f, beforeMonth(month)) > 0 : true;
        return TimelineChunk(items: items, month: month, index: index, monthTotal: page.total, more: more);
      }
      if (await countAssets(f, beforeMonth(month)) == 0) {
        return TimelineChunk(items: const [], month: month, index: index, monthTotal: 0, more: false);
      }
      // Skip the rest of an empty year in one step.
      final year = int.parse(month.substring(0, 4));
      final restOfYear = month.endsWith('-01')
          ? 0
          : await countAssets(f, {
              'create_date_min': yearRange(year)['create_date_min']!,
              ...beforeMonth(month),
            });
      month = restOfYear > 0 ? shiftMonth(month, -1) : '${year - 1}-12';
      index = 0;
    }
    return TimelineChunk(items: const [], month: month, index: 0, monthTotal: 0, more: false);
  }

  /// Years that have assets, newest first, with their counts (stops once every asset is
  /// counted).
  Future<({int total, List<({int year, int count})> years})> timelineYears(TimelineFilter f, {DateTime? now}) async {
    final today = now ?? DateTime.now();
    final total = await countAssets(f, const {});
    final years = <({int year, int count})>[];
    var counted = 0;
    for (var year = today.year; counted < total && year > today.year - 60; year--) {
      final count = await countAssets(f, yearRange(year));
      if (count > 0) years.add((year: year, count: count));
      counted += count;
    }
    return (total: total, years: years);
  }

  /// Assets per month of one year (twelve small requests, four at a time).
  Future<Map<MonthKey, int>> monthCounts(TimelineFilter f, int year, {DateTime? now}) async {
    final current = monthKey(now ?? DateTime.now());
    // Months still to come have nothing yet.
    final months = [for (final m in yearMonths(year)) if (m.compareTo(current) <= 0) m];
    final out = <MonthKey, int>{};
    for (var i = 0; i < months.length; i += 4) {
      final batch = months.sublist(i, (i + 4).clamp(0, months.length));
      Object? failed;
      final counts = await Future.wait([
        for (final m in batch)
          countAssets(f, monthRange(m)).then<int?>(
            (n) => n,
            onError: (Object e) {
              failed ??= e;
              return null;
            },
          ),
      ]);
      if (failed != null) throw failed!;
      for (final (j, m) in batch.indexed) {
        out[m] = counts[j]!;
      }
    }
    return out;
  }
}
