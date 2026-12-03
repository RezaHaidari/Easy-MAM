import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_search.dart';
import 'package:easy_mam/features/cloud/search/filter_layout.dart';
import 'package:easy_mam/features/cloud/search/media_search.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:easy_mam/shared/ui/color_labels.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  group('the search as a query string (the web URL)', () {
    test('round-trips, canonical and with defaults left out', () {
      const s = SearchState(
        q: 'flood',
        type: MediaTab.video,
        dur: '2m-10m',
        res: 'uhd',
        created: '7d',
        has: ['proxy', 'no-qc'],
        meta: {'501': 'Final', '12': 'News'},
        sort: SortKey.newest,
      );
      final qs = s.serialize();
      expect(
        qs,
        'q=flood&type=video&dur=2m-10m&res=uhd&created=7d&has=no-qc%2Cproxy&m.12=News&m.501=Final&sort=newest',
      );
      expect(SearchState.parse(qs), s);
      expect(SearchState.empty.serialize(), '');
      // Sort and view do not change the request.
      expect(s.copyWith(sort: SortKey.oldest, view: ViewMode.list).requestKey, s.requestKey);
    });

    test('drops what it does not know', () {
      final s = SearchState.parse(
        'type=films&dur=abc&res=8k&fps=x&ach=-2&has=proxy,nope&created=..&sort=up&view=wall&face=4,1,4,x',
      );
      expect(s.type, MediaTab.all);
      expect([s.dur, s.res, s.fps, s.ach, s.created], everyElement(isNull));
      expect(s.has, ['proxy']);
      expect(s.sort, SortKey.relevance);
      expect(s.view, isNull);
      // Older links could name several people; a person search takes one.
      expect(s.faces, [1]);
      expect(s.face, 1);
      expect(SearchState.parse('dur=30-&created=2026-01-01..').dur, '30-');
    });

    test('the view a tab opens in', () {
      expect(const SearchState(type: MediaTab.image).effectiveView, ViewMode.justified);
      expect(const SearchState(type: MediaTab.audio).effectiveView, ViewMode.list);
      expect(const SearchState().effectiveView, ViewMode.grid);
    });
  });

  group('typed filters in the search box', () {
    test('become filters; the rest is the text', () {
      final s = applyTokens(
        SearchState.empty,
        'flood type:clips dur:>2m res:4k created:7d tag:"breaking news" has:proxy no:qc',
      );
      expect(s.q, 'flood');
      expect(s.type, MediaTab.video);
      expect(s.dur, '120-');
      expect(s.res, 'uhd');
      expect(s.created, '7d');
      expect(s.tag, 'breaking news');
      expect(s.has, ['proxy', 'no-qc']);
      // Unknown keys and bad values stay as text; a flag replaces its negation.
      final t = applyTokens(const SearchState(has: ['qc']), 'foo:bar dur:soon no:qc');
      expect(t.q, 'foo:bar dur:soon');
      expect(t.has, ['no-qc']);
      expect(parseDurationFilter('30s-2m'), '30s-2m'); // a bucket
      expect(parseDurationFilter('45s-3m'), '45-180');
      expect(parseDurationFilter('<1:30'), '-90');
      expect(parseDurationValue('1h30m'), 5400);
    });

    test('are completed as they are typed', () {
      expect([for (final t in tokenSuggestions('flood ty')) t.insert], ['type:']);
      expect([for (final t in tokenSuggestions('res:')) t.label], ['res:sd', 'res:hd', 'res:fhd', 'res:uhd']);
      expect(tokenSuggestions('onte'), isEmpty); // a server feature that is off
      expect(tokenSuggestions('onte', labs: (faces: false, ocr: true, speech: false)), isNotEmpty);
    });
  });

  group('the request', () {
    final now = DateTime(2026, 11, 9);

    test('words alone search everything; any filter the structured search', () {
      expect(planSearch(SearchState.empty), isA<StructuredPlan>().having((p) => p.body, 'body', isEmpty));
      expect(planSearch(const SearchState(q: 'flood')), isA<TextPlan>().having((p) => p.text, 'text', 'flood'));
      expect(planSearch(const SearchState(q: 'sunset', visual: true, res: 'hd')), isA<VectorPlan>());
      final plan = planSearch(
        const SearchState(
          q: 'flood',
          name: 'river',
          type: MediaTab.video,
          dur: 'gt1h',
          res: 'fhd',
          fps: '29.97',
          ach: 6,
          created: '7d',
          updated: '2026-01-01..2026-02-01',
          has: ['proxy', 'no-completed'],
          marker: 'goal',
          by: 'sam',
          meta: {'1': 'Ana', '2': '42'},
          bin: 10,
        ),
        metaTypes: {'1': 4, '2': 1},
        now: now,
      );
      expect(plan, isA<StructuredPlan>());
      final p = plan as StructuredPlan;
      expect(p.parentBin, 10);
      expect(p.nameTerms, ['flood']);
      expect(p.body, {
        // The longest name term goes to the server; the rest are matched on the names.
        'asset_name': 'river',
        'trimpoint': 'goal',
        'created_by': 'sam',
        'type': 'Video',
        'duration_min': '3600',
        'height_min': '1080',
        'height_max': '2159',
        'fps_min': '29.96',
        'fps_max': '29.98',
        'audio_channels_min': '6',
        'create_date_min': '2026-11-02T00:00',
        'create_date_max': '2026-11-09T23:59:59',
        'update_date_min': '2026-01-01T00:00',
        'update_date_max': '2026-02-01T23:59:59',
        'has_proxy': true,
        'not_complated': true,
        'userdefined_filter_list': [
          {'id_metadata_group_relation': 1, 'metatype': 4, 'value1': 'Ana'},
          {'id_metadata_group_relation': 2, 'metatype': 1, 'value1': 42},
        ],
      });
    });

    test('Graphics merges a search per graphics type; preview filters only while on', () {
      final union = planSearch(const SearchState(type: MediaTab.graphics)) as UnionPlan;
      expect(union.bodies, [
        {'type': 'CG_Item'},
        {'type': 'VGX'},
        {'type': 'VMY'},
        {'format': 'vmy'},
      ]);
      final withFormat = planSearch(const SearchState(type: MediaTab.graphics, format: 'vgx')) as UnionPlan;
      expect(withFormat.bodies.length, 3);
      const s = SearchState(q: 'exit', ocr: true, faces: [3]);
      expect(planSearch(s), isA<TextPlan>().having((p) => p.ocr, 'ocr', isFalse));
      final face = planSearch(s, labs: (faces: true, ocr: true, speech: true));
      expect(face, isA<FacePlan>().having((p) => p.personId, 'person', 3));
      final text = planSearch(s.copyWith(faces: null), labs: (faces: true, ocr: true, speech: true));
      expect(text, isA<TextPlan>().having((p) => p.ocr, 'ocr', isTrue));
    });
  });

  group('chips and summaries', () {
    test('every active filter is a chip that removes itself', () {
      const s = SearchState(
        q: 'flood',
        type: MediaTab.video,
        dur: '30-',
        created: '2026-01-01..2026-01-31',
        has: ['no-proxy'],
        meta: {'1': 'Ana'},
        bin: 10,
      );
      final chips = activeChips(l, s, metaNames: {'1': 'Reporter'}, folderName: 'Projects');
      expect(
        [for (final c in chips) '${c.label}: ${c.value}'],
        [
          'In folder: Projects',
          'Duration: over 30 s',
          'Created: 2026-01-01 → 2026-01-31',
          'State: No proxy',
          'Reporter: Ana',
        ],
      );
      expect(chips.first.remove(s).bin, isNull);
      expect(chips.last.remove(s).meta, isEmpty);
      expect(s.clearFilters(), const SearchState(q: 'flood', type: MediaTab.video));
      expect(durationLabel(l, '60-600'), '1 min – 10 min');
      expect(dateLabel(l, '7d'), 'last 7 days');
      expect(
        summarizeSearch(l, const SearchState(q: 'flood', type: MediaTab.video, dur: 'gt1h')),
        '“flood” · Video · Duration Over 1 hour',
      );
      expect(summarizeSearch(l, SearchState.empty), 'Everything');
    });
  });

  group('the filter panel layout', () {
    test('old layouts get new sections in their default place; metadata groups take the slot', () {
      final layout = FilterLayout.fromJson({
        'custom': true,
        'order': ['state', 'text', 'duration'],
        'hidden': ['fps'],
      });
      // Each missing section goes after its nearest default predecessor that is there.
      expect(layout.order.take(9), [
        'state',
        'metadata',
        'rating',
        'label',
        'created',
        'people',
        'updated',
        'text',
        'faces',
      ]);
      expect(layout.order.toSet(), FilterLayout.defaultOrder.toSet());
      expect(layout.hidden, ['fps']);
      expect(arrangeSections(['created', 'meta:Story', 'text', 'state'], FilterLayout.defaultOrder), [
        'text',
        'state',
        'meta:Story',
        'created',
      ]);
      expect(FilterLayout.fromJson(null).order, FilterLayout.defaultOrder);
    });
  });

  group('find by media', () {
    test('matches are ranked, summarised and exported', () {
      const asset = CloudAsset(id: 1, name: 'a, "b".mp4', kind: CloudMediaKind.video);
      MatchSegment seg(String k, double a, double b, int score) =>
          MatchSegment(key: k, libStart: a, libEnd: b, srcStart: 0, duration: b - a, score: score);
      final one = matchedAsset(asset, [seg('x', 10, 20, 72), seg('y', 15, 30, 91)]);
      expect(one.best, 91);
      expect(one.segments.first.key, 'y');
      expect(one.matchedTime, 20); // overlaps once
      final sum = summarizeMatches([one]);
      expect(sum.segments, 2);
      expect(sum.strong, 1);
      expect(quality(91), MatchQuality.strong);
      expect(quality(70), MatchQuality.good);
      expect(quality(50), MatchQuality.weak);
      expect(matchesCsv([one]).split('\n')[1], '1,1,"a, ""b"".mp4",91,15,30,0,15');
    });
  });

  test('results sort by name with numbers in order', () {
    CloudAsset a(int id, String name) => CloudAsset(id: id, name: name, kind: CloudMediaKind.video);
    expect(
      [
        for (final x in sortResults([a(1, 'clip10'), a(2, 'Clip2'), a(3, 'clip1')], SortKey.name)) x.id,
      ],
      [3, 2, 1],
    );
  });

  // ---- from the web's tests/unit/search.test.ts and labels.test.ts (file size, colour labels,
  // rating, bookmarks, name terms) ----

  group('file size', () {
    final now = DateTime(2026, 11, 3, 12);

    test('resolves file sizes, in decimal units', () {
      expect(sizeRange('10000000000-'), (min: 10000000000, max: null));
      expect(sizeRange('-'), isNull);
      expect(sizeBytes(10, 'GB'), 10000000000);
      expect(sizeBytes(1.5, 'tb'), 1500000000000);
      expect(sizeBytes(3, 'furlongs'), isNull);
      expect(sizeLabel(l, '10000000000-'), 'over 10 GB');
      expect(sizeLabel(l, '-500000000'), 'under 500 MB');
      expect(sizeLabel(l, '1500000000-1000000000000'), '1.5 GB – 1 TB');
    });

    test('joins size bounds into one range, the newer bound winning a contradiction', () {
      final over = mergeSize(null, (min: 10000000000, max: null));
      expect(over, '10000000000-');
      expect(mergeSize(over, (min: null, max: 1000000000000)), '10000000000-1000000000000');
      expect(mergeSize(over, (min: 20000000000, max: null)), '20000000000-');
      expect(mergeSize(over, (min: null, max: 1000000000)), '-1000000000');
      expect(mergeDuration('600-', '-3600'), '600-3600');
      expect(mergeDuration('600-', '-300'), '-300');
      expect(mergeDuration('600-', '30-60'), '30-60');
    });

    test('sends the size and checks it on the results too, for servers without the filter', () {
      final body = structuredBody(const SearchState(size: '1000000000-10000000000'), now: now);
      expect(body, {'file_size_min': '1000000000', 'file_size_max': '10000000000'});
      final fits = sizeCheck(body)!;
      expect([for (final n in [500e6, 1e9, 5e9, 10e9, 11e9]) fits(n.toInt())], [false, true, true, true, false]);
      expect(fits(null), isFalse);
      expect(sizeCheck({'asset_name': 'storm'}), isNull);
      expect(const SearchState(size: '-100000000').hasFilters, isTrue);
      expect(SearchState.parse(const SearchState(size: '10000000000-').serialize()).size, '10000000000-');
      expect(SearchState.parse('size=big').size, isNull);
      const sized = SearchState(size: '10000000000-');
      final chip = activeChips(l, sized).firstWhere((c) => c.id == 'size');
      expect((chip.label, chip.value), ('Size', 'over 10 GB'));
      expect(chip.remove(sized).size, isNull);
    });

    test('is typed as a token', () {
      expect(parseSizeFilter('>10gb'), '10000000000-');
      expect(parseSizeFilter('<500mb'), '-500000000');
      expect(parseSizeFilter('1gb-1tb'), '1000000000-1000000000000');
      expect(parseSizeFilter('>1.5GB'), '1500000000-');
      expect(parseSizeFilter('10gb-1gb'), isNull);
      expect(parseSizeFilter('large'), isNull);
      final s = applyTokens(SearchState.empty, 'storm size:>10gb');
      expect((s.q, s.size), ('storm', '10000000000-'));
      expect([for (final t in tokenSuggestions('size:>1')) t.label], ['size:>10gb']);
    });
  });

  group('colour label in a search', () {
    test('round-trips through the query string and is part of the request', () {
      const state = SearchState(q: 'goal', label: ColorLabel.red);
      expect(state.serialize(), contains('label=red'));
      expect(SearchState.parse(state.serialize()).label, ColorLabel.red);
      expect(SearchState.parse('label=pink').label, isNull);
      expect(state.requestKey, isNot(const SearchState(q: 'goal', label: ColorLabel.blue).requestKey));
    });

    test('is a search of its own, shown as a pill that can be removed', () {
      const state = SearchState(label: ColorLabel.red);
      expect(state.isEmpty, isFalse);
      // Not a server filter: text beside it is still searched everywhere, not only in names.
      expect(state.hasFilters, isFalse);
      final chip = activeChips(l, state).firstWhere((c) => c.id == 'label');
      expect((chip.label, chip.value), ('Label', 'Red'));
      expect(chip.remove(state).label, isNull);
      expect(const SearchState(q: 'goal', label: ColorLabel.red, res: 'uhd').clearFilters().q, 'goal');
      expect(const SearchState(q: 'goal', label: ColorLabel.red).clearFilters().label, isNull);
    });

    test('starts from the labelled assets when the label stands alone', () {
      const alone = SearchState(label: ColorLabel.red);
      final a = withLabel(alone, planSearch(alone), [7, 30]) as LabelledPlan;
      expect(a.ids, [7, 30]);
      expect((a.type, a.within), (null, null));
      const photos = SearchState(label: ColorLabel.red, type: MediaTab.image);
      final b = withLabel(photos, planSearch(photos), [7, 30]) as LabelledPlan;
      expect(b.ids, [7, 30]);
      expect((b.type, b.within), (MediaTab.image, null));
      // No labelled asset: nothing to search in.
      const words = SearchState(q: 'goal', label: ColorLabel.red);
      final c = withLabel(words, planSearch(words), []) as LabelledPlan;
      expect(c.ids, isEmpty);
      expect(c.within, isNull);
    });

    test('keeps the labelled results of the search when there are words or filters', () {
      const words = SearchState(q: 'goal', label: ColorLabel.red);
      final plan = planSearch(words);
      final a = withLabel(words, plan, [7, 30]) as LabelledPlan;
      expect(a.ids, [7, 30]);
      expect(a.within, same(plan));
      const filtered = SearchState(res: 'uhd', label: ColorLabel.red);
      expect((withLabel(filtered, planSearch(filtered), [7]) as LabelledPlan).within, isA<StructuredPlan>());
      // Without a label the plan is untouched.
      expect(withLabel(const SearchState(q: 'goal'), plan, [7]), same(plan));
      final many = [for (var i = 1; i <= labelSearchLimit + 20; i++) i];
      expect((withLabel(words, plan, many) as LabelledPlan).ids, hasLength(labelSearchLimit));
    });

    test('is typed as a token', () {
      final a = applyTokens(SearchState.empty, 'goal label:red');
      expect((a.q, a.label), ('goal', ColorLabel.red));
      final b = applyTokens(SearchState.empty, 'label:gray');
      expect((b.q, b.label), ('', ColorLabel.grey));
      expect(applyTokens(SearchState.empty, 'label:pink').q, 'label:pink');
      expect([for (final t in tokenSuggestions('label:gr')) t.label], ['label:green', 'label:grey']);
    });
  });

  group('rating, bookmarks, people and names', () {
    test('a rating is a filter, searched as one part per star count', () {
      const s = SearchState(q: 'goal', rating: 4);
      expect(s.hasFilters, isTrue);
      expect(SearchState.parse(s.serialize()).rating, 4);
      expect(SearchState.parse('rating=7').rating, isNull);
      final chip = activeChips(l, s).firstWhere((c) => c.id == 'rating');
      expect((chip.label, chip.value), ('Rating', '★★★★ or more'));
      expect(activeChips(l, const SearchState(rating: 5)).single.value, '★★★★★');
      // Without the project's Rating field the filter is left out.
      expect(planSearch(s), isA<StructuredPlan>());
      final plan = planSearch(s, rating: (relation: 77, metatype: 1)) as UnionPlan;
      expect(plan.ratings, [5, 4]);
      expect([for (final b in plan.bodies) b['userdefined_filter_list']], [
        [
          {'id_metadata_group_relation': 77, 'metatype': 1, 'value1': 5},
        ],
        [
          {'id_metadata_group_relation': 77, 'metatype': 1, 'value1': 4},
        ],
      ]);
      expect(plan.bodies.first['asset_name'], 'goal');
    });

    test('bookmarks are one nullable flag', () {
      expect(structuredBody(const SearchState(has: ['bookmarked'])), {'is_favorite': true});
      expect(structuredBody(const SearchState(has: ['no-bookmarked'])), {'is_favorite': false});
      expect(applyTokens(SearchState.empty, 'has:bookmarked').has, ['bookmarked']);
      expect(activeChips(l, const SearchState(has: ['no-bookmarked'])).single.value, 'Not bookmarked');
    });

    test('a person search stands on its own; older links join their words to the text', () {
      final s = SearchState.parse('q=goal&face=9&speech=welcome%20back&ocr=exit');
      expect((s.q, s.face, s.transcript, s.ocr), ('goal welcome back exit', 9, true, true));
      expect(SearchState.parse('ocr=1&tr=1').q, '');
      expect(const SearchState(faces: [9], ocr: true, transcript: true).serialize(), 'face=9&ocr=1&tr=1');
      expect(planSearch(const SearchState(q: 'x', faces: [9], res: 'uhd'), labs: (faces: true, ocr: false, speech: false)),
          isA<FacePlan>());
      final said = applyTokens(SearchState.empty, 'goal said:"welcome back" ontext:exit');
      expect((said.q, said.transcript, said.ocr), ('goal welcome back exit', true, true));
      final text = planSearch(said, labs: (faces: false, ocr: true, speech: true)) as TextPlan;
      expect((text.text, text.transcript, text.ocr), ('goal welcome back exit', true, true));
      final off = planSearch(said) as TextPlan;
      expect((off.transcript, off.ocr), (false, false));
    });

    test('every word must be in the name; the longest goes to the server', () {
      expect(nameTerms(const SearchState(q: 'goal "final whistle" Goal', name: 'derby')), [
        'derby',
        'goal',
        'final whistle',
      ]);
      expect(nameTerms(const SearchState(q: 'storm stormy')), ['stormy']);
      final m = nameMatch(const SearchState(q: 'goal "final whistle"'));
      expect(m.name, 'final whistle');
      expect(m.rest, ['goal']);
      expect(nameHasTerms('Final Whistle - GOAL.mp4', ['goal', 'final whistle']), isTrue);
      expect(nameHasTerms('Final.mp4', ['goal']), isFalse);
      final plan = planSearch(const SearchState(q: 'storm river', type: MediaTab.video)) as StructuredPlan;
      expect(plan.body['asset_name'], 'storm');
      expect(plan.nameTerms, ['river']);
    });
  });
}
