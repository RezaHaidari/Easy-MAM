// Before a Find request is read (the web's lib/ask/language.ts): Turkish phrasing and obvious
// typos, handled only where the meaning is certain.
//
//  - Turkish: technical phrases (media types, orientation, durations, dates, frame rate, slow
//    motion, "… diyen" said, "… yazan" written, "… göster" at the end) become the English phrases
//    the reader already knows. Describing words are left exactly as typed and searched as they
//    are. Words that mean other things too (kare, görüntü, ekim, kasım …) are only read in phrases
//    where they cannot.
//  - Typos: only in a closed list of technical words and in the names of known people, one letter
//    off (a wrong, missing, extra or swapped letter), in words long enough, with exactly one
//    candidate. Time units only right after a number. Each fix is reported, so the answer can say
//    so and offer to search exactly as typed.

import '../../ai/logic/unicode.dart';
import 'json.dart';
import 'query.dart';

/// A typo fixed before searching.
class Correction with JsonValue {
  const Correction({required this.from, required this.to});

  factory Correction.fromJson(AskJson j) => Correction(from: asString(j['from']) ?? '', to: asString(j['to']) ?? '');

  final String from;
  final String to;

  @override
  AskJson toJson() => {'from': from, 'to': to};
}

/// A request after Turkish phrasing and typos were handled.
class Normalized {
  const Normalized(this.text, this.corrections);

  final String text;
  final List<Correction> corrections;

  @override
  String toString() => 'Normalized($text, $corrections)';
}

const _l = r'\p{L}\p{N}';

/// A whole word (Unicode-aware; \b does not know ç, ğ, ı, ö, ş, ü).
RegExp _word(String body) => RegExp('(?<![$_l])(?:$body)(?![$_l])', caseSensitive: false, unicode: true);

RegExp _giu(String source) => RegExp(source, caseSensitive: false, unicode: true);

/// Turkish plural and case endings on a noun ("videolar", "videoları", "videolarda").
const _suffix = '(?:lar|ler)?(?:[ıiuü]n)?(?:ı|i|u|ü|ın|in|un|ün|da|de|ta|te|daki|deki|dan|den|tan|ten|a|e|ya|ye)?';
const _num = r'(\d+(?:[.,]\d+)?|bir|iki|üç|uc|dört|dort|beş|bes|on|yirmi|otuz)';
const _trNumbers = {
  'bir': '1',
  'iki': '2',
  'üç': '3',
  'uc': '3',
  'dört': '4',
  'dort': '4',
  'beş': '5',
  'bes': '5',
  'on': '10',
  'yirmi': '20',
  'otuz': '30',
};
String _n(String v) => _trNumbers[jsLower(v)] ?? v.replaceFirst(',', '.');
const _units = {'saniye': 'seconds', 'sn': 'seconds', 'dakika': 'minutes', 'dk': 'minutes', 'saat': 'hours'};
final _unitEnding = RegExp(r'(dan|den|tan|ten|lik|lık|luk|lük)$');
String _unit(String u) => _units[fold(u).replaceFirst(_unitEnding, '')] ?? 'minutes';
const _span = {
  'gün': 'days',
  'gun': 'days',
  'hafta': 'weeks',
  'ay': 'months',
  'yıl': 'years',
  'yil': 'years',
  'sene': 'years',
};
const _months = {
  'ocak': 'january',
  'şubat': 'february',
  'subat': 'february',
  'mart': 'march',
  'nisan': 'april',
  'mayıs': 'may',
  'mayis': 'may',
  'haziran': 'june',
  'temmuz': 'july',
  'ağustos': 'august',
  'agustos': 'august',
  'eylül': 'september',
  'eylul': 'september',
  'ekim': 'october',
  'kasım': 'november',
  'kasim': 'november',
  'aralık': 'december',
  'aralik': 'december',
};
String _month(String m) => _months[jsLower(m)] ?? _months[fold(m)] ?? 'undefined';

