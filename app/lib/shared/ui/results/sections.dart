import 'package:flutter/widgets.dart';

/// A heading over a run of results (a day on the timeline): the web's `ViewSection`.
class ViewSection {
  const ViewSection({required this.key, required this.start, required this.count, required this.label, this.detail});

  final String key;

  /// Index of the section's first item in the list, and how many it has.
  final int start;
  final int count;
  final Widget label;
  final String? detail;
}

/// A row of a sectioned grid: a section's heading, or a run of its cards.
class GridRow {
  const GridRow.header(this.section) : from = 0, to = 0, header = true;
  const GridRow.cards(this.section, this.from, this.to) : header = false;
  final bool header;
  final int section;
  final int from;
  final int to;
}

/// Rows of a grid split into sections: a header row, then the section's cards [cols] per row.
/// `rowOf[i]` is the row that holds asset i (for keyboard navigation and reveal).
({List<GridRow> rows, List<int> rowOf}) sectionRows(List<({int start, int count})> sections, int cols) {
  final rows = <GridRow>[];
  final total = sections.fold(0, (n, s) => n > s.start + s.count ? n : s.start + s.count);
  final rowOf = List.filled(total, 0);
  final c = cols < 1 ? 1 : cols;
  for (final (si, s) in sections.indexed) {
    rows.add(GridRow.header(si));
    for (var from = s.start; from < s.start + s.count; from += c) {
      final to = (from + c) < s.start + s.count ? from + c : s.start + s.count;
      for (var i = from; i < to; i++) {
        rowOf[i] = rows.length;
      }
      rows.add(GridRow.cards(si, from, to));
    }
  }
  return (rows: rows, rowOf: rowOf);
}

/// Up and down move through the rows on screen (sections end in short rows), keeping the
/// column where the next row is long enough.
int moveInRows(List<GridRow> rows, List<int> rowOf, int index, int delta) {
  if (index < 0 || index >= rowOf.length) return index;
  final at = rows[rowOf[index]];
  if (at.header) return index;
  final col = index - at.from;
  var r = rowOf[index];
  var left = delta.abs();
  final step = delta.sign;
  while (left > 0) {
    r += step;
    if (r < 0 || r >= rows.length) return index;
    if (!rows[r].header) left--;
  }
  final row = rows[r];
  return row.to - 1 < row.from + col ? row.to - 1 : row.from + col;
}

