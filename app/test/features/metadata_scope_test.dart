import 'package:easy_mam/core/metadata_scope.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/metadata_copy.dart';
import 'package:easy_mam/shared/ui/results/type_groups.dart';
import 'package:flutter_test/flutter_test.dart';

/// The web's tests/unit/metadata-scope.test.ts.
void main() {
  MetadataField field(int relation, String name, [String? value]) => MetadataField.fromJson({
    'id_metadata_group_relation': relation,
    'id_metadata': relation,
    'name': name,
    'metatype': 4,
    'value': value,
    'values': null,
  });
  MetadataPage page(int id, String title, List<MetadataField> fields, {bool canEdit = true, List<MediaScope>? types}) =>
      MetadataPage(id: id, title: title, canEdit: canEdit, fields: fields, mediaTypes: types);

  group('metadata groups per media type', () {
    /// [name] reads as [label] and [types] ([server]: the group's `media_types`).
    void reads(String name, String label, List<MediaScope>? types, [List<String>? server]) {
      final scope = parseGroupName(name, server);
      expect(scope.label, label);
      expect(scope.types, types);
    }

    test('reads the [Video, Audio] tag at the end of a group name', () {
      reads('Crew [Video, Audio]', 'Crew', [MediaScope.video, MediaScope.audio]);
      reads('Shoot [photos; Documents]', 'Shoot', [MediaScope.image, MediaScope.document]);
      reads('Editorial', 'Editorial', null);
    });

    test('keeps brackets that are not media types as part of the name', () {
      reads('Rights [EU]', 'Rights [EU]', null);
      reads('Rights [EU, Video]', 'Rights [EU, Video]', null);
    });

    test("prefers the server's media_types over the name", () {
      reads('Crew [Video]', 'Crew', [MediaScope.document], ['document']);
      reads('Crew', 'Crew', null, []);
    });

    test('writes the tag, in the usual order, and none for every type', () {
      expect(formatGroupName('Crew', [MediaScope.audio, MediaScope.video]), 'Crew [Video, Audio]');
      expect(formatGroupName('Crew [Video]', [MediaScope.document]), 'Crew [Document]');
      expect(formatGroupName('Crew [Video]', null), 'Crew');
      expect(formatGroupName('All', MediaScope.values), 'All');
      for (final name in ['Crew [Video, Audio]', 'Docs [Document]', 'Plain']) {
        final (:label, :types) = parseGroupName(name);
        expect(formatGroupName(label, types), name);
      }
    });

    test('applies a group to the asset types it is for', () {
      expect(groupApplies(null, 'Document'), isTrue);
      expect(groupApplies([MediaScope.video, MediaScope.audio], 'Audio'), isTrue);
      expect(groupApplies([MediaScope.video, MediaScope.audio], 'Document'), isFalse);
      expect(groupApplies([MediaScope.graphics], 'VGX'), isTrue);
      expect(groupApplies([MediaScope.file], null), isTrue);
    });

    test('counts assets by media type in the usual order', () {
      expect(countByScope(['Image', 'Video', 'Video', 'Document']), [
        (scope: MediaScope.video, n: 2),
        (scope: MediaScope.image, n: 1),
        (scope: MediaScope.document, n: 1),
      ]);
    });

    test('has the scopes of the type groups, in their order', () {
      expect([for (final s in MediaScope.values) s.name], [for (final g in typeGroups) g.id]);
      expect([for (final s in MediaScope.values) s.types], [for (final g in typeGroups) g.types]);
    });

    test('a page from the server shows its title without the tag', () {
      final p = MetadataPage.fromJson({'id_metadata_group': 3, 'title': 'Crew [Video, Audio]', 'metaFieldList': []});
      expect(p.title, 'Crew');
      expect(p.mediaTypes, [MediaScope.video, MediaScope.audio]);
    });
  });

  group('paste metadata', () {
    final copied = [
      page(1, 'Editorial', [field(501, 'Edition', 'Late'), field(502, 'Reporter', 'Sam')]),
      page(3, 'Crew', [field(701, 'Director', 'Ana')], types: [MediaScope.video, MediaScope.audio]),
    ];
    List<MetadataPage> target() => [
      page(1, 'Editorial', [field(501, 'Edition', 'Morning'), field(502, 'Reporter'), field(503, 'Rights')]),
      page(3, 'Crew', [field(701, 'Director'), field(702, 'Camera', 'Kai')], types: [MediaScope.video, MediaScope.audio]),
    ];
    const all = {501, 502, 701};

    test('pastes only the ticked fields and keeps the rest', () {
      final plan = planPaste(copied, 'Video', target(), const PasteOptions(relations: {502}, mode: PasteMode.replace));
      expect(plan.saves, hasLength(1));
      expect(plan.saves[0].after, ['Morning', 'Sam', null]);
      // Undo restores the page as it was.
      expect([for (final f in plan.saves[0].before.fields) f.raw['value']], ['Morning', null, null]);
    });

    test('only fills empty fields when asked', () {
      final plan = planPaste(copied, 'Video', target(), const PasteOptions(relations: all, mode: PasteMode.fill));
      expect([for (final s in plan.saves) s.after], [
        ['Morning', 'Sam', null],
        ['Ana', 'Kai'],
      ]);
    });

    test("skips groups that are not for the asset's media type", () {
      final plan = planPaste(copied, 'Document', target(), const PasteOptions(relations: {701}, mode: PasteMode.replace));
      expect(plan.saves, isEmpty);
      expect(plan.skipped, '“Crew” is not used for documents');
      final forced = planPaste(
        copied,
        'Document',
        target(),
        const PasteOptions(relations: {701}, mode: PasteMode.replace, includeOffType: true),
      );
      expect(forced.saves, hasLength(1));
    });

    test('says why nothing changes', () {
      const replace = PasteOptions(relations: {501, 502}, mode: PasteMode.replace);
      final same = [
        page(1, 'Editorial', [field(501, 'Edition', 'Late'), field(502, 'Reporter', 'Sam')]),
      ];
      expect(planPaste(copied, 'Video', same, replace).skipped, 'it already has these values');
      final locked = [
        page(1, 'Editorial', [field(501, 'Edition', 'x')], canEdit: false),
      ];
      const every = PasteOptions(relations: all, mode: PasteMode.replace);
      expect(planPaste(copied, 'Video', locked, every).skipped, 'no permission');
      expect(planPaste(copied, 'Video', [], every).skipped, 'the fields are not in its metadata');
    });
  });
}
