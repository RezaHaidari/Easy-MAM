import 'package:easy_mam/features/ask/logic/query.dart';
import 'package:easy_mam/features/ask/logic/understand.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ai.dart';

void main() {
  late FakeAi ai;
  setUp(() => ai = FakeAi());

  group('Find in any language', () {
    test('leaves English and Turkish to the rules', () async {
      expect(await understandRequest('drone shots at sunset', ai: ai), const Understood('en'));
      expect(await understandRequest('drone çekimlerini göster', ai: ai), const Understood('tr'));
    });

    test('translates another language, keeping names and quotes as typed', () async {
      final out = await understandRequest(
        'Elif Rede über "Klima" in Berlin',
        ai: ai,
        people: const [AskPerson(id: 1, name: 'Elif')],
      );
      expect(out, const Understood('de', 'Elif speech about "Klima" in Berlin'));
    });

    test('reads the request as typed when there is no AI', () async {
      ai.detector = false;
      expect(await understandRequest('zeig mir Drohnenaufnahmen vom Strand', ai: ai), const Understood('en'));
    });
  });

  group('Read as (second reading)', () {
    test('uses a rewrite that the rules can read and the request contains', () async {
      ai.reply = {'rewrite': 'drone shots of the beach vertical'};
      final found = await readAs('any nice drone shots of the beach? vertical please', ai: ai);
      expect(found?.rewrite, 'drone shots of the beach vertical');
      expect(found?.query.aspect, isNotNull);
      expect(found?.query.scene, contains('beach'));
    });

    test('refuses a rewrite that invents what is said', () async {
      ai.reply = {'rewrite': 'says "taxes"'};
      expect(await readAs('the bit where the minister talks', ai: ai), isNull);
    });

    test('drops a description the request does not have', () async {
      ai.reply = {'rewrite': 'sunset over mountains videos'};
      final found = await readAs('hmm i want videos', ai: ai);
      expect(found?.query.scene ?? '', '');
      expect(found?.query.type.id, 'video');
    });
  });
}
