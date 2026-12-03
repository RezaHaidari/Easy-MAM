import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/shared/ui/results/labels.dart';
import 'package:easy_mam/shared/ui/results/rating.dart';
import 'package:flutter_test/flutter_test.dart';

/// The web's tests/unit/labels.test.ts (the labels themselves; the search side is in
/// cloud_search_query_test.dart and search_prompt_filters_test.dart), and lib/rating.ts.
void main() {
  const map = {12: ColorLabel.blue, 7: ColorLabel.red, 30: ColorLabel.red};

  group('Colour labels', () {
    test("reads the label of an asset: the server's colour first, then this device's", () {
      expect(labelOf((id: 7, type: 'Video', color: null), map), ColorLabel.red);
      expect(labelOf((id: 7, type: 'Video', color: 'green'), map), ColorLabel.green);
      expect(labelOf((id: 7, type: 'Video', color: '#ff0000'), map), ColorLabel.red);
      expect(labelOf((id: 99, type: 'Image', color: null), map), isNull);
      // A folder's colour is its own thing, not a label.
      expect(labelOf((id: 99, type: 'Bin', color: 'green'), map), isNull);
      expect(isLabel('pink'), isFalse);
      const asset = CloudAsset(id: 12, name: 'a', kind: CloudMediaKind.video, raw: {'type': 'Video'});
      expect(labelOfAsset(asset, map), ColorLabel.blue);
    });

    test('lists the labels in use in palette order', () {
      expect(labelsInUse(map), 'red,blue');
      expect(labelsInUse(const {}), '');
    });
  });

  group('Ratings', () {
    MetadataPage page(int id, List<(int, String, int, String)> fields, {bool canEdit = true}) => MetadataPage(
      id: id,
      title: 'Review',
      canEdit: canEdit,
      fields: [
        for (final (relation, name, type, value) in fields)
          MetadataField.fromJson({
            'id_metadata_group_relation': relation,
            'id_metadata': '${relation + 100}',
            'name': name,
            'metatype': type,
            'value': value,
          }),
      ],
    );

    test('finds the Rating field by name, where it holds a number', () {
      final pages = [
        page(1, [(5, 'Reporter', MetaType.text, 'Ana')]),
        page(2, [(6, ' rating ', MetaType.integer, '4')]),
      ];
      final field = findRatingField(pages)!;
      expect((field.relation, field.metadataId, field.group, field.metatype), (6, 106, 2, MetaType.integer));
      expect(field.filter, (relation: 6, metatype: MetaType.integer));
      expect(findRatingField([
        page(1, [(6, 'Rating', MetaType.check, '')]),
      ]), isNull);
      expect(ratingFromPages(pages, field), 4);
    });

    test('reads 1–5, anything else is not rated', () {
      expect([for (final v in [null, '', '0', '3', 4.4, '5', '6', 'x']) toRating(v)], [
        null,
        null,
        null,
        3,
        4,
        5,
        null,
        null,
      ]);
    });

    test('reads a rating from a list record, and writes one into its page', () {
      const field = RatingField(relation: 6, metadataId: 106, group: 2, metatype: MetaType.integer);
      expect(ratingFromRecord({}, field), isNull);
      expect(
        ratingFromRecord({
          'metadataList': [
            {'id_metadata_group_relations': 6, 'intValue': 0, 'doubleValue': 0, 'stringValue': '3'},
          ],
        }, field),
        (rating: 3),
      );
      final p = page(2, [(5, 'Note', MetaType.text, 'x'), (6, 'Rating', MetaType.integer, '2')]);
      final body = withRating(p, field, 5);
      expect(body['id_metadata_group'], 2);
      expect([for (final f in body['metaFieldList']! as List) (f as Map)['value']], ['x', 5]);
      const text = RatingField(relation: 6, metadataId: 106, group: 2, metatype: MetaType.text);
      expect([for (final f in withRating(p, text, 3)['metaFieldList']! as List) (f as Map)['value']], ['x', '3']);
    });
  });
}
