import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:easy_mam/shared/ui/results/type_groups.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The web's tests/unit/type-groups.test.ts.
void main() {
  group('Group by media type', () {
    test('gives every type one group', () {
      final seen = [for (final g in typeGroups) ...g.types];
      expect(seen.toSet(), hasLength(seen.length));
      expect(typeGroups[typeGroupOf('Video')].id, 'video');
      expect(typeGroups[typeGroupOf('Image')].id, 'image');
      expect(typeGroups[typeGroupOf('Closed_Caption')].id, 'caption');
      // A type nobody listed goes with the other files.
      expect(typeGroups[typeGroupOf(null)].id, 'file');
      expect(typeGroups[typeGroupOf('Something')].id, 'file');
      expect(typeGroups.last.label(lookupAppLocalizations(const Locale('en'))), 'Other files');
    });

    test('puts the types under each other and keeps the order inside one', () {
      final list = [(1, 'Image'), (2, 'Video'), (3, 'Document'), (4, 'Video'), (5, 'Image')];
      final grouped = groupByMediaType(list, (a) => a.$2);
      expect([for (final a in grouped.items) a.$1], [2, 4, 1, 5, 3]);
      expect([for (final r in grouped.runs) (typeGroups[r.group].id, r.start, r.count)], [
        ('video', 0, 2),
        ('image', 2, 2),
        ('document', 4, 1),
      ]);
    });

    test('leaves out a type without items', () {
      final empty = groupByMediaType(<String>[], (a) => a);
      expect(empty.items, isEmpty);
      expect(empty.runs, isEmpty);
      expect(groupByMediaType(['Audio'], (a) => a).runs, [(group: typeGroupOf('Audio'), start: 0, count: 1)]);
    });
  });
}
