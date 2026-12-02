import 'package:easy_mam/features/ask/logic/command.dart';
import 'package:easy_mam/features/ask/logic/query.dart';
import 'package:flutter_test/flutter_test.dart';

import 'match.dart';

const people = [AskPerson(id: 9, name: 'Maya Torres'), AskPerson(id: 4, name: 'Elif Yılmaz')];
AskCommand? read(String text) => readCommand(text, people: people);
CommandAction? action(String text) => read(text)?.action;

void main() {
  group('Work commands: searches and other actions stay what they were', () {
    for (final text in [
      'move scenes at the airport',
      'moving clouds over the city',
      'delete scenes',
      'copy the link',
      'deleted scenes from the final cut',
      'set pieces in the studio',
      'interviews about the transfer window',
      'red carpet arrivals',
      'summary of the match',
      'bağlantıyı kopyala',
    ]) {
      test(text, () {
        final c = read(text);
        const kinds = {
          CommandKind.move,
          CommandKind.delete,
          CommandKind.field,
          CommandKind.label,
          CommandKind.transfer,
          CommandKind.summarize,
        };
        expect(c == null || !kinds.contains(c.action.kind), isTrue);
      });
    }
    test('keeps the older actions', () {
      expect(action('tag these red'), const TagAction(['red']));
      expect(action('mark 1:20 as red'), matchesObject({'kind': 'marker', 'name': 'red'}));
      expect(action('remove the tag draft from all'), const UntagAction(['draft']));
      expect(action('remove the rating'), const RateAction(null));
      expect(action('export 0:10 to 0:20'), matchesObject({'kind': 'cut'}));
    });
  });

  group('Work commands: folders', () {
    test('moves and copies to a folder by name', () {
      expect(
        read('move these to Archive 2026'),
        matchesObject({
          'action': {'kind': 'move', 'folder': 'Archive 2026', 'copy': false},
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('copy the selected into the Sports folder'),
        matchesObject({
          'action': {'kind': 'move', 'folder': 'Sports', 'copy': true},
          'target': {'kind': 'selected'},
        }),
      );
      expect(
        read("move it to 'Final / Approved'"),
        matchesObject({
          'action': {'kind': 'move', 'folder': 'Final / Approved'},
          'target': {'kind': 'this'},
        }),
      );
      expect(
        read('put these in Archive'),
        matchesObject({
          'action': {'kind': 'move', 'folder': 'Archive'},
        }),
      );
    });
    test('searches first when the message names what to move', () {
      expect(
        read("move today's uploads to Archive"),
        matchesObject({
          'action': {'kind': 'move', 'folder': 'Archive'},
          'target': {'kind': 'results'},
          'search': 'today uploads',
        }),
      );
      expect(
        read('find interviews from last week and move them to Archive'),
        matchesObject({
          'action': {'kind': 'move', 'folder': 'Archive'},
          'search': 'find interviews from last week',
        }),
      );
    });
    test('asks for the folder when it is missing', () {
      expect(
        read('move these'),
        matchesObject({
          'action': {'kind': 'move', 'folder': ''},
        }),
      );
    });
    test('reads Turkish', () {
      expect(
        read('bunları Arşiv 2026 klasörüne taşı'),
        matchesObject({
          'action': {'kind': 'move', 'folder': 'Arşiv 2026', 'copy': false},
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read("seçilenleri Spor'a kopyala"),
        matchesObject({
          'action': {'kind': 'move', 'folder': 'Spor', 'copy': true},
          'target': {'kind': 'selected'},
        }),
      );
    });
  });

  group('Work commands: delete', () {
    test('deletes only the results it names', () {
      expect(
        read('delete these'),
        matchesObject({
          'action': {'kind': 'delete'},
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('delete the selected files'),
        matchesObject({
          'action': {'kind': 'delete'},
          'target': {'kind': 'selected'},
        }),
      );
      expect(read('move it to the trash')?.action.kind, isNot(CommandKind.move));
      expect(read('delete the marker at 1:20')?.action.kind, isNot(CommandKind.delete));
      expect(
        read('bunları sil'),
        matchesObject({
          'action': {'kind': 'delete'},
          'target': {'kind': 'results'},
        }),
      );
      expect(read('etiketi sil')?.action.kind, isNot(CommandKind.delete));
    });
  });

  group('Work commands: names and fields', () {
    test('renames', () {
      expect(action('rename these to Election ###'), const RenameAction('Election ###'));
      expect(action("rename it 'Final cut'"), const RenameAction('Final cut'));
      expect(action('set the title of these to Election night'), const RenameAction('Election night'));
      expect(action("bunları 'Seçim ###' olarak yeniden adlandır"), const RenameAction('Seçim ###'));
    });
    test('sets, and clears, a field', () {
      expect(
        action('set the description to Night shoot in Ankara'),
        const FieldAction('description', 'Night shoot in Ankara'),
      );
      expect(
        read('set Location of the selected to Istanbul'),
        matchesObject({
          'action': {'kind': 'field', 'field': 'Location', 'value': 'Istanbul'},
          'target': {'kind': 'selected'},
        }),
      );
      expect(action("describe it as 'Crowd at the final'"), const FieldAction('description', 'Crowd at the final'));
      expect(action('clear the description of these'), const FieldAction('description', null));
      expect(action("açıklamasını 'Gece çekimi' yap"), const FieldAction('description', 'Gece çekimi'));
      expect(action('set the marker to 1:20')?.kind, isNot(CommandKind.field));
    });
  });

  group('Work commands: labels, bookmarks, lists', () {
    test('reads colour labels', () {
      expect(
        read('label these red'),
        matchesObject({
          'action': {'kind': 'label', 'color': 'red'},
          'target': {'kind': 'results'},
        }),
      );
      expect(action('colour it blue'), const LabelAction('blue'));
      expect(action('give them a green label'), const LabelAction('green'));
      expect(action('clear the colour'), const LabelAction(null));
      expect(action('bunlara kırmızı renk ver'), const LabelAction('red'));
    });
    test('reads bookmarks', () {
      expect(action('bookmark these'), const BookmarkAction(on: true));
      expect(action('add the selected to my bookmarks'), const BookmarkAction(on: true));
      expect(action('remove it from bookmarks'), const BookmarkAction(on: false));
      expect(action('bunları yer imlerine ekle'), const BookmarkAction(on: true));
    });
    test('reads CSV, contact sheets, proxies and transfers', () {
      expect(action('export these as CSV'), const CsvAction());
      expect(action('make a contact sheet of the selected'), const SheetAction());
      expect(action('make proxies for these'), const ProxyAction());
      expect(action('transcode it'), const ProxyAction());
      expect(action('transfer these'), const TransferAction());
      expect(action('bunları csv olarak dışa aktar'), const CsvAction());
      expect(action('kontak baskısı oluştur'), const SheetAction());
    });
  });

  group("Work commands: the clip's words", () {
    test('summarises', () {
      expect(
        read('summarise it'),
        matchesObject({
          'action': {'kind': 'summarize'},
          'target': {'kind': 'this'},
        }),
      );
      expect(
        read('what are these about?'),
        matchesObject({
          'action': {'kind': 'summarize'},
          'target': {'kind': 'results'},
        }),
      );
      expect(
        read('summarize the interview with Elif'),
        matchesObject({
          'action': {'kind': 'summarize'},
          'search': 'the interview with Elif',
        }),
      );
      expect(
        read('find interviews about climate and summarise them'),
        matchesObject({
          'action': {'kind': 'summarize'},
          'search': 'find interviews about climate',
        }),
      );
      expect(action('bunu özetle'), const SummarizeAction());
    });
    test('translates', () {
      expect(action('translate the transcript to English'), const TranslateAction(TranslateWhat.transcript, 'en'));
      expect(action('translate the text on screen into Turkish'), const TranslateAction(TranslateWhat.ocr, 'tr'));
      expect(action('translate the title'), const TranslateAction(TranslateWhat.title, null));
      expect(action('transkripti İngilizceye çevir'), const TranslateAction(TranslateWhat.transcript, 'en'));
      expect(read('rotate it left')?.action.kind, CommandKind.image);
      expect(read('bunu sola çevir')?.action.kind, CommandKind.image);
    });
    test('suggests tags, titles and descriptions', () {
      expect(action('suggest tags'), const SuggestAction(SuggestWhat.tags));
      expect(action('auto-tag these'), const SuggestAction(SuggestWhat.tags));
      expect(action('write a description for it'), const SuggestAction(SuggestWhat.description));
      expect(action('suggest a better title'), const SuggestAction(SuggestWhat.title));
      expect(action('etiket öner'), const SuggestAction(SuggestWhat.tags));
    });
    test('marks chapters and key moments', () {
      expect(action('mark the chapters'), const ChaptersAction(key: false));
      expect(action('mark the key moments'), const ChaptersAction(key: true));
      expect(action('find the highlights'), const ChaptersAction(key: true));
      expect(action('önemli anları işaretle'), const ChaptersAction(key: true));
    });
  });

  group("Work commands: the quick actions' sentences read as their action", () {
    for (final (text, kind) in [
      ('summarise these', CommandKind.summarize),
      ('summarise the selected', CommandKind.summarize),
      ('suggest tags for these', CommandKind.suggest),
      ('suggest titles for the selected', CommandKind.suggest),
      ('write a description for this', CommandKind.suggest),
      ('translate the transcript of these to English', CommandKind.translate),
      ('mark the chapters of these', CommandKind.chapters),
      ('mark the key moments of this', CommandKind.chapters),
      ('move the selected to Archive', CommandKind.move),
      ('copy these to Sports', CommandKind.move),
      ('rename the selected to Final', CommandKind.rename),
      ('set the description of these to Night shoot', CommandKind.field),
      ('label the selected blue', CommandKind.label),
      ('bookmark these', CommandKind.bookmark),
      ('make a contact sheet of these', CommandKind.sheet),
      ('export the selected as CSV', CommandKind.csv),
      ('make proxies for these', CommandKind.proxy),
      ('delete the selected', CommandKind.delete),
    ]) {
      test(text, () {
        final c = read(text);
        expect(c?.action.kind, kind);
        expect(c?.search, isNull);
      });
    }
  });
}
