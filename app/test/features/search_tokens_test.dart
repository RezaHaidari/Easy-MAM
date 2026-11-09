import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/features/search/search_controller.dart';
import 'package:easy_mam/features/search/search_tokens.dart';
import 'package:flutter_test/flutter_test.dart';

VideoItem _item({
  String id = 'v',
  String name = 'beach.mp4',
  bool image = false,
  double duration = 90,
  int width = 1920,
  int height = 1080,
  DateTime? added,
}) => VideoItem(
  id: id,
  path: '/m/$name',
  name: name,
  addedAt: added ?? DateTime(2026, 11, 1),
  kind: image ? MediaKind.image : MediaKind.video,
  durationSec: duration,
  width: width,
  height: height,
);

void main() {
  test('filters come out of the query; the rest is the text to find', () {
    final q = ParsedQuery.parse('horse running type:video dur:>60 res:1080');
    expect(q.text, 'horse running');
    expect(q.filters.map((f) => f.token), ['type:video', 'dur:>60', 'res:1080']);
    expect(q.accepts(_item()), isTrue);
    expect(q.accepts(_item(duration: 30)), isFalse);
    expect(q.accepts(_item(width: 1280, height: 720)), isFalse);
    expect(q.accepts(_item(image: true)), isFalse);
  });

  test('said:, tag: and in: choose what is searched', () {
    expect(ParsedQuery.parse('said:goal').scope, SearchScope.speech);
    expect(ParsedQuery.parse('said:goal').text, 'goal');
    expect(ParsedQuery.parse('tag:"red car"').text, 'red car');
    expect(ParsedQuery.parse('in:visual sunset').scope, SearchScope.visual);
    // Unknown filters stay part of the text.
    expect(ParsedQuery.parse('time:12 news').text, 'time:12 news');
  });

  test('durations, aspect, names, dates and favourites', () {
    bool ok(String query, VideoItem item, {bool favorite = false}) =>
        ParsedQuery.parse(query).accepts(item, isFavorite: (_) => favorite, now: DateTime(2026, 11, 9));
    expect(ok('dur:1:00-2:00', _item(duration: 90)), isTrue);
    expect(ok('dur:<1m', _item(duration: 90)), isFalse);
    expect(ok('aspect:portrait', _item(width: 1080, height: 1920)), isTrue);
    expect(ok('aspect:portrait', _item()), isFalse);
    expect(ok('name:BEACH', _item()), isTrue);
    expect(ok('added:week', _item(added: DateTime(2026, 11, 5))), isTrue);
    expect(ok('added:week', _item(added: DateTime(2026, 10, 1))), isFalse);
    expect(ok('is:favorite', _item(), favorite: true), isTrue);
    expect(ok('is:favorite', _item()), isFalse);
    expect(ok('res:sd', _item(width: 640, height: 480)), isTrue);
  });

  test('completions offer filter names, then their values', () {
    expect(tokenSuggestions('horse ty').map((s) => s.insert), ['type:']);
    expect(tokenSuggestions('horse type:').map((s) => s.insert), ['type:video', 'type:image']);
    expect(tokenSuggestions('res:4').map((s) => s.insert), ['res:4k']);
    expect(tokenSuggestions('horse '), isEmpty);
    expect(applySuggestion('horse ty', 'type:'), 'horse type:');
    expect(applySuggestion('horse type:v', 'type:video'), 'horse type:video ');
  });

  test('the filter panel edits a query\'s tokens in place', () {
    const q = 'horse dur:>60 res:4k';
    expect(tokenValue(q, {'dur', 'duration'}), '>60');
    expect(tokenValue(q, {'aspect'}), isNull);
    expect(withToken(q, {'res', 'resolution'}, 'res', '1080'), 'horse dur:>60 res:1080');
    expect(withToken(q, {'dur', 'duration'}, 'dur', null), 'horse res:4k');
    expect(withToken('beach', {'name'}, 'name', 'two words'), 'beach name:"two words"');
    expect(tokenValue('beach name:"two words"', {'name'}), 'two words');
    expect(ParsedQuery.parse('beach name:"two words"').filters.single.kind, FilterKind.name);

    expect(hasFlag('x has:script no:proxy', 'script'), isTrue);
    expect(hasFlag('x has:script no:proxy', 'proxy'), isFalse);
    expect(hasFlag('x has:script', 'poster'), isNull);
    expect(withHasFlag('x has:script no:proxy', 'script', false), 'x no:proxy no:script');
    expect(withHasFlag('x has:script no:proxy', 'proxy', null), 'x has:script');
    expect(withHasFlag('x', 'poster', true), 'x has:poster');
  });
}
