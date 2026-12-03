import 'package:easy_mam/features/cloud/search/prompt_filters.dart';
import 'package:easy_mam/features/cloud/search/search_query.dart';
import 'package:easy_mam/shared/ui/color_labels.dart';
import 'package:flutter_test/flutter_test.dart';

/// The web's tests/unit/prompt-filters.test.ts (and the prompt part of labels.test.ts).
void main() {
  const people = [
    AskPerson(id: 9, name: 'Maya Torres'),
    AskPerson(id: 4, name: 'Elif Yılmaz'),
    AskPerson(id: 7, name: 'Maya Lindqvist'),
    AskPerson(id: 5),
  ];
  final now = DateTime(2026, 11, 16);
  const start = SearchState.empty;
  PromptResult say(
    String text, [
    SearchState base = start,
    List<AskPerson> who = people,
    bool transcript = false,
    bool ocr = false,
  ]) => applyPrompt(base, text, PromptContext(people: who, now: now, transcript: transcript, ocr: ocr));
  SearchState next(String text, [SearchState base = start]) => say(text, base).next;

  group('Prompt filters: what stays text', () {
    test('searches plain words exactly as typed', () {
      for (final text in [
        'Reza',
        'white',
        'close to the grey',
        'sunset over the bridge',
        'shots of the sign language interpreter',
        'portrait of a lady',
      ]) {
        final r = say(text);
        expect(r.understood, isFalse, reason: text);
        expect(r.next, applyTokens(start, text), reason: text);
      }
    });

    test('never reads a filter inside quotes', () {
      final r = say('"4K video"');
      expect(r.understood, isFalse);
      expect(r.next.q, '"4K video"');
      expect(r.next.type, MediaTab.all);
      final music = next('"music" longer than 10 minutes');
      expect((music.q, music.dur, music.type), ('"music"', '600-', MediaTab.all));
    });

    test('keeps typed tokens working, alone and beside a phrase', () {
      final a = next('goal type:video');
      expect((a.q, a.type), ('goal', MediaTab.video));
      final b = next('goal res:uhd longer than 2 minutes');
      expect((b.q, b.res, b.dur), ('goal', 'uhd', '120-'));
    });
  });

  group('Prompt filters: narrowing step by step', () {
    test('follows the sequence from the feedback', () {
      final reza = next('Reza');
      expect((reza.q, reza.type), ('Reza', MediaTab.all));
      final hour = next('Reza 1 hour files', reza);
      expect(hour.q, 'Reza');
      expect(hour.dur, isNotNull);
      final big = say('bigger than 10 GB', hour);
      expect(big.understood, isTrue);
      expect((big.next.q, big.next.dur, big.next.size), ('Reza', hour.dur, '10000000000-'));
      final range = next('smaller than 1 TB', big.next);
      expect((range.q, range.dur, range.size), ('Reza', hour.dur, '10000000000-1000000000000'));
      // A whole range replaces; a bound that contradicts the other side drops it.
      expect(next('between 1 and 2 GB', range).size, '1000000000-2000000000');
      expect(next('smaller than 1 GB', big.next).size, '-1000000000');
    });

    test('joins the two sides of a duration too', () {
      final long = next('longer than 10 minutes');
      expect(long.dur, '600-');
      expect(next('shorter than 1 hour', long).dur, '600-3600');
    });

    test('takes the filters out of a sentence and keeps the words', () {
      final a = next('show me videos of Reza bigger than 10 GB');
      expect((a.q, a.type, a.size), ('Reza', MediaTab.video, '10000000000-'));
      final b = next('war and peace 4K');
      expect((b.q, b.res), ('war and peace', 'uhd'));
      final c = next('goal celebration in full hd from this year');
      expect((c.q, c.res, c.created), ('goal celebration', 'fhd', '2026-01-01..2026-11-16'));
      final d = next('only 4K', start.copyWith(q: 'goal', type: MediaTab.video));
      expect((d.q, d.type, d.res), ('goal', MediaTab.video, 'uhd'));
    });

    test('new words replace the words searched, filters stay', () {
      final s = next('storm in 4K', start.copyWith(q: 'goal', dur: '600-'));
      expect((s.q, s.res, s.dur), ('storm', 'uhd', '600-'));
    });

    test('keeps the folder', () {
      final a = next('only videos', start.copyWith(q: 'goal', bin: 12));
      expect((a.q, a.bin, a.type), ('goal', 12, MediaTab.video));
      expect(
        next('clear filters', start.copyWith(q: 'goal', bin: 12, res: 'uhd', dur: '600-')),
        start.copyWith(q: 'goal', bin: 12),
      );
    });
  });

  group('Prompt filters: widening', () {
    final set = start.copyWith(
      q: 'Reza goal',
      type: MediaTab.video,
      res: 'uhd',
      size: '10000000000-',
      created: '7d',
      by: 'sara',
      bin: 3,
    );

    test('removes the part a phrase names', () {
      expect(next('remove the date', set), set.copyWith(created: null));
      expect(next('any size', set), set.copyWith(size: null));
      expect(next('remove the size', set), set.copyWith(size: null));
      expect(next('remove the size filter', set), set.copyWith(size: null));
      expect(next('without sara', set), set.copyWith(by: null));
      expect(next('remove flood', set.copyWith(tag: 'flood')), set.copyWith(tag: null));
      expect(next('remove 4K', set), set.copyWith(res: null));
      expect(next('without the uploader', set), set.copyWith(by: null));
      expect(next('remove the folder', set), set.copyWith(bin: null));
      expect(next('any type', set).type, MediaTab.all);
      expect(say('remove the date', set).understood, isTrue);
    });

    test('removes a word of the search by name', () {
      expect(next('remove Reza', set), set.copyWith(q: 'goal'));
    });

    test('removes one filter and adds another in one go', () {
      final s = next('remove the date, only full hd', set);
      expect((s.created, s.res, s.q), (null, 'fhd', 'Reza goal'));
    });

    test('leaves a search that only looks like a removal alone', () {
      final sky = say('clear sky video', set);
      expect(sky.understood, isTrue);
      expect((sky.next.q, sky.next.type), ('clear sky', MediaTab.video));
      final land = say("no man's land");
      expect((land.understood, land.next.q), (false, "no man's land"));
      expect(say('drop zone').understood, isFalse);
    });

    test('starts over', () {
      expect(next('new search', set), start.copyWith(bin: 3));
    });
  });

  group('Prompt filters: people, speech and text in the picture', () {
    test('sets a person only for a lead-in and the whole name', () {
      final a = next('with Maya Torres in 4K');
      expect((a.face, a.res, a.q), (9, 'uhd', ''));
      final b = next('interview with elif yilmaz');
      expect((b.face, b.q), (4, 'interview'));
      final c = say('Maya Torres');
      expect((c.understood, c.next.q), (false, 'Maya Torres'));
      expect(say('with Maya').understood, isFalse);
      expect(say('with Maya Torres', start, const []).next.face, isNull);
    });

    test('searches what is said or written when the server can', () {
      final said = say('clips that mention election', start, people, true, true).next;
      expect((said.q, said.type, said.transcript), ('election', MediaTab.video, true));
      final written = say('photos with text "breaking news"', start, people, true, true).next;
      expect((written.q, written.type, written.ocr), ('breaking news', MediaTab.image, true));
      final off = next('clips that mention election');
      expect((off.q, off.type, off.transcript), ('election', MediaTab.video, false));
    });
  });

  group('Colour label by prompt', () {
    PromptResult on(String text, [SearchState base = start]) =>
        applyPrompt(base, text, const PromptContext(labels: true));
    SearchState label(String text, [SearchState base = start]) => on(text, base).next;

    test('reads the label and keeps the other words', () {
      expect((label('red label').q, label('red label').label), ('', ColorLabel.red));
      final blue = label('goal with a blue label');
      expect((blue.q, blue.label), ('goal', ColorLabel.blue));
      final green = label('videos labelled green longer than 10 minutes');
      expect((green.q, green.type, green.label, green.dur), ('', MediaTab.video, ColorLabel.green, '600-'));
      expect(label('gray labels').label, ColorLabel.grey);
      expect(on('red label').understood, isTrue);
      // It narrows the search already made.
      final purple = label('purple label', start.copyWith(q: 'goal', type: MediaTab.video));
      expect((purple.q, purple.type, purple.label), ('goal', MediaTab.video, ColorLabel.purple));
    });

    test('leaves the words alone in quotes, and until labels are in use', () {
      final quoted = on('"red label"');
      expect((quoted.understood, quoted.next.q), (false, '"red label"'));
      final off = applyPrompt(start, 'red label');
      expect((off.understood, off.next.q), (false, 'red label'));
      final record = on('record label');
      expect((record.understood, record.next.q), (false, 'record label'));
      expect(on('red carpet').understood, isFalse);
    });

    test('removes the label by name', () {
      final set = start.copyWith(q: 'goal', label: ColorLabel.red, res: 'uhd');
      expect(label('remove the label', set), set.copyWith(label: null));
      expect(label('remove the red label', set), set.copyWith(label: null));
      expect(label('any label', set), set.copyWith(label: null));
      expect(label('clear filters', set), start.copyWith(q: 'goal'));
    });
  });

  group("Find's reader", () {
    test('folds accents and reads Turkish phrasing', () {
      expect(fold('Müller Yılmaz Ørsted'), 'muller yilmaz orsted');
      expect(tokens("Elif Yılmaz's"), ['elif', 'yilmaz', 's']);
      expect(normalizeRequest('10 GB\'den büyük videolar').text, 'bigger than 10 GB videos');
      expect(normalizeRequest('5 minuets').text, '5 minutes');
      expect(normalizeRequest('5 minuets', exact: true).text, '5 minuets');
    });
  });
}
