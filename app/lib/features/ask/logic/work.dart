// Work, when the rules do not read a message as an action or a search (the web's
// lib/ask/work.ts):
//  1. The on-device model (only when it is already on this device) rewrites it as one of the
//     sentences the rules know. The rewrite is read by the same rules and kept only when every
//     name, tag, folder or value in it comes from the message itself.
//  2. Otherwise a short "not sure" answer offers the nearest actions as sentences to finish.

import 'dart:async';

import '../../ai/logic/text.dart';
import 'command.dart';
import 'language.dart';
import 'query.dart';
import 'session.dart';
import 'topics.dart';
import 'understand.dart';

/// The system prompt of Work's model reading (as the web's).
const workSystem =
    'You read requests for Easy MAM, a media library of videos, photos and audio. The user is in "Work", where a message is an action on media, not a search. The context says what is on the screen: the action card waiting above (if any) and the results the next action is for.\n'
    'Answer with ONE command from these forms, or a reply to the waiting card, or an empty command.\n'
    'Values in CAPITALS come from the request, written exactly as there.\n'
    'Tags and markers: "tag it as X" · "remove the tag X from it" · "mark 1:20 as NAME" · "mark where they say WORDS" · "trim 0:10 to 0:25 as NAME" · "cut 0:10 to 0:25" · "cut where they say WORDS"\n'
    'Pictures: "rotate it right" (90 degrees clockwise) · "rotate it left" · "turn it upside down" · "flip it" · "crop it to square" · "crop it to 16:9" · "make it black and white" · "make it brighter" · "make it darker" · "give it more contrast" · "edit it"\n'
    'Managing: "rate it 4 stars" · "move it to FOLDER" · "copy it to FOLDER" · "delete it" · "rename it to NAME" · "set the description of it to VALUE" · "set FIELD of it to VALUE" · "label it COLOUR" · "bookmark it" · "make a contact sheet of these" · "export these as CSV" · "make proxies for it" · "download it" · "share it"\n'
    'Words: "summarise it" · "translate the transcript to LANGUAGE" · "suggest tags for it" · "suggest titles for it" · "write a description for it" · "mark the chapters" · "mark the key moments"\n'
    'Replies to the card waiting above: "yes" (run it now) · "cancel" (drop it) · "undo" (take back the last change: rollback, revert, go back, as it was).\n'
    'Say "it" for one result, "these" for all results, "the selected" for picked ones. A change to a picture that is waiting above is a picture command (it joins that card).\n'
    'If the request asks to find, show or look for media, answer an empty command.';

const workSchema = <String, Object?>{
  'type': 'object',
  'properties': {
    'command': {'type': 'string'},
  },
  'required': ['command'],
};

final _patternMarks = RegExp(r'#+|\{n\}|\{name\}');

/// The values a command carries, which must all come from the request.
List<String> _claims(AskCommand c) => switch (c.action) {
  TagAction(:final tags) || UntagAction(:final tags) => tags,
  MoveAction(:final folder) => [folder],
  RenameAction(:final pattern) => [pattern.replaceAll(_patternMarks, ' ')],
  FieldAction(:final field, :final value) => [field == 'description' ? '' : field, value ?? ''],
  MarkerAction(:final name) || TrimAction(:final name) || CutAction(:final name) => [name],
  _ => const [],
};

final _ws = RegExp(r'\s+');

/// Rewrites a message as an action with the on-device model; null when it is not ready or not sure.
/// [context] says what is on the screen (the card waiting above, the results).
Future<({AskCommand? command, CardOp? reply, String rewrite})?> readWorkWithModel(
  String text, {
  required AskAi ai,
  List<AskPerson> people = const [],
  String? context,
}) async {
  try {
    if (!await ai.modelReady()) return null;
  } catch (_) {
    return null;
  }
  final input = context != null && context.isNotEmpty ? 'Context:\n$context\n\nRequest: $text' : 'Request: $text';
  Map<String, Object?>? reply;
  try {
    reply = await ai.promptJson(workSystem, input, workSchema).timeout(askModelTimeout);
  } catch (_) {
    reply = null;
  }
  final raw = reply?['command'];
  final rewrite = raw is String ? raw.replaceAll(_ws, ' ').trim() : '';
  if (rewrite.isEmpty) return null;
  // A reply to the card above ("yes", "cancel", "undo").
  final op = readReply(rewrite);
  if (op != null) return (command: null, reply: op, rewrite: rewrite);
  final command = readCommand(rewrite, people: people);
  if (command == null || command.search != null) return null;
  if (_claims(command).any((v) => v.trim().isNotEmpty && !grounded(v, text))) return null;
  return (command: command, reply: null, rewrite: rewrite);
}

