import 'dart:async';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/layout/compact_panel.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_results.dart';
import '../cloud/cloud_search.dart' show searchCountProvider;
import 'ask_ai.dart';
import 'ask_run.dart';
import 'ask_state.dart';
import 'find_tabs.dart';
import 'logic/command.dart';
import 'logic/language.dart';
import 'logic/media.dart';
import 'logic/query.dart';
import 'logic/reply.dart';
import 'logic/run.dart';
import 'logic/session.dart';
import 'logic/topics.dart';
import 'logic/understand.dart';
import 'logic/work.dart';
import 'media_thumb.dart';
import 'widgets/ask_kit.dart';
import 'widgets/composer.dart';
import 'widgets/details.dart';
import 'widgets/edit_preview.dart';
import 'widgets/results.dart' hide assetType;
import 'widgets/start.dart';
import 'widgets/topic_list.dart';
import 'widgets/turn.dart';
import 'widgets/working_set.dart';

/// The app opened on Find once already (a project without files starts in the library).
var _homeChecked = false;

/// Find and Work (`/ask`, `components/ask/ask-page.tsx`): search by describing what you want, in
/// topics like a chat. Each answer says what it understood (chips that can be removed), shows the
/// matches right in the conversation and suggests how to narrow it; Work acts on them.
class AskPage extends ConsumerStatefulWidget {
  const AskPage({super.key});

  @override
  ConsumerState<AskPage> createState() => _AskPageState();
}

class _AskPageState extends ConsumerState<AskPage> {
  final _scroll = ScrollController();
  final _turnKeys = <String, GlobalKey>{};

  /// A topic just created is current at once, before the address catches up.
  String? _created;