final _videoOrClip = RegExp('video|klip', caseSensitive: false);

/// One Turkish phrase → the English phrase the reader understands; [global] replaces every match.
typedef _Rule = (RegExp re, String Function(Match m) to, bool global);

_Rule _all(RegExp re, String Function(Match m) to) => (re, to, true);
_Rule _fixed(RegExp re, String to) => (re, (_) => to, true);

/// Turkish phrase → the English phrase the reader understands. Order matters (longest first).
final List<_Rule> _turkish = [
  // Requests: the verb comes last in Turkish ("drone çekimlerini göster").
  (
    _giu(r'^(.*?)\s*(?:bana\s+)?(?:göster|goster|bul|getir|ara)(?:\s*(?:bana|lütfen|lutfen))?[.!]?\s*$'),
    (m) => 'show me ${m[1]}',
    false,
  ),
  _fixed(_word('yeni arama'), 'new search'),
  // What was said and what is written (quoted words, or the one word before).
  _all(
    _giu(r'["“]([^"”]+)["”]\s*(?:diyen|diyor|söyleyen|soyleyen|söylüyor|soyluyor|denilen)'),
    (m) => 'says "${m[1]}"',
  ),
  _all(_giu('(?<![$_l])([$_l]{3,})\\s+(?:diyen|söyleyen|soyleyen)(?![$_l])'), (m) => 'says "${m[1]}"'),
  _all(
    _giu('(?<![$_l])([$_l]{3,}?)(?:dan|den|tan|ten)\\s+(?:bahseden|söz eden|soz eden)(?![$_l])'),
    (m) => 'says "${m[1]}"',
  ),
  _all(_giu(r'["“]([^"”]+)["”]\s*(?:yazan|yazısı olan|yazisi olan|yazılı|yazili)'), (m) => 'text "${m[1]}"'),
  // "seçim hakkında konuşan", "'seçim' kelimesi geçen", "konuşmasında ekonomi geçen".
  _all(
    _giu(
      '["“\'‘]([^"”\'’]+)["”\'’]\\s*(?:hakkında|hakkinda|üzerine|uzerine)\\s+(?:konuşan|konusan|konuşulan|konusulan|konuştuğu|konustugu|röportaj\\p{L}*|haber\\p{L}*)',
    ),
    (m) => 'says "${m[1]}"',
  ),
  _all(
    _giu(
      '(?<![$_l])([$_l]{3,}(?:\\s+[$_l]{3,})?)\\s+(?:hakkında|hakkinda|üzerine|uzerine)\\s+(?:konuşan|konusan|konuşulan|konusulan|konuştuğu|konustugu)(?![$_l])',
    ),
    (m) => 'says "${m[1]}"',
  ),
  _all(
    _giu('["“\'‘]([^"”\'’]+)["”\'’]\\s*(?:kelimesi|sözü|sozu|ifadesi)?\\s*(?:geçen|gecen)(?![$_l])'),
    (m) => 'says "${m[1]}"',
  ),
  _all(
    _giu('(?<![$_l])([$_l]{3,})\\s+(?:kelimesi|sözü|sozu|ifadesi)\\s+(?:geçen|gecen)(?![$_l])'),
    (m) => 'says "${m[1]}"',
  ),
  _all(
    _giu(
      '(?<![$_l])(?:konuşmasında|konusmasinda|konuşmada|konusmada|seslendirmede)\\s+([$_l]{3,}(?:\\s+[$_l]{3,})?)\\s+(?:geçen|gecen)(?![$_l])',
    ),
    (m) => 'says "${m[1]}"',
  ),
  // "ekranda SON DAKİKA yazan", "üzerinde EXIT yazan", "SALE yazan tabelalar".
  _all(
    _giu(
      '(?<![$_l])(?:ekranda|üzerinde|uzerinde|görüntüde|goruntude|tabelada)\\s+([$_l\\d]+(?:\\s+[$_l\\d]+){0,2})\\s+(?:yazan|yazısı olan|yazisi olan|yazılı|yazili|geçen|gecen)(?![$_l])',
    ),
    (m) => 'text "${m[1]}"',
  ),
  _all(_giu('(?<![$_l])([$_l\\d]{3,})\\s+(?:yazan|yazısı olan|yazisi olan)(?![$_l])'), (m) => 'text "${m[1]}"'),
  // Sizes: "10 GB'den büyük", "500 MB'tan küçük", "1 GB üzeri".
  _all(
    _giu(
      '(?<![$_l])$_num\\s*(kb|mb|gb|tb)(?:[\'’]?(?:dan|den|tan|ten))?\\s+(?:daha\\s+)?(?:büyük|buyuk|fazla|üzeri|uzeri|üstü|ustu)(?![$_l])',
    ),
    (m) => 'bigger than ${_n(m[1]!)} ${jsUpper(m[2]!)}',
  ),
  _all(
    _giu(
      '(?<![$_l])$_num\\s*(kb|mb|gb|tb)(?:[\'’]?(?:dan|den|tan|ten))?\\s+(?:daha\\s+)?(?:küçük|kucuk|az|altı|alti)(?![$_l])',
    ),
    (m) => 'smaller than ${_n(m[1]!)} ${jsUpper(m[2]!)}',
  ),
  // Durations.
  _all(
    _giu('(?<![$_l])$_num\\s*(saniye|sn|dakika|dk|saat)(?:dan|den|tan|ten)?\\s+(?:daha\\s+)?(?:kısa|kisa|az)(?![$_l])'),
    (m) => 'shorter than ${_n(m[1]!)} ${_unit(m[2]!)}',
  ),
  _all(
    _giu('(?<![$_l])$_num\\s*(saniye|sn|dakika|dk|saat)(?:dan|den|tan|ten)?\\s+(?:daha\\s+)?(?:uzun|fazla)(?![$_l])'),
    (m) => 'longer than ${_n(m[1]!)} ${_unit(m[2]!)}',
  ),
  _all(
    _giu(
      '(?<![$_l])(?:yaklaşık|yaklasik|aşağı yukarı)\\s+$_num\\s*(saniye|sn|dakika|dk|saat)(?:lık|lik|luk|lük)?(?![$_l])',
    ),
    (m) => 'about ${_n(m[1]!)} ${_unit(m[2]!)}',
  ),
  _all(
    _giu('(?<![$_l])$_num\\s*(saniye|sn|dakika|dk|saat)(?:lık|lik|luk|lük)(?![$_l])'),
    (m) => 'about ${_n(m[1]!)} ${_unit(m[2]!)}',
  ),
  _fixed(_word('kısa\\s+(?:video|klip)$_suffix|kisa\\s+(?:video|klip)$_suffix'), 'short videos'),
  // Dates.
  _all(
    _giu('(?<![$_l])son\\s+$_num\\s+(gün|gun|hafta|ay|yıl|yil|sene)(?![$_l])'),
    (m) => 'last ${_n(m[1]!)} ${_span[fold(m[2]!)] ?? _span[m[2]!] ?? 'days'}',
  ),
  _fixed(_word('bugün|bugun'), 'today'),
  _fixed(_word('dün|dun'), 'yesterday'),
  _fixed(_word('bu hafta'), 'this week'),
  _fixed(_word('geçen hafta|gecen hafta'), 'last week'),
  _fixed(_word('bu ay'), 'this month'),
  _fixed(_word('geçen ay|gecen ay'), 'last month'),
  _fixed(_word('bu yıl|bu yil|bu sene'), 'this year'),
  _fixed(_word('geçen yıl|gecen yil|geçen sene|gecen sene'), 'last year'),
  _all(_giu('(?<![$_l])((?:19|20)\\d\\d)\\s*(?:yılında|yilinda|\'?(?:de|da|te|ta))(?![$_l])'), (m) => 'in ${m[1]}'),
  // A month only with its year, or "… ayında" ("ekim" and "kasım" are also ordinary words).
  _all(
    _giu('(?<![$_l])(${_months.keys.join('|')})\\s+((?:19|20)\\d\\d)(?![$_l])'),
    (m) => 'in ${_month(m[1]!)} ${m[2]}',
  ),
  _all(_giu('(?<![$_l])(${_months.keys.join('|')})\\s+ay(?:ında|inda|ı|i)(?![$_l])'), (m) => 'in ${_month(m[1]!)}'),
  // Picture.
  _all(_giu('(?<![$_l])(\\d{2,3})\\s*kare\\s*(?:/\\s*sn|/\\s*saniye|saniye(?:de)?)(?![$_l])'), (m) => '${m[1]} fps'),
  _fixed(_word('ağır çekim|agir cekim|yavaş çekim|yavas cekim'), 'slow motion'),
  _all(
    _word('dikey(?:\\s+(?:format|video$_suffix|klip$_suffix))?'),
    (m) => _videoOrClip.hasMatch(m[0]!) ? 'vertical videos' : 'vertical',
  ),
  _all(
    _word('yatay(?:\\s+(?:format|video$_suffix|klip$_suffix))?'),
    (m) => _videoOrClip.hasMatch(m[0]!) ? 'landscape videos' : 'landscape',
  ),
  _fixed(_word('kare format'), 'square'),
  _fixed(_word('yüksek çözünürlük|yuksek cozunurluk'), 'HD'),
  // Sound.
  _fixed(_word('stereo|stereofonik'), 'stereo'),
  // Media types (with their endings).
  _fixed(_word('video$_suffix'), 'videos'),
  _fixed(_word('klip$_suffix|klib(?:i|e|in|ini|leri|lerini)'), 'clips'),
  _fixed(_word('fotoğraf$_suffix|fotograf$_suffix|resim$_suffix|resimler$_suffix'), 'photos'),
  _fixed(_word('ses kayd(?:ı|i|ları|lari)|müzik$_suffix|muzik$_suffix'), 'audio'),
  _fixed(_word('belge$_suffix|doküman$_suffix|dokuman$_suffix'), 'documents'),
  _fixed(_word('altyazı$_suffix|altyazi$_suffix'), 'captions'),
  _fixed(_word('grafik$_suffix'), 'graphics'),
  // Refining.
  (_giu(r'^(?:sadece|yalnızca|yalnizca)\s+'), (_) => 'only ', false),
  (_giu(r'^(?:ayrıca|ayrica|bir de)\s+'), (_) => 'also ', false),
  _fixed(_word('tarihi kaldır|tarihi kaldir|tarih olmadan'), 'without the date'),
  _fixed(_word('süreyi kaldır|sureyi kaldir'), 'without the duration'),
  _fixed(_word('çözünürlüğü kaldır|cozunurlugu kaldir'), 'without the resolution'),
];