final _searchOpener = RegExp(
  r'^\s*(?:find|show|search|look for|get|bul|göster|goster|ara)\b',
  caseSensitive: false,
  unicode: true,
);
final _pointing = RegExp(
  r'(?<![\p{L}])(?:it|these|those|them|the selected|the picked|the last one|(?:this|that) one|bunu|bunları|bunlari|şunu|sunu|onu|onları|onlari|seçilen\p{L}*|secilen\p{L}*)(?![\p{L}])|(?<![\p{L}])(?:this|that)[.!?]*$',
  caseSensitive: false,
  unicode: true,
);

/// A short message that points at something on the screen ("rollback it", "make that one nicer",
/// "bunu düzelt"): in Work it is about the results or the card above, never a search of its own.
bool refersToContext(String text) {
  final t = text.trim();
  if (t.split(_ws).length > 6 || _searchOpener.hasMatch(t)) return false;
  // "that" and "this" only as a thing ("that one", "fix that"), not as in "interviews that mention…".
  return _pointing.hasMatch(t);
}

RegExp _i(String s) => RegExp(s, caseSensitive: false);
RegExp _iu(String s) => RegExp(s, caseSensitive: false, unicode: true);

/// Words that point to an action, for "did you mean" (`|` marks where the caret goes).
final _hints = <(CommandKind, RegExp, String)>[
  (CommandKind.tag, _i(r'\b(?:tags?|keywords?)\b|etiket'), 'tag these as |'),
  (CommandKind.move, _i(r'\b(?:folders?|move|organi[sz]e)\b|klasör|klasor|taşı|tasi'), 'move these to |'),
  (CommandKind.rename, _i(r'\b(?:rename|names?)\b|ad[ıi]n[ıi]|isim'), 'rename these to |'),
  (
    CommandKind.field,
    _i(r'\b(?:descriptions?|captions?|metadata)\b|açıklama|aciklama'),
    'set the description of these to |',
  ),
  (CommandKind.delete, _iu(r'\b(?:delete|trash|remove|get rid)\b|(?<![\p{L}])sil(?![\p{L}])|çöp'), 'delete these'),
  (CommandKind.marker, _i(r'\b(?:markers?|cue points?)\b|işaretçi|isaretci'), 'mark where they say |'),
  (CommandKind.cut, _iu(r'\b(?:cut|subclip|extract)\b|(?<![\p{L}])kes(?![\p{L}])'), 'cut where they say |'),
  (CommandKind.rate, _i(r'\b(?:rate|rating)\b|yıldız ver|puan'), 'rate these | stars'),
  (CommandKind.summarize, _i(r'\b(?:summar\w*|gist|recap)\b|özet|ozet'), 'summarise these'),
  (CommandKind.translate, _i(r'\btranslat\w*\b|çevir|cevir|tercüme'), 'translate the transcript to |'),
  (CommandKind.suggest, _i(r'\bsuggest\w*\b|öner|oner'), 'suggest tags for these'),
  (CommandKind.label, _i(r'\bcolou?r(?:\s+|-)?labels?\b|renk etiket'), 'label these |'),
  (CommandKind.bookmark, _i(r'\b(?:bookmarks?|favou?rites?)\b|yer im|favori'), 'bookmark these'),
  (CommandKind.sheet, _i(r'\bcontact\s*sheets?\b|kontak'), 'make a contact sheet of these'),
  (CommandKind.csv, _i(r'\b(?:csv|excel|spreadsheet)\b'), 'export these as CSV'),
];