  /// What each action was sent with (the picked results, the open one): kept while the page is open.
  final _scopes = <String, CardScope>{};
  var _dragging = false;
  String? _handledQuery;
  String? _topicShown;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _scroll.dispose();
    super.dispose();
  }

  /// Escape closes the panel (or drops the picks), unless a menu or dialog is open.
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape || !mounted) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    final session = ref.read(findSessionProvider);
    if (session.open != null) {
      ref.read(findSessionProvider.notifier).close();
      return true;
    }
    if (ref.read(editPreviewProvider) != null) {
      ref.read(editPreviewProvider.notifier).close();
      return true;
    }
    if (session.picked.isNotEmpty) {
      ref.read(findSessionProvider.notifier).clearPicked();
      return true;
    }
    return false;
  }

  GoRouterState get _route => GoRouterState.of(context);

  int get _project => ref.read(cloudAccountProvider).project?.id ?? 0;

  List<AskTopic> _topics(AskTopicsState s) {
    final project = ref.watch(cloudAccountProvider.select((a) => a.project?.id ?? 0));
    return [
      for (final t in s.topics)
        if (t.project == project) t,
    ];
  }

  void _open(String? id) {
    _created = id;
    final mode = findModeOf(_route.uri, ref.read(askTopicsProvider));
    context.replace(id != null ? '/ask?topic=$id' : (mode == FindMode.work ? '/ask?mode=work' : '/ask'));
  }

  /// The other tab, on the same topic; in Work, down to the message box.
  void _switchTo(FindMode next) {
    setFindMode(context, ref, next);
    if (next == FindMode.work) _toEnd();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      unawaited(
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  });

  /// The new turn at the top of the view once it is drawn (the answer grows below it).
  void _scrollTo(String? turnId) => WidgetsBinding.instance.addPostFrameCallback((_) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = turnId == null ? null : _turnKeys[turnId]?.currentContext;
      if (ctx != null && ctx.mounted) {
        unawaited(Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), curve: Curves.easeOut));
      } else {
        _toEnd();
      }
    });
  });

  /// What is on the screen, for the on-device model: the card waiting above and what Work is on.
  String _screenContext(AskTopic? current, WorkingSet working) {
    final lines = <String>[];
    final lastAction = current?.turns.reversed.where((u) => u.command != null && u.outcome?.joined != true).firstOrNull;
    if (lastAction?.command case final command?) {
      final a = command.action;
      final what = a is ImageAction
          ? 'a picture edit (${a.edit.toJson().keys.join(', ').isEmpty ? 'nothing changed yet' : a.edit.toJson().keys.join(', ')})'
          : a.kind.name;
      lines.add(
        'Card above: $what, from "${lastAction!.prompt}", ${lastAction.outcome != null ? lastAction.outcome!.status.name : 'waiting to run'}.',
      );
    }
    if (working.hits.isNotEmpty) {
      final names = working.hits.take(3).map((h) => '${h.asset.name} (${assetType(h.asset).toLowerCase()})').join(', ');
      final from = switch (working.from) {
        WorkingFrom.picked => 'the picked',
        WorkingFrom.open => 'the open',
        _ => 'all',
      };
      lines.add('Working on $from ${working.hits.length} result(s): $names${working.hits.length > 3 ? ', …' : ''}.');
    }
    return lines.join('\n');
  }

  /// A photo, video or sound searches at once (media search does not combine with words).
  Future<void> _searchWith(XFile f) async {
    final size = await f.length();
    final problem = mediaProblem(
      f.name,
      size,
      mimeType: f.mimeType,
      canFingerprint: ref.read(askFingerprintProvider),
      vectorSearch: ref.read(askEnginesProvider).visual,
    );
    if (!mounted) return;
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${context.l10n.askCannotSearchFile} $problem')));
      return;
    }
    await _send('', attached: f);
  }

  /// "yes", "no", "undo" (typed, or read by the model): an answer to the action card above.
  bool _answerCard(CardOp reply, AskTopic topic) {
    final store = ref.read(askTopicsProvider.notifier);
    final lastAction = topic.turns.reversed.where((u) => u.command != null && u.outcome?.joined != true).firstOrNull;
    // "Undo" before it ran: the waiting card goes, and the edit it joined comes back as it was.
    if (reply == CardOp.undo && lastAction != null && lastAction.outcome == null) {
      ref.read(cardBusProvider.notifier).send(lastAction.id, CardOp.cancel);
      if (lastAction.joins != null) store.setOutcome(topic.id, lastAction.joins!, null);
      _scrollTo(lastAction.joins ?? lastAction.id);
      return true;
    }
    final card = topic.turns.reversed
        .where(
          (u) =>
              u.command != null &&
              (reply == CardOp.undo
                  ? u.outcome?.status == OutcomeStatus.done || u.outcome?.status == OutcomeStatus.partial
                  : u.outcome == null),
        )
        .firstOrNull;
    if (card == null) return false;
    ref.read(cardBusProvider.notifier).send(card.id, reply);
    _scrollTo(card.id);
    return true;
  }

  var _historyWarned = false;

  Future<void> _send(String prompt, {XFile? attached, bool exact = false, bool spoken = false}) async {
    final text = prompt.trim();
    if (text.isEmpty && attached == null) return;
    final topics = ref.read(askTopicsProvider);
    final store = ref.read(askTopicsProvider.notifier);
    final topicId = _route.uri.queryParameters['topic'];
    final current = topics.byId(topicId ?? _created) ?? topics.byId(_created);
    final mode = findModeOf(_route.uri, topics);
    final id = current?.id ?? store.create(_project, mode: mode == FindMode.work ? AskMode.work : AskMode.find);
    if (current == null) _created = id;
    final people = ref.read(askPeopleProvider).value ?? const <AskPerson>[];
    final ai = ref.read(askAiProvider);
    AskMedia? media;
    if (attached != null) {
      final kind = mediaKind(attached.name, mimeType: attached.mimeType)!;
      final ref36 =
          '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${math.Random().nextInt(1 << 20).toRadixString(36)}';
      rememberFile(ref36, attached.path);
      media = AskMedia(
        ref: ref36,
        name: attached.name,
        kind: kind,
        size: await attached.length(),
        thumb: await makeThumb(attached.path, kind),
      );
    }
    final reply = media == null && current != null ? readReply(text) : null;
    if (reply != null && current != null && _answerCard(reply, current)) return;
    // The answer before it, for a follow-up (actions are not searches to refine).
    final previous = current?.turns.reversed.where((u) => !isEmptyAsk(u.query)).firstOrNull;
    // Another language than English or Turkish: read through an English translation (on-device).
    final understood = media == null && !exact ? await understandRequest(text, ai: ai, people: people) : null;
    final reading = understood?.english ?? text;
    final translated = understood?.english != null
        ? Translated(from: understood!.lang, text: understood.english!)
        : null;
    final last = current?.turns.lastOrNull;
    final working = _working();
    // An action: "tag these as …", "mark 1:20 as goal", "find … and cut where they say …".
    var inWork = media == null && !exact
        ? readInWork(
            reading,
            people: people,
            last: last,
            images: mode == FindMode.work && working.hits.any((h) => h.asset.kind == CloudMediaKind.image),
          )
        : null;
    var command = inWork?.command;
    // Work is about doing: what the rules do not read as an action is read for its intent before
    // it is searched (by the on-device model when it is here); a short message that points at
    // something ("rollback it") is never a search of its own.
    String? readAsAction;
    var unsure = false;
    if (command == null && mode == FindMode.work && media == null && !exact) {
      if (await ai.modelReady()) {
        final found = await readWorkWithModel(
          reading,
          ai: ai,
          people: people,
          context: _screenContext(current, working),
        ).catchError((Object _) => null);
        if (found?.reply != null && current != null && _answerCard(found!.reply!, current)) return;
        // Read again in context, so a picture change still joins the card above.
        final again = found?.command != null ? readInWork(found!.rewrite, people: people, last: last) : null;
        if (again != null) {
          command = again.command;
          if (again.amends != null) inWork = again;
          readAsAction = found!.rewrite;
        }
      }
      if (command == null && refersToContext(reading)) unsure = true;
    }
    if (!mounted) return;
    if (command != null) {
      final session = ref.read(findSessionProvider);
      final scope = CardScope(selected: pickedHits(session.picked), open: session.open);
      var query = emptyAsk;
      var corrections = const <Correction>[];
      final search = command.search;
      if (search != null) {
        final normalized = normalizeRequest(search, people: people);
        query = interpret(normalized.text, null, AskContext(people: people)).query;
        corrections = normalized.corrections;
      }
      final amends = inWork?.amends;
      final joinedScope = amends == null ? null : current?.turns.where((u) => u.id == amends).firstOrNull?.scope;
      final turnId = store.addTurn(
        id,
        AskTurn(
          id: '',
          at: 0,
          prompt: text,
          query: query,
          refined: false,
          context: topics.context,
          lang: translated?.from ?? command.lang.name,
          translated: translated,
          command: command,
          source: search != null ? null : previous?.id,
          scope:
              joinedScope ??
              TurnScope(
                selected: [for (final h in scope.selected) '${h.asset.id}'],
                open: scope.open == null ? null : (id: '${scope.open!.hit.asset.id}', time: scope.open!.time),
              ),
          corrections: corrections.isEmpty ? null : corrections,
          spoken: spoken ? true : null,
          readAs: readAsAction,
          joins: amends,
          // An action sent in Find is done in Work (the same topic: its results come along).
          movedToWork: mode == FindMode.find ? true : null,
        ),
      );
      setState(() => _scopes[turnId] = amends != null ? (_scopes[amends] ?? scope) : scope);
      // The picture card above is replaced by this one, which has both edits.
      if (amends != null) {
        store.setOutcome(
          id,
          amends,
          TurnOutcome(
            status: OutcomeStatus.cancelled,
            text: command.lang == AskLang.tr ? 'Aşağıdaki düzenlemeyle birleştirildi.' : 'Joined with the edit below.',
            joined: true,
            at: 0,
          ),
        );
      }
      if (mode == FindMode.find) store.setMode(id, AskMode.work);
      if (current == null) _open(id);
      return _scrollTo(turnId);
    }
    // A file is a request of its own; with context off every message is read on its own.
    final lastQuery = topics.context && media == null && !exact ? previous?.query : null;
    // Turkish phrasing and certain typos first; the message itself is kept as typed.
    final normalized = normalizeRequest(reading, people: people, exact: exact);
    final read = interpret(normalized.text, lastQuery, AskContext(people: people));
    // Not sure what it means (Work): no search; the nearest actions, and a way to search anyway.
    final query = unsure ? emptyAsk : (media != null ? read.query.copyWith(media: media) : read.query);
    final turnId = store.addTurn(
      id,
      AskTurn(
        id: '',
        at: 0,
        prompt: text,
        query: query,
        refined: read.refined && media == null,
        context: topics.context,
        media: media,
        lang: understood?.lang ?? (looksTurkish(text) ? 'tr' : 'en'),
        translated: translated,
        corrections: normalized.corrections.isEmpty ? null : normalized.corrections,
        exact: exact ? true : null,
      ),
    );
    if (current == null) _open(id);
    _scrollTo(turnId);
    // Nothing the rules could read, or talk read only as a description: a second reading by the
    // on-device model, when it is ready (the search waits for it, a few seconds at most).
    if (media == null && !exact && !unsure && wantsSecondReading(query, reading) && await ai.modelReady()) {
      final reading2 = ref.read(readingTurnsProvider.notifier)..set(turnId, true);
      try {
        final found = await readAs(text, ai: ai, english: understood?.english, people: people);
        if (found != null) {
          store.patchTurn(id, turnId, (u) => u.copyWith(query: found.query, readAs: found.rewrite, refined: false));
        }
      } catch (_) {
        // The first reading stands.
      } finally {
        reading2.set(turnId, false);
      }
    }
  }

  WorkingSet _working() {
    final topics = ref.read(askTopicsProvider);
    final topic = topics.byId(_route.uri.queryParameters['topic']);
    final lastSearch = topic?.turns.reversed.where((u) => !isEmptyAsk(u.query) && u.query.media == null).firstOrNull;
    final hits = lastSearch == null
        ? const <AskHit>[]
        : (ref.read(askAnswerProvider(lastSearch.query)).value?.hits ?? const <AskHit>[]);
    return workingSetOf(ref.read(findSessionProvider), hits);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final state = ref.watch(askTopicsProvider);
    final topics = _topics(state);
    final uri = _route.uri;
    final topicId = uri.queryParameters['topic'];
    final topic = topics.where((t) => t.id == topicId).firstOrNull;
    final mode = findModeOf(uri, state);
    final people = ref.watch(askPeopleProvider).value ?? const <AskPerson>[];
    final phone = context.breakpoint == Breakpoint.phone;
    final panel = CompactPanelHost.active(context);
    final wide = MediaQuery.sizeOf(context).width >= 1024;

    // The home page: a project without a single file starts in the library.
    if (!_homeChecked) {
      final total = ref.watch(searchCountProvider(''));
      if (total.hasValue || total.hasError) {
        _homeChecked = true;
        if (total.value == 0 && topicId == null && uri.queryParameters['q'] == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) context.replace('/library');
          });
        }
      }
    }

    // Another topic, another conversation: the details panel closes and the picks are dropped.
    if (_topicShown != topicId) {
      final had = _topicShown != null || topicId != null;
      _topicShown = topicId;
      if (had) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(findSessionProvider.notifier).reset();
          ref.read(editPreviewProvider.notifier).close();
        });
      }
    }
    // From the top search bar: a new topic with those words.
    final asked = uri.queryParameters['q'];
    if (asked != null && asked != _handledQuery) {
      _handledQuery = asked;
      _created = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_send(asked)));
    }

    final session = ref.watch(findSessionProvider);
    final selection = session.open;
    final editing = ref.watch(editPreviewProvider);
    // Opening a result up close replaces a picture preview.
    // Once per page: the search history could not be kept on this device.
    ref.listen(askHistoryUnsavedProvider, (before, now) {
      if (_historyWarned) return;
      _historyWarned = true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.askHistoryNotSaved)));
    });
    ref.listen(findSessionProvider.select((s) => s.open), (before, open) {
      if (open != null && before == null) ref.read(editPreviewProvider.notifier).close();
    });

    // Work: what the next action is for (the picks, the open result, or the last answer).
    final lastSearch = topic?.turns.reversed.where((u) => !isEmptyAsk(u.query) && u.query.media == null).firstOrNull;
    final lastAnswer = lastSearch == null ? null : ref.watch(askAnswerProvider(lastSearch.query)).value;
    final working = workingSetOf(session, lastAnswer?.hits ?? const []);
    final lastLang = topic?.turns.lastOrNull?.lang;
    final say = sayIn(lastLang);
    final actions = CloudResultActions(context, ref);

    final hooks = TurnHooks(
      onSelect: (key, hit, query, {at}) {
        final s = ref.read(findSessionProvider.notifier);
        if (ref.read(findSessionProvider).open?.key == key && at == null) return s.close();
        s.setOpen(key, at == null ? hit : hit.copyWith(at: at), query, time: at);
      },
      onFollowUp: (text) => unawaited(_send(text)),
      onExact: (text) => unawaited(_send(text, exact: true)),
      onMode: _switchTo,
      onOpenAsset: (asset, at) => actions.open(asset, seconds: at),
      menu: (asset) => actions.menu(asset, [asset]),
      onAttachAgain: (media, done) => unawaited(() async {
        final f = await pickAskMedia();
        if (f == null) return;
        rememberFile(media.ref, f.path);
        done();
      }()),
      onOpenMediaResults: null,
    );

    final composerPeople = people;
    final conversation = topic != null && topic.turns.isNotEmpty;
    final content = !conversation
        ? AskStart(
            mode: mode,
            person: people
                .where((p) => p.name?.isNotEmpty ?? false)
                .map((p) => (id: p.id, name: p.name!, thumbnailFaceId: p.thumbnailFaceId))
                .firstOrNull,
            onPick: (text) => unawaited(_send(text)),
            onDraft: (text) => ref.read(composerDraftProvider.notifier).put(text),
            composer: AskComposer(
              hero: true,
              mode: mode,
              followUp: false,
              people: composerPeople,
              onSend: (text, {spoken = false}) => _send(text, spoken: spoken),
              onFile: (f) => unawaited(_searchWith(f)),
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, turn) in topic.turns.indexed) ...[
                if (i > 0) SizedBox(height: tw(32)),
                KeyedSubtree(
                  key: _turnKeys.putIfAbsent(turn.id, GlobalKey.new),
                  child: AskTurnView(
                    key: ValueKey(turn.id),
                    topic: topic,
                    turn: turn,
                    people: people,
                    selected: selection?.key,
                    scope: _scopes[turn.id],
                    mode: mode,
                    hooks: hooks,
                  ),
                ),
              ],
            ],
          );

    Widget main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Phones: the tabs, the topic's title and New topic in the page's own row.
        if (phone)
          Container(
            height: tw(48),
            padding: EdgeInsets.symmetric(horizontal: tw(12)),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                if (panel)
                  AskButton(
                    icon: LucideIcons.panelLeftOpen,
                    variant: AskVariant.ghost,
                    tooltip: l10n.askShowTopics,
                    onPressed: () => showMamSheet<void>(
                      context,
                      title: l10n.askTopics,
                      builder: (sheet) => TopicList(
                        topics: topics,
                        active: topic?.id,
                        blank: !conversation,
                        inSheet: true,
                        onOpen: (id) {
                          Navigator.pop(sheet);
                          _open(id);
                        },
                      ),
                    ),
                  ),
                const FindTabs(compact: true),
                SizedBox(width: tw(8)),
                Expanded(
                  child: Text(
                    topic?.title ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: askText(MamType.sm, weight: FontWeight.w500, color: c.fg),
                  ),
                ),
                SizedBox(width: tw(8)),
                AskButton(
                  icon: LucideIcons.plus,
                  variant: AskVariant.ghost,
                  height: tw(24),
                  tooltip: conversation ? l10n.askNewTopic : l10n.askNewTopicAlready,
                  semanticLabel: l10n.askNewTopic,
                  onPressed: conversation ? () => _open(null) : null,
                ),
              ],
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              controller: _scroll,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: phone ? tw(16) : tw(32), vertical: tw(24)),
                      child: conversation || panel ? content : SizedBox(height: box.maxHeight - 48, child: content),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (conversation) ...[
          if (mode == FindMode.work)
            WorkingSetBar(set: working, about: lastSearch?.prompt, lang: lastLang)
          else if (session.picked.isNotEmpty)
            PickedBar(say: say, onWork: () => setFindMode(context, ref, FindMode.work)),
          AskComposer(
            mode: mode,
            working: mode == FindMode.work ? working.hits.length : 0,
            followUp: true,
            people: composerPeople,
            onSend: (text, {spoken = false}) => _send(text, spoken: spoken),
            onFile: (f) => unawaited(_searchWith(f)),
          ),
        ],
      ],
    );

    main = DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (d) {
        setState(() => _dragging = false);
        if (d.files.isNotEmpty) unawaited(_searchWith(d.files.first));
      },
      child: Stack(
        children: [
          main,
          if (_dragging)
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: EdgeInsets.all(tw(12)),
                  child: CustomPaint(
                    foregroundPainter: DashedCapsule(c.accent, radius: tw(16), dash: 6, gap: tw(4)),
                    child: Container(
                      decoration: BoxDecoration(
                        color: c.surface0.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(tw(16)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(LucideIcons.paperclip, size: tw(24), color: c.accent),
                          SizedBox(height: tw(8)),
                          Text(
                            l10n.askDropToSearch,
                            style: askText(MamType.md, weight: FontWeight.w600, color: c.fg),
                          ),
                          SizedBox(height: tw(8)),
                          Text(l10n.askDropHint, style: askText(MamType.sm, color: c.fgMuted)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final side = selection != null
        ? DetailsClock(
            assetId: selection.hit.asset.id,
            child: AskDetails(
              key: ValueKey(selection.key),
              open: selection,
              say: say,
              onClose: () => ref.read(findSessionProvider.notifier).close(),
            ),
          )
        : editing != null
        ? const AskEditPreview()
        : null;

    return ColoredBox(
      color: c.surface0,
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!phone) TopicList(topics: topics, active: topic?.id, blank: !conversation, onOpen: _open),
              Expanded(child: main),
              if (side != null && wide)
                SizedBox(
                  width: selection != null ? 400 : (MediaQuery.sizeOf(context).width >= 1280 ? 560 : 480),
                  child: side,
                ),
            ],
          ),
          // Below 1024 px the panel takes the whole page.
          if (side != null && !wide)
            Positioned.fill(
              child: ColoredBox(color: c.surface0, child: side),
            ),
        ],
      ),
    );
  }
}