/// Turkish words that only join the sentence; dropped once the text is clearly Turkish.
final _turkishFiller =
    ('bana tüm tum bütün butun hepsi bir ve ile olan olanlar içinde icinde içeren iceren lütfen lutfen için icin gibi '
            'mi mı var en çok cok tane şu su bu çekilen cekilen çekilmiş cekilmis yüklenen yuklenen eklenen')
        .split(' ')
        .toSet();
final _distinctive = _giu(
  r'[çğıöşüİ]|(?<![\p{L}])(?:göster|goster|videolar|videoları|fotoğraf|fotograf|geçen|gecen|dakika|saniye|bugün|bugun|olan|ile|için|icin|içinde|bana|sadece|yalnızca)(?![\p{L}])',
);

bool looksTurkish(String text) => _distinctive.hasMatch(text);

/// `text.split(/(\s+)/)`: the words with the spaces between them (words at even indexes).
List<String> splitKeepingSpaces(String text) {
  final parts = <String>[];
  var last = 0;
  for (final m in RegExp(r'\s+').allMatches(text)) {
    parts
      ..add(text.substring(last, m.start))
      ..add(m[0]!);
    last = m.end;
  }
  parts.add(text.substring(last));
  return parts;
}

// ---------------------------------------------------------------- Typos

