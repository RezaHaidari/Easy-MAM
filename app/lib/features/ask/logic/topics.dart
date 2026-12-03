// Ask topics (the web's lib/ask/topics.ts): conversations of requests, kept per project. A turn
// stores the message and the query it was read as; results are fetched again when a topic is
// opened. The web persists them in localStorage under [askTopicsKey]; here every type has a full
// JSON round trip and the store's changes are pure functions on the topic list.

import 'dart:math' as math;

import 'command.dart';
import 'json.dart';
import 'language.dart';
import 'media.dart';
import 'query.dart';

/// Where the web keeps the topics (zustand persist, version 1).
const askTopicsKey = 'mam.ask.topics';
const maxTopics = 60;
const maxTurns = 40;

const _keep = Object();

/// Find: search and explore. Work: act on media (the same topic, another view).
enum AskMode {
  find,
  work;

  static AskMode? byId(String? id) => values.where((m) => m.name == id).firstOrNull;
}

/// Read through an English translation (on-device), from another language.
class Translated with JsonValue {
  const Translated({required this.from, required this.text});

  factory Translated.fromJson(AskJson j) =>
      Translated(from: asString(j['from']) ?? '', text: asString(j['text']) ?? '');

  final String from;
  final String text;

  @override
  AskJson toJson() => {'from': from, 'text': text};
}

/// What was picked and open when an action was sent (asset ids), so it acts on those even after a
/// reload.
class TurnScope with JsonValue {
  const TurnScope({this.selected = const [], this.open});

  factory TurnScope.fromJson(AskJson j) {
    final open = j['open'] == null ? null : asJson(j['open']);
    return TurnScope(
      selected: asStrings(j['selected']),
      open: open == null ? null : (id: asString(open['id']) ?? '', time: asDouble(open['time']) ?? 0),
    );
  }

  final List<String> selected;
  final ({String id, double time})? open;

  @override
  AskJson toJson() => compact({
    'selected': selected,
    'open': open == null ? null : {'id': open!.id, 'time': open!.time},
  });
}

enum ClipLinkStatus {
  waiting,
  ready,
  failed;

  static ClipLinkStatus? byId(String? id) => values.where((s) => s.name == id).firstOrNull;
}

/// The public link of a clip that was cut to be shared.
class ClipLink with JsonValue {
  const ClipLink({required this.name, required this.status, this.url, this.assetId, this.error});

  factory ClipLink.fromJson(AskJson j) => ClipLink(
    name: asString(j['name']) ?? '',
    status: ClipLinkStatus.byId(asString(j['status'])) ?? ClipLinkStatus.waiting,
    url: asString(j['url']),
    assetId: asInt(j['assetId']),
    error: asString(j['error']),
  );

  final String name;
  final ClipLinkStatus status;
  final String? url;

  /// The new clip.
  final int? assetId;
  final String? error;

  @override
  AskJson toJson() => compact({'name': name, 'status': status.name, 'url': url, 'assetId': assetId, 'error': error});
}

enum OutcomeStatus {
  done,
  partial,
  failed,
  cancelled,
  undone;

  static OutcomeStatus? byId(String? id) => values.where((s) => s.name == id).firstOrNull;
}

/// What an action did.
class TurnOutcome with JsonValue {
  const TurnOutcome({required this.status, required this.text, this.ids, this.joined, this.links, this.at = 0});

  factory TurnOutcome.fromJson(AskJson j) => TurnOutcome(
    status: OutcomeStatus.byId(asString(j['status'])) ?? OutcomeStatus.done,
    text: asString(j['text']) ?? '',
    ids: j['ids'] == null ? null : asStrings(j['ids']),
    joined: asBool(j['joined']),
    links: j['links'] == null ? null : [for (final l in asList(j['links'])) ClipLink.fromJson(asJson(l))],
    at: asInt(j['at']) ?? 0,
  );

  final OutcomeStatus status;

  /// The summary, as shown.
  final String text;

  /// Assets it changed.
  final List<String>? ids;

  /// Joined with a later message (a picture edit it was merged into): nothing to try again.
  final bool? joined;

  /// "Cut … and share": the link of each new clip, as it becomes ready.
  final List<ClipLink>? links;

