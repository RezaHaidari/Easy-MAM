import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_search.dart';
import 'package:easy_mam/features/cloud/search/filter_layout.dart';
import 'package:easy_mam/features/cloud/search/media_search.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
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
      expect(s.faces, [1, 4]);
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
      expect(tokenSuggestions('onte'), isEmpty); // a preview feature that is off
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
      expect(p.body, {
        'asset_name': 'river flood',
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
      const s = SearchState(ocr: 'exit', faces: [3]);
      expect(planSearch(s), isA<StructuredPlan>().having((p) => p.body, 'body', isEmpty));
      expect((planSearch(s, labs: (faces: true, ocr: true, speech: true)) as StructuredPlan).body, {
        'ocr_text': 'exit',
        'faces': [3],
      });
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
        'created',
        'people',
        'updated',
        'text',
        'faces',
        'ocr',
        'speech',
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
}