enum Slip { replaced, swapped, missing }

/// How [a] is one letter off [b]: a letter replaced, two neighbours swapped, or one missing /
/// extra (Damerau distance 1); null when it is not.
Slip? slip(String a, String b) {
  if (a == b || (a.length - b.length).abs() > 1) return null;
  if (a.length == b.length) {
    final diff = [
      for (var i = 0; i < a.length; i++)
        if (a[i] != b[i]) i,
    ];
    if (diff.length == 1) return Slip.replaced;
    return diff.length == 2 && diff[1] == diff[0] + 1 && a[diff[0]] == b[diff[1]] && a[diff[1]] == b[diff[0]]
        ? Slip.swapped
        : null;
  }
  final (short, long) = a.length < b.length ? (a, b) : (b, a);
  for (var i = 0; i < long.length; i++) {
    if (long.substring(0, i) + long.substring(i + 1) == short) return Slip.missing;
  }
  return null;
}

bool oneOff(String a, String b) => slip(a, b) != null;

/// A Turkish plural or case ending, folded (ı → i, ü → u).
final _turkishEnding = RegExp(r'^(?:lar|ler)?(?:i|u|in|un|da|de|ta|te|daki|deki|dan|den|tan|ten|a|e|ya|ye)?$');

/// Technical words that may be fixed anywhere: none of them is also an everyday describing word.
const _terms = [
  'videos',
  'video',
  'clips',
  'footage',
  'photos',
  'pictures',
  'images',
  'documents',
  'captions',
  'subtitles',
  'graphics',
  'vertical',
  'horizontal',
  'widescreen',
  'stereo',
  'surround',
  'yesterday',
  'videolar',
  'fotoğraf',
  'fotoğraflar',
  'dikey',
  'altyazı',
  'belgeler',
];

