// The web's unit tests of the bulk tools (`tests/unit/new-features.test.ts`: bulk runner,
// tags, batch rename, csv; `tests/unit/audit-fixes.test.ts`: tags typed into the tag box).
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/bulk/csv.dart';
import 'package:easy_mam/features/bulk/edit_plan.dart';
import 'package:easy_mam/features/bulk/runner.dart';
import 'package:easy_mam/features/bulk/tags_bulk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('bulk runner', () {
    test('runs a few at a time, reports each item and keeps the order', () async {
      var active = 0;
      var peak = 0;
      final run = await runBulk([1, 2, 3, 4, 5, 6], (n, _) async {
        active++;
        if (active > peak) peak = active;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        active--;
        if (n == 3) throw const BulkError('boom');
        if (n == 4) return const BulkSkip('nothing to do');
        return null;
      }, concurrency: 2);
      expect(peak, 2);
      expect(run.done, [1, 2, 5, 6]);
      expect(run.failed.map((f) => (f.item, f.reason)), [(3, 'boom')]);
      expect(run.skipped.map((f) => (f.item, f.reason)), [(4, 'nothing to do')]);
      expect(run.cancelled, isFalse);
    });

    test('stops on Cancel without counting the rest as failures', () async {
      final signal = BulkSignal();
      final run = await runBulk([1, 2, 3, 4], (n, _) async {
        if (n == 2) signal.abort();
        return null;
      }, concurrency: 1, signal: signal);
      expect(run.cancelled, isTrue);
      expect(run.failed, isEmpty);
      expect(run.done.length, lessThan(4));
    });

    test('work cut short by Cancel is not a failure', () async {
      final signal = BulkSignal();
      final run = await runBulk([1, 2, 3], (n, ctx) async {
        if (n == 2) {
          signal.abort();
          ctx.signal.check();
        }
        return null;
      }, concurrency: 1, signal: signal);
      expect(run.done, [1]);
      expect(run.failed, isEmpty);
      expect(run.cancelled, isTrue);
    });

    test('undoes newest first', () async {
      final log = <String>[];
      final run = await runBulk(['a', 'b'], (x, ctx) async {
        ctx.undo(() async => log.add(x));
        return null;
      }, concurrency: 1);
      expect(await replayUndo(run.undo), 0);
      expect(log, ['b', 'a']);
    });

    test('counts the undo steps that fail', () async {
      expect(await replayUndo([() async => throw StateError('x'), () async {}]), 1);
    });
  });

  group('tags', () {
    CloudTag tag(int id, String value) => CloudTag(id: id, value: value);

    test('matches tags whatever their case', () {
      expect(sameTag(' Flood ', 'flood'), isTrue);
      expect(sameTag('flooding', 'flood'), isFalse);
    });

    test('renames, merges into an existing tag, and fixes case', () {
      ({bool add, List<int> remove}) plan(List<CloudTag> tags, String from, String to) {
        final p = renamePlan(tags, from, to);
        return (add: p.add, remove: [for (final t in p.remove) t.id]);
      }

      expect(plan([tag(1, 'flod'), tag(2, 'news')], 'flod', 'flood').add, true);
      expect(plan([tag(1, 'flod'), tag(2, 'news')], 'flod', 'flood').remove, [1]);
      expect(plan([tag(1, 'flod'), tag(2, 'flood')], 'flod', 'flood').add, false);
      expect(plan([tag(1, 'flod'), tag(2, 'flood')], 'flod', 'flood').remove, [1]);
      expect(plan([tag(1, 'Flood')], 'flood', 'flood').add, true);
      expect(plan([tag(1, 'Flood')], 'flood', 'flood').remove, [1]);
      expect(plan([tag(2, 'news')], 'flod', 'flood').add, false);
      expect(plan([tag(2, 'news')], 'flod', 'flood').remove, <int>[]);
    });

    test('batch-edits tags without duplicates', () {
      final change = tagChanges([tag(1, 'News'), tag(2, 'draft')], ['news', 'aerial'], ['DRAFT']);
      expect(change.add, ['aerial']);
      expect(change.remove.map((t) => t.id), [2]);
    });

    test('splits typed tags on commas, trims, and drops short or repeated ones', () {
      final parsed = parseTags(' news, sport ,News, a, , weather', ['Weather']);
      expect(parsed.tags, ['news', 'sport']);
      expect(parsed.skipped, ['News', 'a', 'weather']);
      expect(parseTags('Election night').tags, ['Election night']);
    });
  });

  group('batch rename', () {
    final assets = [
      RenameItem(id: 1, name: 'Storm 010', created: DateTime(2026, 11, 17, 10), type: 'Video'),
      RenameItem(id: 2, name: 'Wildfire', created: DateTime(2026, 11, 14, 10), type: 'Image'),
    ];

    test('fills the tokens and numbers in order', () {
      expect(renamePreview(assets, 'Flood_{date}_{n}', start: 7, padding: 3).map((r) => r.to), [
        'Flood_2026-11-17_007',
        'Flood_2026-11-14_008',
      ]);
      expect(renamePreview(assets, '{type} – {name}').map((r) => r.to), ['video – Storm 010', 'image – Wildfire']);
      expect(
        renamePreview([const RenameItem(id: 3, name: 'x', type: 'CG_Item')], '{type}').single.to,
        'cg item',
      );
    });

    test('flags names that repeat, are empty or unchanged', () {
      expect(renamePreview(assets, 'Same').map((r) => r.duplicate), [true, true]);
      expect(renamePreview(assets, '  ').every((r) => r.empty), isTrue);
      expect(renamePreview(assets, '{name}').every((r) => r.unchanged), isTrue);
      expect(renamePreview(assets, 'a/b:c').first.to, 'abc');
    });

    test('reads the type from the server record', () {
      final a = CloudAsset.fromJson({'id_asset': 5, 'name': 'n', 'type': 'Audio', 'createDate': '2026-01-02T03:04:05'});
      final item = RenameItem.of(a);
      expect((item.type, item.id), ('Audio', 5));
      expect(renamePreview([item], '{date}').single.to, '2026-01-02');
    });
  });

  group('csv', () {
    test('quotes where needed and defuses formulas', () {
      expect(csvCell('say "hi", now'), '"say ""hi"", now"');
      expect(csvCell('=SUM(A1)'), "'=SUM(A1)");
      expect(csvCell(-5), '-5');
      expect(csvCell(12.0), '12');
      expect(csvCell(12.5), '12.5');
      expect(csvCell(double.nan), '');
      expect(csvCell(null), '');
      expect(csvCell(true), 'true');
      expect(csvText(['a', 'b'], [
        [1, 'x'],
      ]), '﻿a,b\r\n1,x');
      expect(csvFileName('News/Raw', DateTime(2026, 11, 18)), 'News Raw 2026-11-18.csv');
      expect(csvFileName('', DateTime(2026, 1, 2)), 'export 2026-01-02.csv');
    });
  });
}
