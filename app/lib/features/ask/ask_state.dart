import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/json.dart';
import '../../data/db/item_store.dart';
import '../library/library_controller.dart';
import '../../data/cloud/cloud_models.dart';
import 'logic/command.dart';
import 'logic/query.dart';
import 'logic/run.dart';
import 'logic/session.dart';
import 'logic/topics.dart';

/// The device's preferences store (topics, the panel's state), or null in tests without one.
ItemStore? _store(Ref ref) {
  try {
    return ref.read(libraryProvider).store;
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------- Topics

/// Ask topics with the composer's two settings (the web's `useAskTopics`, kept in
/// `mam.ask.topics`): conversations of requests, per project, on this device.
class AskTopicsState {
  const AskTopicsState({this.topics = const [], this.context = true, this.voiceLang = ''});

  final List<AskTopic> topics;

  /// Follow-ups may refine the answer before them (else every message is a search of its own).
  final bool context;

  /// Dictation language ("" follows the system).
  final String voiceLang;

  AskTopicsState copyWith({List<AskTopic>? topics, bool? context, String? voiceLang}) => AskTopicsState(
    topics: topics ?? this.topics,
    context: context ?? this.context,
    voiceLang: voiceLang ?? this.voiceLang,
  );

  AskTopic? byId(String? id) => id == null ? null : topics.where((t) => t.id == id).firstOrNull;
}

final askTopicsProvider = NotifierProvider<AskTopicsStore, AskTopicsState>(AskTopicsStore.new);

class AskTopicsStore extends Notifier<AskTopicsState> {
  static const key = 'mam.ask.topics';
  static const maxTopics = 60;
  static const maxTurns = 40;

  @override
  AskTopicsState build() {
    final raw = asJsonMap(_store(ref)?.readPref(key));
    if (raw.isEmpty) return const AskTopicsState();
    return AskTopicsState(
      topics: [
        for (final t in asJsonList(raw['topics']))
          if (_read(t) case final topic?) topic,
      ],
      context: raw['context'] != false,
      voiceLang: raw['voiceLang'] is String ? raw['voiceLang'] as String : '',
    );
  }

  static AskTopic? _read(Object? json) {
    try {
      return AskTopic.fromJson(asJsonMap(json));
    } catch (_) {
      return null;
    }
  }

  void _set(AskTopicsState next) {
    state = next;
    _store(ref)?.writePref(key, {
      'topics': [for (final t in next.topics) t.toJson()],
      'context': next.context,
      'voiceLang': next.voiceLang,
    });
  }

  static final _random = math.Random();
  static String uid() =>
      '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 30).toRadixString(36).padLeft(5, '0').substring(0, 5)}';

  static String titleOf(String prompt) {
    final t = prompt.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > 48 ? '${t.substring(0, 46).trimRight()}…' : t;
  }

  void setContext(bool on) => _set(state.copyWith(context: on));
  void setVoiceLang(String code) => _set(state.copyWith(voiceLang: code));

  /// A new, empty topic of [project]; its id.
  String create(int project, {AskMode mode = AskMode.find}) {
    final id = uid();
    final now = DateTime.now().millisecondsSinceEpoch;
    _set(
      state.copyWith(
        topics: [
          AskTopic(id: id, project: project, title: '', mode: mode, turns: const [], createdAt: now, updatedAt: now),
          ...state.topics,
        ].take(maxTopics).toList(),
      ),
    );
    return id;
  }

  void _topic(String id, AskTopic Function(AskTopic t) change) =>
      _set(state.copyWith(topics: [for (final t in state.topics) t.id == id ? change(t) : t]));

  void _turn(String topicId, String turnId, AskTurn Function(AskTurn u) change) => _topic(
    topicId,
    (t) => t.copyWith(turns: [for (final u in t.turns) u.id == turnId ? change(u) : u]),
  );

  /// Shows a topic in the other tab (its turns and results stay).
  void setMode(String topicId, AskMode mode) => _topic(topicId, (t) => t.copyWith(mode: mode));

  /// Adds [turn] (its id and time are given here); the new turn's id.
  String addTurn(String topicId, AskTurn turn) {
    final id = uid();
    final now = DateTime.now().millisecondsSinceEpoch;
    final next = [
      for (final t in state.topics)
        if (t.id == topicId)
          t.copyWith(
            title: t.title.isNotEmpty ? t.title : titleOf(turn.prompt.isNotEmpty ? turn.prompt : (turn.media?.name ?? '')),
            turns: [...t.turns, turn.copyWith(id: id, at: now)].reversed.take(maxTurns).toList().reversed.toList(),
            updatedAt: now,
          )
        else
          t,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _set(state.copyWith(topics: next));
    return id;
  }

  /// Replaces a turn's query (a chip removed), keeping its place.
  void updateTurn(String topicId, String turnId, AskQuery query) => _turn(topicId, turnId, (u) => u.copyWith(query: query));

  /// Changes other parts of a turn (its reading after a second look).
  void patchTurn(String topicId, String turnId, AskTurn Function(AskTurn u) change) => _turn(topicId, turnId, change);

  /// Records what an action did (null: brought back to waiting).
  void setOutcome(String topicId, String turnId, TurnOutcome? outcome) => _turn(
    topicId,
    turnId,
    (u) => outcome == null
        ? u.copyWith(clearOutcome: true)
        : u.copyWith(outcome: outcome.copyWith(at: DateTime.now().millisecondsSinceEpoch)),
  );

  void rename(String topicId, String title) =>
      _topic(topicId, (t) => t.copyWith(title: titleOf(title).isEmpty ? t.title : titleOf(title)));

  void remove(String topicId) => _set(state.copyWith(topics: [for (final t in state.topics) if (t.id != topicId) t]));
}

/// Turns being read a second time by on-device AI (not kept).
final readingTurnsProvider = NotifierProvider<ReadingTurns, Set<String>>(ReadingTurns.new);

class ReadingTurns extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void set(String turnId, bool on) => state = on ? {...state, turnId} : {...state}..remove(turnId);
}

// ---------------------------------------------------------------- The page's session

/// What the Find page holds while it is open (the web's `useFindSession`, not kept): the picked
/// results, and the result open in the details panel with its player's position.
class FindSessionState {
  const FindSessionState({this.picked = const {}, this.open});

  /// `turnId:assetId` → the result.
  final Map<String, AskHit> picked;
  final OpenResult? open;
}

final findSessionProvider = NotifierProvider<FindSession, FindSessionState>(FindSession.new);

class FindSession extends Notifier<FindSessionState> {
  @override
  FindSessionState build() => const FindSessionState();

  void toggle(String key, AskHit hit) {
    final picked = {...state.picked};
    if (picked.remove(key) == null) picked[key] = hit;
    state = FindSessionState(picked: picked, open: state.open);
  }

  void pickMany(List<(String, AskHit)> entries, bool on) {
    final picked = {...state.picked};
    for (final (key, hit) in entries) {
      if (on) {
        picked[key] = hit;
      } else {
        picked.remove(key);
      }
    }
    state = FindSessionState(picked: picked, open: state.open);
  }

  void clearPicked() => state = FindSessionState(open: state.open);

  /// Opens a result up close (null closes it); [time] defaults to where it answered.
  void setOpen(String key, AskHit hit, AskQuery query, {double? time}) =>
      state = FindSessionState(
        picked: state.picked,
        open: OpenResult(key: key, hit: hit, query: query, time: time ?? hit.at ?? 0),
      );

  void close() => state = FindSessionState(picked: state.picked);

  void setTime(double time) {
    final open = state.open;
    if (open == null || (open.time - time).abs() <= 0.05) return;
    state = FindSessionState(
      picked: state.picked,
      open: OpenResult(key: open.key, hit: open.hit, query: open.query, time: time),
    );
  }

  void reset() => state = const FindSessionState();
}

/// Text for the message box (an action to finish typing; `|` marks the caret), with a counter
/// so the same text can be put twice.
final composerDraftProvider = NotifierProvider<ComposerDraft, ({String text, int n})?>(ComposerDraft.new);

class ComposerDraft extends Notifier<({String text, int n})?> {
  @override
  ({String text, int n})? build() => null;

  void put(String text) => state = (text: text, n: (state?.n ?? 0) + 1);
  void taken() => state = null;
}

/// A reply typed for an action card ("yes", "no", "undo"), for the card of [turnId].
final cardBusProvider = NotifierProvider<CardBus, ({String turnId, CardOp op, int n})?>(CardBus.new);

class CardBus extends Notifier<({String turnId, CardOp op, int n})?> {
  @override
  ({String turnId, CardOp op, int n})? build() => null;

  void send(String turnId, CardOp op) => state = (turnId: turnId, op: op, n: (state?.n ?? 0) + 1);
}

/// The topics panel open or closed (the web's workspace `askTopicsOpen`).
final askTopicsOpenProvider = NotifierProvider<AskTopicsOpen, bool>(AskTopicsOpen.new);

class AskTopicsOpen extends Notifier<bool> {
  static const key = 'mam.ask.topicsOpen';

  @override
  bool build() => _store(ref)?.readPref(key) != false;

  void set(bool open) {
    state = open;
    _store(ref)?.writePref(key, open);
  }
}

/// A picture shown large with a card's edits (`useEditPreview`).
class ImageEditShown {
  const ImageEditShown({required this.asset, required this.edit, required this.turnId});
  final CloudAsset asset;
  final ImageEdit edit;
  final String turnId;
}

/// The picture a Work edit card shows large on the right, with the card's edits as they change.
final editPreviewProvider = NotifierProvider<EditPreview, ImageEditShown?>(EditPreview.new);

class EditPreview extends Notifier<ImageEditShown?> {
  @override
  ImageEditShown? build() => null;

  void open(ImageEditShown shown) => state = shown;
  void close() => state = null;

  /// The card [turnId] changed its edits: the preview follows while it shows one of its pictures.
  void edits(String turnId, ImageEdit edit) {
    final s = state;
    if (s != null && s.turnId == turnId) state = ImageEditShown(asset: s.asset, edit: edit, turnId: turnId);
  }
}