/// Time units: fixed only right after a number ("5 minuets" is 5 minutes; a "minuet" is a dance).
const _timeUnits = ['seconds', 'second', 'minutes', 'minute', 'hours', 'dakika', 'saniye'];

final _stemEnding = RegExp(r'(lar|ler)?(i|u|in|un|da|de|ta|te|daki|deki|dan|den|tan|ten|a|e|ya|ye)?$');
final _plural = RegExp(r'(lar|ler)$');

String? _fixWord(String w, List<String> list) {
  final f = fold(w);
  if (f.length < 5 || list.any((t) => fold(t) == f)) return null;
  // A plural or singular of a term is a word of its own ("stereos"), not a typo; nor is a term
  // with a Turkish ending ("videoları", "videolarda", "fotoğrafları").
  if (list.any((t) => f == '${fold(t)}s' || '${f}s' == fold(t))) return null;
  if (list.any((t) => f.startsWith(fold(t)) && _turkishEnding.hasMatch(f.substring(fold(t).length)))) return null;
  final stem = f.replaceFirst(_stemEnding, '');
  if (stem != f && list.any((t) => fold(t).replaceFirst(_plural, '') == stem.replaceFirst(_plural, ''))) return null;
  final hits = [
    for (final t in list)
      if (fold(t).length >= 5 && oneOff(f, fold(t))) t,
  ];
  return hits.length == 1 ? hits[0] : null;
}

/// How far typed words are from a name's parts: 0 exact, 1 one typing slip (a swapped, missing or
/// extra letter, in a part of five letters or more), more otherwise. A replaced letter can be
/// another person (Mara, Maya), so it never counts as a slip.
int _distance(List<String> typed, List<String> parts) {
  if (typed.length != parts.length) return 9;
  var sum = 0;
  for (var k = 0; k < typed.length; k++) {
    if (fold(typed[k]) == fold(parts[k])) continue;
    final kind = slip(fold(typed[k]), fold(parts[k]));
    sum += kind != null && kind != Slip.replaced && parts[k].length >= 5 ? 1 : 2;
  }
  return sum;
}