  /// When (milliseconds since the epoch).
  final int at;

  TurnOutcome copyWith({
    OutcomeStatus? status,
    String? text,
    Object? ids = _keep,
    Object? joined = _keep,
    Object? links = _keep,
    int? at,
  }) => TurnOutcome(
    status: status ?? this.status,
    text: text ?? this.text,
    ids: identical(ids, _keep) ? this.ids : ids as List<String>?,
    joined: identical(joined, _keep) ? this.joined : joined as bool?,
    links: identical(links, _keep) ? this.links : links as List<ClipLink>?,
    at: at ?? this.at,
  );

  @override
  AskJson toJson() => compact({
    'status': status.name,
    'text': text,
    'ids': ids,
    'joined': joined,
    'links': links == null ? null : [for (final l in links!) l.toJson()],
    'at': at,
  });
}

/// One message of a topic and how it was read.
class AskTurn with JsonValue {
  const AskTurn({
    required this.id,
    required this.prompt,
    required this.query,
    required this.refined,
    this.at = 0,
    this.context,
    this.media,
    this.corrections,
    this.exact,
    this.lang,
    this.translated,
    this.readAs,
    this.command,
    this.source,
    this.scope,
    this.outcome,
    this.spoken,
    this.joins,
    this.movedToWork,
  });

  factory AskTurn.fromJson(AskJson j) => AskTurn(
    id: asString(j['id']) ?? '',
    prompt: asString(j['prompt']) ?? '',
    query: AskQuery.fromJson(asJson(j['query'])),
    refined: asBool(j['refined']) ?? false,
    at: asInt(j['at']) ?? 0,
    context: asBool(j['context']),
    media: j['media'] == null ? null : AskMedia.fromJson(asJson(j['media'])),
    corrections: j['corrections'] == null
        ? null
        : [for (final c in asList(j['corrections'])) Correction.fromJson(asJson(c))],
    exact: asBool(j['exact']),
    lang: asString(j['lang']),
    translated: j['translated'] == null ? null : Translated.fromJson(asJson(j['translated'])),
    readAs: asString(j['readAs']),
    command: j['command'] == null ? null : AskCommand.fromJson(asJson(j['command'])),
    source: asString(j['source']),
    scope: j['scope'] == null ? null : TurnScope.fromJson(asJson(j['scope'])),
    outcome: j['outcome'] == null ? null : TurnOutcome.fromJson(asJson(j['outcome'])),
    spoken: asBool(j['spoken']),
    joins: asString(j['joins']),
    movedToWork: asBool(j['movedToWork']),
  );

  final String id;
  final String prompt;
  final AskQuery query;

  /// It refined the turn before it (else it started a new search).
  final bool refined;

  /// When it was sent (milliseconds since the epoch).
  final int at;

  /// Context was on when it was sent (off: read on its own, whatever came before).
  final bool? context;

  /// The file it searched with (name and preview; the file itself is not kept).
  final AskMedia? media;

  /// Typos fixed before searching (shown, with a way back).
  final List<Correction>? corrections;

  /// Searched exactly as typed (no typo fixes).
  final bool? exact;

  /// The language it was written in (answers follow it): "en", "tr", or another code.
  final String? lang;

  /// Read through an English translation (on-device), from another language.
  final Translated? translated;

  /// The rules found nothing; on-device AI read it as this.
  final String? readAs;

  /// An action ("tag these as …"); with `command.search`, after its own search.
  final AskCommand? command;

  /// The turn whose results the action is for.
  final String? source;

  /// What was picked and open when the action was sent.
  final TurnScope? scope;

  /// What the action did.
  final TurnOutcome? outcome;

  /// Said, not typed: an action waits for Run (speech can be misheard).
  final bool? spoken;

  /// The picture card this one joined (an undo before it runs brings that one back).
  final String? joins;

  /// Sent in Find, shown in Work: an action moved the topic there.
  final bool? movedToWork;

