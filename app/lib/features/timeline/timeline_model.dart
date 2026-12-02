import 'package:intl/intl.dart';

export '../../shared/ui/results/sections.dart' show GridRow, moveInRows, sectionRows;

/// The timeline (the web's `lib/timeline/model.ts`): the library by the day files were added
/// (the API has no capture date), newest first, loaded one calendar month at a time so the date
/// scrubber can jump anywhere. Months are "YYYY-MM" keys in local time.
typedef MonthKey = String;

String _pad(int n) => '$n'.padLeft(2, '0');

MonthKey monthKey(DateTime d) => '${d.year}-${_pad(d.month)}';
String dayKey(DateTime d) => '${monthKey(d)}-${_pad(d.day)}';

({int year, int month})? parseMonth(String key) {
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key);
  if (m == null) return null;
  final year = int.parse(m[1]!), month = int.parse(m[2]!);
  return month >= 1 && month <= 12 ? (year: year, month: month) : null;
}

/// The month before ([step] -1) or after (+1).
MonthKey shiftMonth(MonthKey key, int step) {
  final p = parseMonth(key)!;
  return monthKey(DateTime(p.year, p.month + step));
}

/// Local wall-clock time as the API's date filter expects it ("YYYY-MM-DDTHH:mm:ss").
String _stamp(DateTime d) => '${dayKey(d)}T${_pad(d.hour)}:${_pad(d.minute)}:${_pad(d.second)}';

/// `create_date_min/max` for a whole month.
Map<String, String> monthRange(MonthKey key) {
  final p = parseMonth(key)!;
  return {
    'create_date_min': _stamp(DateTime(p.year, p.month)),
    'create_date_max': _stamp(DateTime(p.year, p.month + 1, 0, 23, 59, 59)),
  };
}

/// `create_date_min/max` for a whole year.
Map<String, String> yearRange(int year) => {
  'create_date_min': _stamp(DateTime(year)),
  'create_date_max': _stamp(DateTime(year, 12, 31, 23, 59, 59)),
};

/// Everything added before a month started.
Map<String, String> beforeMonth(MonthKey key) {
  final p = parseMonth(key)!;
  return {'create_date_max': _stamp(DateTime(p.year, p.month, 0, 23, 59, 59))};
}

/// The months of a year, December first.
List<MonthKey> yearMonths(int year) => [for (var i = 0; i < 12; i++) '$year-${_pad(12 - i)}'];

/// "March 2025".
String monthName(MonthKey m, [String? locale]) {
  final p = parseMonth(m)!;
  return DateFormat.yMMMM(locale).format(DateTime(p.year, p.month));
}

// ---------------------------------------------------------------- Day sections

enum Grouping { day, month }

class DaySection {
  const DaySection({required this.key, required this.start, required this.count, required this.date});

  final String key;

  /// Index of the section's first asset in the list.
  final int start;
  final int count;
  final DateTime date;

  DaySection grow() => DaySection(key: key, start: start, count: count + 1, date: date);
}

/// Consecutive runs of assets added on the same day (or month). The list must already be in
/// date order; assets without a date join an "undated" run.
List<DaySection> daySections(Iterable<DateTime?> dates, [Grouping by = Grouping.day]) {
  final out = <DaySection>[];
  var i = 0;
  for (final raw in dates) {
    final d = raw?.toLocal();
    final key = d == null ? 'undated' : (by == Grouping.day ? dayKey(d) : monthKey(d));
    if (out.isNotEmpty && out.last.key == key) {
      out.last = out.last.grow();
    } else {
      out.add(DaySection(key: key, start: i, count: 1, date: d ?? DateTime.fromMillisecondsSinceEpoch(0)));
    }
    i++;
  }
  return out;
}

/// "Today", "Yesterday", "Tuesday" (this week), else "Tue, Nov 12" (with the year when it is not
/// this one), as the browser writes it in English.
String dayLabel(DateTime date, DateTime now, {String? locale, String today = 'Today', String yesterday = 'Yesterday'}) {
  int startOf(DateTime d) => DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
  final days = ((startOf(now) - startOf(date)) / 86400000).round();
  if (days == 0) return today;
  if (days == 1) return yesterday;
  if (days > 1 && days < 7) return DateFormat.EEEE(locale).format(date);
  final sameYear = date.year == now.year;
  return (sameYear ? DateFormat('EEE, MMM d', locale) : DateFormat('EEE, MMM d, y', locale)).format(date);
}

// ---------------------------------------------------------------- Paging through months

/// One page of the timeline: the month its items belong to and which page of it.
class TimelineChunk<T> {
  const TimelineChunk({
    required this.items,
    required this.month,
    required this.index,
    required this.monthTotal,
    required this.more,
  });

  final List<T> items;
  final MonthKey month;
  final int index;

  /// How many assets that month has.
  final int monthTotal;

  /// False once nothing older exists.
  final bool more;
}

typedef TimelineCursor = ({MonthKey month, int index});

/// What to load after a page: the same month's next page, or the month before.
TimelineCursor? nextCursor(TimelineChunk<Object?> page, int pageSize) {
  final loaded = page.index * pageSize + page.items.length;
  if (page.items.length >= pageSize && loaded < page.monthTotal) return (month: page.month, index: page.index + 1);
  return page.more ? (month: shiftMonth(page.month, -1), index: 0) : null;
}