final _ws = RegExp(r'\s+');
final _letterEdges = RegExp(r'^[^\p{L}]+|[^\p{L}]+$', unicode: true);

/// A known person's name typed one letter off ("Maya Toress"): every name part four letters or
/// more, the whole name eight or more, one letter off in total, and nobody else as close.
String _fixNames(String text, List<AskPerson> people, List<Correction> corrections) {
  final named = [
    for (final p in people)
      if (p.name?.trim().isNotEmpty ?? false) p,
  ];
  if (named.isEmpty) return text;
  final exact = {for (final p in named) fold(p.name!)};
  final words = splitKeepingSpaces(text);
  for (var i = 0; i < words.length; i += 2) {
    for (final p in named) {
      final parts = p.name!.trim().split(_ws);
      if (parts.any((x) => x.length < 4) || p.name!.replaceAll(_ws, '').length < 8) continue;
      final span = parts.length * 2 - 1;
      if (i + span > words.length) continue;
      final chunk = words.sublist(i, i + span);
      final typed = [for (var k = 0; k < chunk.length; k += 2) chunk[k]];
      final clean = [for (final w in typed) w.replaceAll(_letterEdges, '')];
      final joined = fold(clean.join(' '));
      if (exact.contains(joined)) continue;
      if (_distance(clean, parts) != 1) continue;
      // Nobody else is as close.
      if (named.any((q) => !identical(q, p) && _distance(clean, q.name!.trim().split(_ws)) <= 1)) continue;
      corrections.add(Correction(from: clean.join(' '), to: p.name!));
      for (var k = 0; k < parts.length; k++) {
        words[i + k * 2] = typed[k].replaceFirst(clean[k], parts[k]);
      }
    }
  }
  return words.join();
}

final _apostropheEnding = RegExp('([\\p{L}\\p{N}])[\'’](?:[\\p{L}]{1,4})(?![\\p{L}])', unicode: true);
final _unitAfterNumber = RegExp(r'(\d+\s*)([\p{L}]{5,})', unicode: true);
final _longWord = RegExp(r'(?<![\p{L}\p{N}])([\p{L}]{5,})(?![\p{L}\p{N}])', unicode: true);

/// Turkish phrasing and certain typos, before the request is read. [exact] keeps what was typed
/// (no typo fixes; Turkish phrases are still understood, that is reading, not changing).
Normalized normalizeRequest(String input, {List<AskPerson> people = const [], bool exact = false}) {
  final corrections = <Correction>[];
  var text = input.trim();
  // Suffixes after an apostrophe belong to the name before them ("Trump'ın", "4K'da").
  text = text.replaceAllMapped(_apostropheEnding, (m) => m[1]!);

  if (!exact) {
    // Time units right after a number.
    text = text.replaceAllMapped(_unitAfterNumber, (m) {
      final w = m[2]!;
      final fix = _fixWord(w, _timeUnits);
      if (fix == null) return m[0]!;
      corrections.add(Correction(from: w, to: fix));
      return m[1]! + fix;
    });
    // Technical words anywhere.
    text = text.replaceAllMapped(_longWord, (m) {
      final w = m[1]!;
      final fix = _fixWord(w, _terms);
      if (fix == null) return m[0]!;
      corrections.add(Correction(from: w, to: fix));
      return fix;
    });
    text = _fixNames(text, people, corrections);
  }

  if (looksTurkish(text)) {
    for (final (re, to, global) in _turkish) {
      text = global ? text.replaceAllMapped(re, to) : text.replaceFirstMapped(re, to);
    }
    text = splitKeepingSpaces(text)
        .where((w) => !_turkishFiller.contains(lowerTr(w)))
        .join()
        .replaceAll(_ws, ' ')
        .trim();
  }
  return Normalized(text, corrections);
}