  /// A copy; pass null to clear a nullable part ([clearOutcome] clears the outcome).
  AskTurn copyWith({
    String? id,
    String? prompt,
    AskQuery? query,
    bool? refined,
    int? at,
    Object? context = _keep,
    Object? media = _keep,
    Object? corrections = _keep,
    Object? exact = _keep,
    Object? lang = _keep,
    Object? translated = _keep,
    Object? readAs = _keep,
    Object? command = _keep,
    Object? source = _keep,
    Object? scope = _keep,
    Object? outcome = _keep,
    Object? spoken = _keep,
    Object? joins = _keep,
    Object? movedToWork = _keep,
    bool clearOutcome = false,
  }) {
    T? pick<T>(Object? v, T? old) => identical(v, _keep) ? old : v as T?;
    return AskTurn(
      id: id ?? this.id,
      prompt: prompt ?? this.prompt,
      query: query ?? this.query,
      refined: refined ?? this.refined,
      at: at ?? this.at,
      context: pick(context, this.context),
      media: pick(media, this.media),
      corrections: pick(corrections, this.corrections),
      exact: pick(exact, this.exact),
      lang: pick(lang, this.lang),
      translated: pick(translated, this.translated),
      readAs: pick(readAs, this.readAs),
      command: pick(command, this.command),
      source: pick(source, this.source),
      scope: pick(scope, this.scope),
      outcome: clearOutcome ? null : pick(outcome, this.outcome),
      spoken: pick(spoken, this.spoken),
      joins: pick(joins, this.joins),
      movedToWork: pick(movedToWork, this.movedToWork),
    );
  }

  @override
  AskJson toJson() => compact({
    'id': id,
    'prompt': prompt,
    'query': query.toJson(),
    'refined': refined,
    'context': context,
    'media': media?.toJson(),
    'corrections': corrections == null ? null : [for (final c in corrections!) c.toJson()],
    'exact': exact,
    'lang': lang,
    'translated': translated?.toJson(),
    'readAs': readAs,
    'command': command?.toJson(),
    'source': source,
    'scope': scope?.toJson(),
    'outcome': outcome?.toJson(),
    'spoken': spoken,
    'joins': joins,
    'movedToWork': movedToWork,
    'at': at,
  });
}

/// A conversation of requests in one project.
class AskTopic with JsonValue {
  const AskTopic({
    required this.id,
    required this.project,
    this.title = '',
    this.mode,
    this.turns = const [],
    this.createdAt = 0,
    this.updatedAt = 0,
  });

  factory AskTopic.fromJson(AskJson j) => AskTopic(
    id: asString(j['id']) ?? '',
    project: asInt(j['project']) ?? 0,
    title: asString(j['title']) ?? '',
    mode: AskMode.byId(asString(j['mode'])),
    turns: [for (final t in asList(j['turns'])) AskTurn.fromJson(asJson(t))],
    createdAt: asInt(j['createdAt']) ?? 0,
    updatedAt: asInt(j['updatedAt']) ?? 0,
  );

  final String id;
  final int project;
  final String title;

  /// The tab it is shown in (null: Find).
  final AskMode? mode;
  final List<AskTurn> turns;
  final int createdAt;
  final int updatedAt;

  AskTopic copyWith({String? title, Object? mode = _keep, List<AskTurn>? turns, int? createdAt, int? updatedAt}) =>
      AskTopic(
        id: id,
        project: project,
        title: title ?? this.title,
        mode: identical(mode, _keep) ? this.mode : mode as AskMode?,
        turns: turns ?? this.turns,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  AskJson toJson() => compact({
    'id': id,
    'project': project,
    'title': title,
    'mode': mode?.name,
    'turns': [for (final t in turns) t.toJson()],
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  });
}

/// What the web persists under [askTopicsKey]: the topics, whether follow-ups refine, and the
/// dictation language ("" follows the system).
class AskTopicsState with JsonValue {
  const AskTopicsState({this.topics = const [], this.context = true, this.voiceLang = ''});

  /// Reads the state, or the zustand envelope (`{state: …, version: 1}`) the web writes.
  factory AskTopicsState.fromJson(AskJson j) {
    final s = j['state'] is Map ? asJson(j['state']) : j;
    return AskTopicsState(
      topics: [for (final t in asList(s['topics'])) AskTopic.fromJson(asJson(t))],
      context: asBool(s['context']) ?? true,
      voiceLang: asString(s['voiceLang']) ?? '',
    );
  }

  final List<AskTopic> topics;
  final bool context;
  final String voiceLang;

