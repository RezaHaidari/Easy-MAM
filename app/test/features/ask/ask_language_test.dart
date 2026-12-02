import 'package:easy_mam/features/ask/logic/language.dart';
import 'package:easy_mam/features/ask/logic/query.dart';
import 'package:flutter_test/flutter_test.dart';

import 'match.dart';

const people = [
  AskPerson(id: 1, name: 'Donald Trump'),
  AskPerson(id: 2, name: 'Maya Torres'),
  AskPerson(id: 3, name: 'Mara Torres'),
  AskPerson(id: 4, name: 'Elif Yılmaz'),
];
final now = DateTime(2026, 11, 17);

/// What a request is read as, after Turkish and typos are handled.
Map<String, Object?> read(String text, [bool exact = false]) {
  final n = normalizeRequest(text, people: people, exact: exact);
  return {
    ...interpret(n.text, null, AskContext(people: people, now: now)).query.toJson(),
    'corrections': [for (final c in n.corrections) c.toJson()],
  };
}

void main() {
  group('Find in Turkish', () {
    test('reads media types, orientation and dates, keeping describing words as typed', () {
      expect(
        read("son 3 gün içinde Trump'ın dikey videoları"),
        matchesObject({
          'person': {'id': 1},
          'aspect': '9:16',
          'type': 'video',
          'created': '2026-11-14..2026-11-17',
          'scene': '',
        }),
      );
      expect(
        read('geçen ay çekilen 4K röportajlar'),
        matchesObject({'res': 'uhd', 'scene': 'röportajlar', 'created': '2026-10-01..2026-10-31'}),
      );
      expect(
        read('gün batımında drone fotoğrafları'),
        matchesObject({'type': 'image', 'scene': 'gün batımında drone'}),
      );
    });

    test('reads file sizes', () {
      expect(read("10 GB'den büyük videolar"), matchesObject({'type': 'video', 'size': '10000000000-', 'scene': ''}));
      expect(read("500 MB'tan küçük fotoğraflar"), matchesObject({'type': 'image', 'size': '-500000000'}));
    });

    test('reads durations, frame rate and slow motion', () {
      expect(read('1 dakikadan kısa klipler'), matchesObject({'dur': '-60', 'type': 'video'}));
      expect(read('30 saniyeden uzun videolar'), matchesObject({'dur': '30-', 'type': 'video'}));
      expect(read('60 kare/sn yavaş çekim'), matchesObject({'fps': '50'}));
      expect(read('yaklaşık 5 dakikalık videolar'), matchesObject({'dur': '240-360'}));
    });

    test('reads what is said and what is written, and a request whose verb comes last', () {
      expect(read('"seçim" diyen röportajlar'), matchesObject({'said': 'seçim', 'scene': 'röportajlar'}));
      expect(read('seçimden bahseden haberler'), matchesObject({'said': 'seçim', 'scene': 'haberler'}));
      expect(read('"son dakika" yazan fotoğraflar'), matchesObject({'onScreen': 'son dakika', 'type': 'image'}));
      expect(normalizeRequest('stadyumda gol sevinci göster').text, 'show me stadyumda gol sevinci');
    });

    test('leaves words that mean other things alone', () {
      // "kare" (frame / square), "ekim" (October / sowing), "kasım" (November / a name) need context.
      expect(read('kare çerçeve içinde logo')['aspect'], isNull);
      expect(read('ekim tarlası')['created'], isNull);
      expect(read('Kasım ile röportaj')['created'], isNull);
      expect(read('ekim 2024 maç özetleri')['created'], '2024-10-01..2024-10-31');
      // English requests are not touched by the Turkish reading.
      expect(looksTurkish('father and son interview'), isFalse);
      expect(read('father and son interview')['scene'], 'father son interview');
    });
  });

  group('Find: typos, only when certain', () {
    test('fixes technical words one letter off, and says so', () {
      expect(
        read('drone vidoes in 4K'),
        matchesObject({
          'type': 'video',
          'scene': 'drone',
          'corrections': [
            {'from': 'vidoes', 'to': 'videos'},
          ],
        }),
      );
      expect(
        read('verical clips'),
        matchesObject({
          'aspect': '9:16',
          'corrections': [
            {'from': 'verical', 'to': 'vertical'},
          ],
        }),
      );
      expect(
        read('longer than 5 minuets'),
        matchesObject({
          'dur': '300-',
          'corrections': [
            {'from': 'minuets', 'to': 'minutes'},
          ],
        }),
      );
    });

    test('never changes a word that could mean something else', () {
      // A minuet is a dance unless it follows a number; portraits and stereos are words of their own.
      expect(read('minuet dance')['corrections'], isEmpty);
      expect(read('portraits of artists'), matchesObject({'scene': 'portraits artists', 'corrections': <Object>[]}));
      expect(read('old stereos')['corrections'], isEmpty);
      expect(read('vids'), matchesObject({'corrections': <Object>[]}));
      // Turkish endings on a known word are correct Turkish, not typos.
      for (final w in ['videoları', 'videolarda', 'fotoğrafları', 'videoda', 'altyazıları']) {
        expect(normalizeRequest('stadyum $w').corrections, isEmpty, reason: w);
      }
    });

    test("fixes a known person's name only for a typing slip, and only when nobody else is as close", () {
      expect(
        read('Maya Torers interview'),
        matchesObject({
          'person': {'id': 2},
          'corrections': [
            {'from': 'Maya Torers', 'to': 'Maya Torres'},
          ],
        }),
      );
      expect(
        read('Dnoald Trump'),
        matchesObject({
          'person': {'id': 1},
          'corrections': [
            {'from': 'Dnoald Trump', 'to': 'Donald Trump'},
          ],
        }),
      );
      // One letter replaced by another can be someone else: never "fixed".
      expect(read('Maya Torrez')['corrections'], isEmpty);
      // Mara and Maya are both known: an exact name is never changed.
      expect(
        read('Mara Torres'),
        matchesObject({
          'person': {'id': 3},
          'corrections': <Object>[],
        }),
      );
    });

    test('searches exactly as typed when asked', () {
      expect(read('drone vidoes', true), matchesObject({'scene': 'drone vidoes', 'corrections': <Object>[]}));
    });

    test('knows a slip from a different word', () {
      expect(slip('vidoes', 'videos'), Slip.swapped);
      expect(slip('verical', 'vertical'), Slip.missing);
      expect(slip('torrez', 'torres'), Slip.replaced);
      expect(slip('stadium', 'studios'), isNull);
    });
  });

  group('Turkish: possessive endings and new phrasings', () {
    test('reads videolarını, klibi and what is said or written', () {
      AskQuery read(String s) => interpret(normalizeRequest(s).text).query;
      expect(read('Interview videolarını bul'), matchesObject({'type': 'video', 'scene': 'Interview'}));
      expect(read('seçim hakkında konuşan videolar'), matchesObject({'said': 'seçim', 'type': 'video'}));
      expect(read("'ekonomi' kelimesi geçen klipler"), matchesObject({'said': 'ekonomi', 'type': 'video'}));
      expect(read('ekranda son dakika yazan videolar'), matchesObject({'onScreen': 'son dakika', 'type': 'video'}));
      expect(read('SALE yazan fotoğraflar'), matchesObject({'onScreen': 'SALE', 'type': 'image'}));
    });
  });
}
