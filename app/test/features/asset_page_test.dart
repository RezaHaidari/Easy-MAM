import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_asset_page.dart' show assetFacts;
import 'package:easy_mam/features/cloud/cloud_asset_rating.dart';
import 'package:easy_mam/features/cloud/cloud_asset_tabs.dart';
import 'package:easy_mam/features/cloud/cloud_asset_viewers.dart';
import 'package:flutter_test/flutter_test.dart';

CloudAsset _asset(Map<String, dynamic> j) => CloudAsset.fromJson({'id_asset': 1, 'name': 'a', ...j});

void main() {
  group('side tabs fit (the web\'s Tabs equal)', () {
    test('all tabs, same width, when the widest fits every slot', () {
      final r = AssetSideTabs.fit(natural: [60, 50, 70], active: 0, width: 400);
      expect(r.shown, [0, 1, 2]);
      expect(r.more, isEmpty);
      expect(r.same, isTrue);
    });

    test('label-sized when the same width would not fit', () {
      final r = AssetSideTabs.fit(natural: [40, 40, 150], active: 0, width: 250);
      expect(r.shown, [0, 1, 2]);
      expect(r.same, isFalse);
    });

    test('the rest goes into More, and the open tab stays in the row', () {
      final natural = <double>[80, 50, 90, 100, 70, 60, 120, 80];
      final r = AssetSideTabs.fit(natural: natural, active: 6, width: 400);
      expect(r.shown.last, 6);
      expect(r.more, isNot(contains(6)));
      expect([...r.shown, ...r.more]..sort(), List.generate(8, (i) => i));
      final used = r.shown.fold<double>(0, (s, i) => s + natural[i]);
      expect(used, lessThanOrEqualTo(400 - 12 - AssetSideTabs.moreWidth));
    });

    test('at least one tab', () {
      final r = AssetSideTabs.fit(natural: [300, 300], active: 1, width: 100);
      expect(r.shown, [1]);
      expect(r.more, [0]);
    });
  });

  group('header facts (cardFacts)', () {
    test('video: frame, rate, audio, format, duration', () {
      final a = _asset({
        'type': 'Video',
        'width': 1920,
        'height': 1080,
        'fps': 25,
        'a_channels': 2,
        'extension': '.mxf',
        'file_duration': 10000,
      });
      expect(assetFacts(a), '1920×1080 · 25p · 2 ch · MXF · 00:00:10:00');
    });

    test('image: frame and format', () {
      final a = _asset({'type': 'Image', 'width': 800, 'height': 600, 'extension': '.jpg'});
      expect(assetFacts(a), '800×600 · JPG');
    });

    test('document: format and size', () {
      final a = _asset({'type': 'Document', 'extension': '.pdf', 'file_size': 2048});
      expect(assetFacts(a), startsWith('PDF · '));
    });
  });

  group('rating', () {
    test('toRating reads 1–5 and nothing else', () {
      expect(toRating('4'), 4);
      expect(toRating(3.6), 4);
      expect(toRating(0), isNull);
      expect(toRating('7'), isNull);
      expect(toRating(''), isNull);
      expect(toRating(null), isNull);
    });

    test('findRatingField finds a numeric "Rating" field', () {
      final pages = [
        MetadataPage.fromJson({
          'id_metadata_group': 3,
          'name': 'Review',
          'metaFieldList': [
            {'id_metadata_group_relation': 9, 'id_metadata': 4, 'name': ' rating ', 'metatype': 1, 'value': 2},
          ],
        }),
      ];
      final found = findRatingField(pages);
      expect(found, isNotNull);
      expect(found!.$2.relationId, 9);
      expect(toRating(found.$2.value), 2);
      expect(findRatingField([]), isNull);
    });
  });

  test('documentKind', () {
    expect(documentKind(_asset({'type': 'Document', 'extension': '.pdf'})), DocumentKind.pdf);
    expect(documentKind(_asset({'type': 'Document', 'extension': '.srt'})), DocumentKind.text);
    expect(documentKind(_asset({'type': 'Document', 'extension': '.docx'})), DocumentKind.office);
    expect(documentKind(_asset({'type': 'Document', 'extension': '.zip'})), isNull);
  });
}