/// Up to three actions the message may have meant, as sentences to finish (never run).
List<({CommandKind kind, String draft})> nearestActions(String text, {bool onlyNamed = false}) {
  final t = ' ${fold(text)} ';
  // A message that asks to find something is a search, whatever words it uses.
  if (onlyNamed && _searchOpener.hasMatch(text)) return [];
  final found = [
    for (final (kind, re, draft) in _hints)
      if (re.hasMatch(t) || re.hasMatch(text)) (kind: kind, draft: draft),
  ];
  if (onlyNamed) return found.take(3).toList();
  if (found.isNotEmpty) return found.take(3).toList();
  return [
    for (final (kind, _, draft) in _hints)
      if (kind == CommandKind.tag || kind == CommandKind.move || kind == CommandKind.summarize)
        (kind: kind, draft: draft),
  ].take(3).toList();
}

// ---------------------------------------------------------------- Reading in context

/// Verbs Work also reads later in a message ("90° rotate", "the first one delete", "archive tag it").
final _lateVerbs = _iu(
  r'(?<![\p{L}])(rotate|turn|flip|mirror|crop|brighten|darken|lighten|desaturate|tag|untag|rate|mark|trim|cut|download|share|move|copy|rename|delete|summari[sz]e|translate|bookmark|label|colou?r|transcode)(?![\p{L}])',
);
final _findOpener = _i(r'^\s*(?:find|show|search|look for|get)\b');

/// The edits of two picture requests together: turns add up, the rest takes the newer value.
ImageEdit mergeEdits(ImageEdit a, ImageEdit b) {
  final turns = ((a.turns ?? 0) + (b.turns ?? 0)) % 4;
  bool? flag(bool? x, bool? y) {
    final v = (x == true && y == true) ? false : (y ?? x);
    return v == true ? true : null;
  }

  return ImageEdit(
    turns: turns != 0 ? turns : null,
    flipH: flag(a.flipH, b.flipH),
    flipV: flag(a.flipV, b.flipV),
    aspect: b.aspect ?? a.aspect,
    brightness: b.brightness ?? a.brightness,
    contrast: b.contrast ?? a.contrast,
    saturation: b.saturation ?? a.saturation,
    grayscale: (b.grayscale ?? a.grayscale) == true ? true : null,
  );
}

/// How Work read a message.
class WorkReading {
  const WorkReading(this.command, {this.amends});

  final AskCommand command;

  /// It changes the picture card still waiting just above (that card is replaced by this one).
  final String? amends;
}

/// Work reads a message with the conversation in mind:
///  - the rules first, then the same message with its verb moved to the front ("90° rotate");
///  - a picture edit right after a picture card that is still waiting joins it (one card, both
///    edits), and a bare edit ("black and white", "a bit brighter") after one is read as an edit,
///    not a search.
WorkReading? readInWork(String text, {List<AskPerson> people = const [], AskTurn? last, bool images = false}) {
  var command = readCommand(text, people: people);
  if (command == null && !_findOpener.hasMatch(text)) {
    final m = _lateVerbs.firstMatch(text);
    if (m != null && m.start > 0) {
      command = readCommand(
        '${m[1]} ${text.substring(0, m.start)} ${text.substring(m.end)}'.replaceAll(_ws, ' ').trim(),
        people: people,
      );
    }
  }
  final lastCommand = last?.command;
  // A card that has not run yet (no outcome): the next edit joins it.
  final waiting = lastCommand?.action is ImageAction && last!.outcome == null ? last : null;
  if (command == null && (waiting != null || images) && text.trim().split(_ws).length <= 6) {
    final edit = readImageEdit(text);
    if (edit != null) {
      command = AskCommand(
        action: ImageAction(edit),
        target: const AutoTarget(),
        lang: looksTurkish(text) ? AskLang.tr : AskLang.en,
      );
    }
  }
  if (command == null) return null;
  final lastAction = lastCommand?.action;
  final action = command.action;
  if (waiting != null &&
      action is ImageAction &&
      command.search == null &&
      (command.target is AutoTarget || command.target is ThisTarget) &&
      lastAction is ImageAction) {
    return WorkReading(
      command.copyWith(target: lastCommand!.target, action: ImageAction(mergeEdits(lastAction.edit, action.edit))),
      amends: waiting.id,
    );
  }
  return WorkReading(command);
}
