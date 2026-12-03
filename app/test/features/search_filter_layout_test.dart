import 'package:easy_mam/features/cloud/search/filter_layout.dart';
import 'package:easy_mam/features/cloud/search/filter_panel.dart';
import 'package:easy_mam/features/cloud/search/search_query.dart';
import 'package:flutter_test/flutter_test.dart';

/// The web's tests/unit/filter-layout.test.ts, and the panel's sections per media tab.
void main() {
  group('default order of the filter panel', () {
    test('puts Rating and Colour label under the metadata groups and above Date created', () {
      final shown = arrangeSections([
        'created',
        'label',
        'rating',
        'meta:Editorial',
        'duration',
        'meta:Production',
        'text',
      ], FilterLayout.defaultOrder);
      expect(shown, ['text', 'duration', 'meta:Editorial', 'meta:Production', 'rating', 'label', 'created']);
    });

    test('every section of every tab has a place, and File size sits under Duration', () {
      for (final ids in filterSectionsByTab.values) {
        expect(FilterLayout.defaultOrder, containsAll(ids));
      }
      expect(FilterLayout.defaultOrder.indexOf('size'), FilterLayout.defaultOrder.indexOf('duration') + 1);
      expect(filterSectionsByTab[MediaTab.image], isNot(contains('duration')));
      expect(filterSectionsByTab[MediaTab.document], isNot(contains('faces')));
    });
  });
}