  AskTopicsState copyWith({List<AskTopic>? topics, bool? context, String? voiceLang}) => AskTopicsState(
    topics: topics ?? this.topics,
    context: context ?? this.context,
    voiceLang: voiceLang ?? this.voiceLang,
  );

  @override
  AskJson toJson() => {
    'topics': [for (final t in topics) t.toJson()],
    'context': context,
    'voiceLang': voiceLang,
  };
}

final _random = math.Random();
final _ws = RegExp(r'\s+');

/// A new id, as the web makes them (time and a few random letters, base 36).
String newAskId([DateTime? now]) {
  final time = (now ?? DateTime.now()).millisecondsSinceEpoch.toRadixString(36);
  final random = List.generate(5, (_) => _random.nextInt(36).toRadixString(36)).join();
  return '$time$random';
}

/// A topic's title from its first message (at most 48 characters).
String topicTitle(String prompt) {
  final t = prompt.replaceAll(_ws, ' ').trim();
  return t.length > 48 ? '${t.substring(0, 46).trimRight()}…' : t;
}

int _now() => DateTime.now().millisecondsSinceEpoch;

/// A new topic first (the list keeps [maxTopics]); returns the list and the topic's id.
(List<AskTopic>, String) createTopic(List<AskTopic> topics, int project, [AskMode mode = AskMode.find]) {
  final id = newAskId();
  final now = _now();
  final topic = AskTopic(id: id, project: project, mode: mode, createdAt: now, updatedAt: now);
  return ([topic, ...topics].take(maxTopics).toList(), id);
}

List<AskTopic> _update(List<AskTopic> topics, String topicId, AskTopic Function(AskTopic) change) => [
  for (final t in topics) t.id == topicId ? change(t) : t,
];

/// Shows a topic in the other tab (its turns and results stay).
List<AskTopic> setTopicMode(List<AskTopic> topics, String topicId, AskMode mode) =>
    _update(topics, topicId, (t) => t.copyWith(mode: mode));

/// Adds a turn (its id and time are given here); the most recently changed topic comes first.
(List<AskTopic>, String) addTurn(List<AskTopic> topics, String topicId, AskTurn turn) {
  final id = newAskId();
  final now = _now();
  final next = _update(topics, topicId, (t) {
    final turns = [...t.turns, turn.copyWith(id: id, at: now)];
    return t.copyWith(
      title: t.title.isNotEmpty ? t.title : topicTitle(turn.prompt.isNotEmpty ? turn.prompt : (turn.media?.name ?? '')),
      turns: turns.length > maxTurns ? turns.sublist(turns.length - maxTurns) : turns,
      updatedAt: now,
    );
  });
  final sorted = List.of(next)..sort((a, b) => b.updatedAt - a.updatedAt);
  return (sorted, id);
}

List<AskTopic> _updateTurn(List<AskTopic> topics, String topicId, String turnId, AskTurn Function(AskTurn) change) =>
    _update(topics, topicId, (t) => t.copyWith(turns: [for (final u in t.turns) u.id == turnId ? change(u) : u]));

/// Replaces a turn's query (a chip removed), keeping its place.
List<AskTopic> updateTurn(List<AskTopic> topics, String topicId, String turnId, AskQuery query) =>
    _updateTurn(topics, topicId, turnId, (u) => u.copyWith(query: query));

/// Changes other parts of a turn (its reading after a second look).
List<AskTopic> patchTurn(List<AskTopic> topics, String topicId, String turnId, AskTurn Function(AskTurn) patch) =>
    _updateTurn(topics, topicId, turnId, patch);

/// Records what an action did (its time is set here).
List<AskTopic> setOutcome(List<AskTopic> topics, String topicId, String turnId, TurnOutcome outcome) =>
    _updateTurn(topics, topicId, turnId, (u) => u.copyWith(outcome: outcome.copyWith(at: _now())));

List<AskTopic> renameTopic(List<AskTopic> topics, String topicId, String title) =>
    _update(topics, topicId, (t) => t.copyWith(title: topicTitle(title).isNotEmpty ? topicTitle(title) : t.title));

List<AskTopic> removeTopic(List<AskTopic> topics, String topicId) => [
  for (final t in topics)
    if (t.id != topicId) t,
];
