import 'package:easy_mam/features/ask/logic/command.dart';
import 'package:easy_mam/features/ask/logic/query.dart';
import 'package:flutter_test/flutter_test.dart';

import 'match.dart';

const people = [
  AskPerson(id: 9, name: 'Maya Torres'),
  AskPerson(id: 4, name: 'Elif Yılmaz'),
  AskPerson(id: 7, name: 'Mark Rutte'),
];
AskCommand? read(String text) => readCommand(text, people: people);

void main() {
  group('Find commands: searches stay searches', () {
    for (final text in [
      'drone shots at sunset in 4K',
      'black and white photos',
      'brighter photos from last week',
      'clips of the cup final',
      'cut scenes in the stadium',
      'Mark Rutte speaking',
      'tagged with election',
      'show me videos with Maya Torres',
      'play of the day highlights',
      'interviews that mention the election',
      'trump',
      'dikey videoları göster',
      'son 7 günün videoları',
    ]) {
      test(text, () => expect(read(text), isNull));
    }
  });

  group('Find commands: tags', () {
    test('reads tags and the results they go on', () {
      expect(
        read('tag these as election'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['election'],
          },
          'target': {'kind': 'results'},
          'lang': 'en',
        }),
      );
      expect(
        read('add tags "breaking news", politics to all'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['breaking news'],
          },
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('tag it interview, studio'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['interview', 'studio'],
          },
          'target': {'kind': 'this'},
        }),
      );
      expect(
        read('add the tag archive to the second one'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['archive'],
          },
          'target': {'kind': 'nth', 'index': 1},
        }),
      );
      expect(
        read('tag #sport #final'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['sport', 'final'],
          },
          'target': {'kind': 'auto'},
        }),
      );
      expect(
        read('please tag the selected ones as approved'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['approved'],
          },
          'target': {'kind': 'selected'},
        }),
      );
      expect(
        read('remove tag draft from these'),
        matchesObject({
          'action': {
            'kind': 'untag',
            'tags': ['draft'],
          },
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('tag'),
        matchesObject({
          'action': {'kind': 'tag', 'tags': <String>[]},
        }),
      );
    });

    test('reads Turkish tags', () {
      expect(
        read("bunları 'seçim' olarak etiketle"),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['seçim'],
          },
          'target': {'kind': 'results'},
          'lang': 'tr',
        }),
      );
      expect(
        read('hepsini spor ve futbol olarak etiketle'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['spor', 'futbol'],
          },
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('etiket ekle: arşiv'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['arşiv'],
          },
          'lang': 'tr',
        }),
      );
      expect(
        read('bunu röportaj olarak etiketle'),
        matchesObject({
          'action': {
            'kind': 'tag',
            'tags': ['röportaj'],
          },
          'target': {'kind': 'this'},
        }),
      );
      expect(
        read("'taslak' etiketini kaldır"),
        matchesObject({
          'action': {
            'kind': 'untag',
            'tags': ['taslak'],
          },
        }),
      );
    });
  });

  group('Find commands: markers and trims', () {
    test("reads a marker's time and name", () {
      expect(
        read('mark 1:20 as goal'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'name': 'goal',
            'at': {'kind': 'at', 'seconds': 80},
          },
        }),
      );
      expect(
        read('add a marker at 00:01:20:05 called Penalty'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'name': 'Penalty',
            'at': {'kind': 'tc', 'value': '00:01:20:05'},
          },
        }),
      );
      expect(
        read('mark here'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'name': '',
            'at': {'kind': 'here'},
          },
        }),
      );
      expect(
        read('put a marker at 90s: "kick off"'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'name': 'kick off',
            'at': {'kind': 'at', 'seconds': 90},
          },
        }),
      );
      expect(
        read('mark 1:20 on the first one as goal'),
        matchesObject({
          'action': {'kind': 'marker', 'name': 'goal'},
          'target': {'kind': 'nth', 'index': 0},
        }),
      );
    });

    test('marks where something happens', () {
      expect(
        read("mark where she says 'welcome back'"),
        matchesObject({
          'action': {
            'kind': 'marker',
            'moments': {'said': 'welcome back'},
          },
        }),
      );
      expect(
        read('mark every time Elif appears'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'moments': {
              'person': {'id': 4},
            },
          },
        }),
      );
      expect(
        read('mark where SALE is on screen'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'moments': {'text': 'SALE'},
          },
        }),
      );
      expect(
        read('mark the moments on all'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'moments': {'found': true},
          },
          'target': {'kind': 'results'},
        }),
      );
    });

    test("reads a trim's range", () {
      expect(
        read('trim 0:10 to 0:25 as intro'),
        matchesObject({
          'action': {
            'kind': 'trim',
            'name': 'intro',
            'span': {
              'kind': 'range',
              'from': {'kind': 'at', 'seconds': 10},
              'to': {'kind': 'at', 'seconds': 25},
            },
          },
        }),
      );
      expect(
        read('add a trim from 10s to 1m5s'),
        matchesObject({
          'action': {
            'kind': 'trim',
            'span': {
              'kind': 'range',
              'from': {'seconds': 10},
              'to': {'seconds': 65},
            },
          },
        }),
      );
      expect(
        read('trim the first 30 seconds'),
        matchesObject({
          'action': {
            'kind': 'trim',
            'span': {'kind': 'head', 'seconds': 30},
          },
        }),
      );
      expect(
        read('mark 0:10-0:20 as chorus'),
        matchesObject({
          'action': {
            'kind': 'trim',
            'name': 'chorus',
            'span': {'kind': 'range'},
          },
        }),
      );
      expect(
        read('trim from here to 2:00'),
        matchesObject({
          'action': {
            'kind': 'trim',
            'span': {
              'kind': 'range',
              'from': {'kind': 'here'},
              'to': {'seconds': 120},
            },
          },
        }),
      );
    });

    test('reads Turkish markers and trims', () {
      expect(
        read("1:20'ye gol olarak işaret koy"),
        matchesObject({
          'action': {
            'kind': 'marker',
            'name': 'gol',
            'at': {'seconds': 80},
          },
          'lang': 'tr',
        }),
      );
      expect(
        read('burayı işaretle'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'at': {'kind': 'here'},
          },
        }),
      );
      expect(
        read('0:10 ile 0:25 arasını trimle'),
        matchesObject({
          'action': {
            'kind': 'trim',
            'span': {
              'kind': 'range',
              'from': {'seconds': 10},
              'to': {'seconds': 25},
            },
          },
        }),
      );
      expect(
        read('ilk 30 saniyeyi trimle'),
        matchesObject({
          'action': {
            'kind': 'trim',
            'span': {'kind': 'head', 'seconds': 30},
          },
        }),
      );
      expect(
        read("'hoş geldiniz' dediği yerleri işaretle"),
        matchesObject({
          'action': {
            'kind': 'marker',
            'moments': {'said': 'hoş geldiniz'},
          },
        }),
      );
      expect(
        read("Elif'in göründüğü yerleri işaretle"),
        matchesObject({
          'action': {
            'kind': 'marker',
            'moments': {
              'person': {'id': 4},
            },
          },
        }),
      );
    });
  });

  group('Find commands: cut and export', () {
    test('cuts a range into a new asset or a file', () {
      expect(
        read('cut 0:10 to 0:25'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'output': 'asset',
            'span': {'kind': 'range'},
          },
        }),
      );
      expect(
        read('cut the last 10 seconds and download'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'output': 'file',
            'span': {'kind': 'tail', 'seconds': 10},
          },
        }),
      );
      expect(
        read('export 1:00-1:30 as a new clip called Highlights'),
        matchesObject({
          'action': {'kind': 'cut', 'output': 'asset', 'name': 'Highlights'},
        }),
      );
      expect(
        read('download 0:05 to 0:15'),
        matchesObject({
          'action': {'kind': 'cut', 'output': 'file'},
        }),
      );
      expect(
        read('cut where he says goal'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'moments': {'said': 'goal'},
          },
        }),
      );
      expect(
        read('clip 10 seconds around 2:00'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'span': {
              'kind': 'around',
              'seconds': 10,
              'at': {'seconds': 120},
            },
          },
        }),
      );
    });

    test('reads Turkish cuts', () {
      expect(
        read('0:10 ile 0:25 arasını kes'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'output': 'asset',
            'span': {'kind': 'range'},
          },
          'lang': 'tr',
        }),
      );
      expect(
        read('son 10 saniyeyi kes ve indir'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'output': 'file',
            'span': {'kind': 'tail', 'seconds': 10},
          },
        }),
      );
      expect(
        read('1:00 1:30 arası dışa aktar'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'span': {
              'kind': 'range',
              'from': {'seconds': 60},
              'to': {'seconds': 90},
            },
          },
        }),
      );
    });

    test('cut and share: the clip is saved, then gets a link', () {
      expect(
        read('cut 0:10 to 0:25 and share'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'output': 'asset',
            'share': true,
            'span': {
              'kind': 'range',
              'from': {'seconds': 10},
              'to': {'seconds': 25},
            },
          },
        }),
      );
      expect(
        read('cut 0:10 to 0:25 and send me a link'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'share': true,
            'span': {'kind': 'range'},
          },
        }),
      );
      expect(
        read('cut the last 10 seconds with a public link'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'share': true,
            'span': {'kind': 'tail', 'seconds': 10},
          },
        }),
      );
      expect(
        read('cut where he says goal and share it'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'share': true,
            'moments': {'said': 'goal'},
          },
        }),
      );
      expect(
        read('cut 1:00 to 1:30 called Highlights and share a link'),
        matchesObject({
          'action': {'kind': 'cut', 'share': true, 'name': 'Highlights'},
        }),
      );
      // Plain cuts, and names that only contain the word, are not shared.
      expect(read('cut 0:10 to 0:25')!.action.toJson().containsKey('share'), isFalse);
      expect(
        read('cut 0:10 to 0:25 called Market share'),
        matchesObject({
          'action': {'kind': 'cut', 'name': 'Market share'},
        }),
      );
      expect(read('cut 0:10 to 0:25 called Market share')!.action.toJson().containsKey('share'), isFalse);
    });

    test('reads Turkish cut and share', () {
      expect(
        read('0:10 ile 0:25 arasını kes ve paylaş'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'share': true,
            'output': 'asset',
            'span': {'kind': 'range'},
          },
          'lang': 'tr',
        }),
      );
      expect(
        read('son 10 saniyeyi kes ve bağlantı oluştur'),
        matchesObject({
          'action': {
            'kind': 'cut',
            'share': true,
            'span': {'kind': 'tail', 'seconds': 10},
          },
        }),
      );
      expect(read('0:10 ile 0:25 arasını kes')!.action.toJson().containsKey('share'), isFalse);
    });
  });

  group('Find commands: images, ratings, open', () {
    test('reads image edits', () {
      expect(
        read('rotate it left'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'turns': 3},
          },
          'target': {'kind': 'this'},
        }),
      );
      expect(
        read('rotate these 90 degrees'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'turns': 1},
          },
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('crop to square'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'aspect': '1:1'},
          },
        }),
      );
      expect(
        read('make it black and white'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'grayscale': true},
          },
        }),
      );
      expect(
        read('make them a bit brighter'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'brightness': 10},
          },
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('flip vertically'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'flipV': true},
          },
        }),
      );
      expect(
        read('edit this photo'),
        matchesObject({
          'action': {'kind': 'image', 'edit': <String, Object?>{}},
          'target': {'kind': 'this'},
        }),
      );
      expect(
        read('bunu sola döndür'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'turns': 3},
          },
          'lang': 'tr',
        }),
      );
      expect(
        read('siyah beyaz yap'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'grayscale': true},
          },
        }),
      );
      expect(
        read('kare olarak kırp'),
        matchesObject({
          'action': {
            'kind': 'image',
            'edit': {'aspect': '1:1'},
          },
        }),
      );
      expect(
        readImageEdit('increase contrast and make it much darker'),
        const ImageEdit(contrast: 20, brightness: -40),
      );
    });

    test('reads ratings, open, download and share', () {
      expect(
        read('rate these 4 stars'),
        matchesObject({
          'action': {'kind': 'rate', 'stars': 4},
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('bunlara 5 yıldız ver'),
        matchesObject({
          'action': {'kind': 'rate', 'stars': 5},
        }),
      );
      expect(
        read('play the third one from 1:20'),
        matchesObject({
          'action': {
            'kind': 'open',
            'at': {'seconds': 80},
          },
          'target': {'kind': 'nth', 'index': 2},
        }),
      );
      expect(
        read('ikincisini aç'),
        matchesObject({
          'action': {'kind': 'open'},
          'target': {'kind': 'nth', 'index': 1},
        }),
      );
      expect(
        read('download the first 3'),
        matchesObject({
          'action': {'kind': 'download'},
          'target': {'kind': 'first', 'count': 3},
        }),
      );
      expect(
        read('share it'),
        matchesObject({
          'action': {'kind': 'share'},
          'target': {'kind': 'this'},
        }),
      );
    });
  });

  group('Find commands: a search, then an action on its results', () {
    test('splits the search from the command', () {
      expect(
        read('find drone shots at sunset and tag them aerial'),
        matchesObject({
          'search': 'find drone shots at sunset',
          'action': {
            'kind': 'tag',
            'tags': ['aerial'],
          },
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('videos with Elif Yılmaz, then mark every time Elif appears'),
        matchesObject({
          'search': 'videos with Elif Yılmaz',
          'action': {
            'kind': 'marker',
            'moments': {
              'person': {'id': 4},
            },
          },
        }),
      );
      expect(
        read("Elif videolarını bul ve 'röportaj' olarak etiketle"),
        matchesObject({
          'search': 'Elif videolarını bul',
          'action': {
            'kind': 'tag',
            'tags': ['röportaj'],
          },
          'lang': 'tr',
        }),
      );
      // Not a search followed by an action: a plain search with "and".
      expect(read('drone shots and sunsets'), isNull);
    });
  });

  group('Find commands: times', () {
    test('reads timecodes and durations', () {
      expect(readTime('1:20'), const AtTime(80));
      expect(readTime('01:02:03'), const AtTime(3723));
      expect(readTime('1 dk 20 sn'), const AtTime(80));
      expect(secondsOf(const TcTime('00:00:10:12'), 25), closeTo(10.48, 0.005));
      expect(rangeOf(const TailSpan(10), 60, 25), (start: 50.0, end: 60.0));
      expect(rangeOf(const AroundSpan(HereTime(), 5), 60, 25, 3), (start: 0.0, end: 8.0));
      expect(rangeOf(const RangeSpan(HereTime(), AtTime(40)), 60, 25), isNull);
    });
  });

  group('Find commands: unquoted phrases run to their end', () {
    test('reads several words said or written', () {
      expect(
        readCommand('trim where they say city hall'),
        matchesObject({
          'action': {
            'kind': 'trim',
            'moments': {'said': 'city hall'},
          },
        }),
      );
      expect(
        readCommand('mark where he says good evening on the first one'),
        matchesObject({
          'action': {
            'moments': {'said': 'good evening'},
          },
          'target': {'kind': 'nth', 'index': 0},
        }),
      );
      expect(
        readCommand('mark where breaking news is on screen'),
        matchesObject({
          'action': {
            'moments': {'text': 'breaking news'},
          },
        }),
      );
      expect(
        readCommand('şehir meydanı dediği yerleri işaretle'),
        matchesObject({
          'action': {
            'moments': {'said': 'şehir meydanı'},
          },
        }),
      );
    });
  });

  group('Find commands: names are kept as typed', () {
    test('keeps punctuation in a name after as', () {
      expect(
        readCommand('mark 0:02.2 as Elif Yılmaz: Good evening, and welcome to the…'),
        matchesObject({
          'action': {
            'kind': 'marker',
            'name': 'Elif Yılmaz: Good evening, and welcome to the…',
            'at': {'seconds': 2.2},
          },
        }),
      );
      expect(
        readCommand('trim from 0:10 to 0:25 as Q&A, part 2'),
        matchesObject({
          'action': {'kind': 'trim', 'name': 'Q&A, part 2'},
        }),
      );
    });
  });

  group('times written with words', () {
    test('reads “sec” and “seconds” whole, so no stray letters become the name', () {
      for (final text in [
        'cut it from 10 sec to 20 sec',
        'cut it from 10 secs to 20 secs',
        'cut from 10 seconds to 20 seconds',
        'trim it from 10 sec to 20 sec',
      ]) {
        expect(
          readCommand(text)?.action,
          matchesObject({
            'name': '',
            'span': {
              'kind': 'range',
              'from': {'seconds': 10},
              'to': {'seconds': 20},
            },
          }),
          reason: text,
        );
      }
      expect(readCommand('cut from 10 seconds to 20 seconds as Goal')?.action, matchesObject({'name': 'Goal'}));
      expect(
        readCommand('cut from 1 min to 1 min 30 sec')?.action,
        matchesObject({
          'span': {
            'from': {'seconds': 60},
            'to': {'seconds': 90},
          },
        }),
      );
      expect(
        readCommand('cut 1m20s to 1m40s')?.action,
        matchesObject({
          'name': '',
          'span': {
            'from': {'seconds': 80},
            'to': {'seconds': 100},
          },
        }),
      );
    });
  });
}
