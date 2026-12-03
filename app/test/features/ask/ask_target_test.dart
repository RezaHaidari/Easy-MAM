import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/ask/logic/act.dart';
import 'package:easy_mam/features/ask/logic/command.dart';
import 'package:easy_mam/features/ask/logic/run.dart';
import 'package:flutter_test/flutter_test.dart';

AskHit hit(int id) => AskHit(
  asset: CloudAsset(id: id, name: 'a$id', kind: CloudMediaKind.video),
);
final results = [hit(1), hit(2), hit(3)];
List<int> ids(Resolved r) => [for (final h in r.hits) h.asset.id];

void main() {
  group('Which results an action is for (the same order the Work bar shows)', () {
    test('“this” and “it” mean the picks before the open result', () {
      final scope = AskScope(selected: [hit(3)], open: (hit: hit(9), time: 0), results: results);
      expect(resolveTarget(const ThisTarget(), scope).choice, TargetChoice.selected);
      expect(ids(resolveTarget(const ThisTarget(), scope)), [3]);
      expect(ids(resolveTarget(const AutoTarget(), scope)), [3]);
    });
    test('then the open result, then a single answer', () {
      expect(ids(resolveTarget(const ThisTarget(), AskScope(open: (hit: hit(9), time: 0), results: results))), [9]);
      expect(ids(resolveTarget(const ThisTarget(), AskScope(results: [hit(5)]))), [5]);
      expect(resolveTarget(const ThisTarget(), AskScope(results: results)).hits, isEmpty);
    });
    test('the card can still switch to the open one', () {
      final scope = AskScope(selected: [hit(3)], open: (hit: hit(9), time: 0), results: results);
      expect(ids(resolveTarget(const ThisTarget(), scope, TargetChoice.open)), [9]);
    });
    test('“these” stays the whole answer', () {
      expect(ids(resolveTarget(const ResultsTarget(), AskScope(selected: [hit(3)], results: results))), [1, 2, 3]);
    });
  });
}
