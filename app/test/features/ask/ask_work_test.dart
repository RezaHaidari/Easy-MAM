import 'package:easy_mam/features/ask/logic/command.dart';
import 'package:easy_mam/features/ask/logic/language.dart';
import 'package:easy_mam/features/ask/logic/query.dart';
import 'package:easy_mam/features/ask/logic/session.dart';
import 'package:easy_mam/features/ask/logic/topics.dart';
import 'package:easy_mam/features/ask/logic/work.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ai.dart';
import 'match.dart';

AskTurn imageCard(ImageEdit edit, [TurnOutcome? outcome]) => AskTurn(
  id: 't1',
  prompt: '',
  query: emptyAsk,
  refined: false,
  command: AskCommand(action: ImageAction(edit), target: const AutoTarget(), lang: AskLang.en),
  outcome: outcome,
);

void main() {
  group('Work: the nearest actions', () {
    test('offers the actions a message names', () {
      expect([for (final x in nearestActions('the folder thing please')) x.kind], [CommandKind.move]);
      expect([for (final x in nearestActions('can you do the summary bit')) x.kind], [CommandKind.summarize]);
    });
    test('offers a few common ones when nothing is named', () {
      expect(nearestActions('hmm').length, 3);
    });
    test('leaves plain searches alone above their answer', () {
      for (final text in [
        'interviews about climate',
        'red car archive footage',
        'film stars at the premiere',
        'clips of the final',
        'english interviews',
      ]) {
        expect(nearestActions(text, onlyNamed: true), isEmpty, reason: text);
      }
      expect(nearestActions('find the folder of the final', onlyNamed: true), isEmpty);
    });
  });

  group("Work: the on-device model's reading", () {
    final ai = FakeAi();
    setUp(() => ai.reply = {'command': ''});
    test("keeps a sentence the rules read, with the message's own values", () async {
      ai.reply = {'command': 'move these to Archive 2026'};
      final found = await readWorkWithModel('can these all go in Archive 2026 thanks', ai: ai);
      expect(found?.command?.action, const MoveAction('Archive 2026', copy: false));
      expect(found?.rewrite, 'move these to Archive 2026');
    });
    test('refuses values the message does not contain', () async {
      ai.reply = {'command': 'move these to Sports'};
      expect(await readWorkWithModel('can these all go in the archive', ai: ai), isNull);
      ai.reply = {'command': 'tag these as election'};
      expect(await readWorkWithModel('put a label on them', ai: ai), isNull);
    });
    test('refuses an empty answer, a search, or a sentence the rules cannot read', () async {
      expect(await readWorkWithModel('anything', ai: ai), isNull);
      ai.reply = {'command': 'find interviews and tag them archive'};
      expect(await readWorkWithModel('interviews archive', ai: ai), isNull);
      ai.reply = {'command': 'please do the thing'};
      expect(await readWorkWithModel('please do the thing', ai: ai), isNull);
    });
    test('passes a reply from the model on (it is not a command)', () async {
      ai.reply = {'command': 'undo'};
      final undo = await readWorkWithModel('take back what you just did please', ai: ai);
      expect((undo?.reply, undo?.rewrite, undo?.command), (CardOp.undo, 'undo', null));
      ai.reply = {'command': 'rotate it right'};
      expect(
        (await readWorkWithModel('turn it a quarter clockwise', ai: ai))?.command?.action,
        const ImageAction(ImageEdit(turns: 1)),
      );
    });
  });

  group('Work reads in context', () {
    test('reads the verb later in the message', () {
      expect(readInWork('90% rotate')?.command.action, const ImageAction(ImageEdit(turns: 1)));
      expect(
        readInWork('the first one delete')?.command,
        matchesObject({
          'action': {'kind': 'delete'},
          'target': {'kind': 'nth', 'index': 0},
        }),
      );
      expect(readInWork('find drone shots'), isNull);
    });
    test('joins a picture edit with the card still waiting above', () {
      final r = readInWork('90% rotate', last: imageCard(const ImageEdit(grayscale: true)));
      expect(r?.amends, 't1');
      expect(r?.command.action, const ImageAction(ImageEdit(grayscale: true, turns: 1)));
      // A card that already ran starts a new one.
      expect(
        readInWork(
          'rotate it left',
          last: imageCard(const ImageEdit(grayscale: true), const TurnOutcome(status: OutcomeStatus.done, text: '')),
        )?.amends,
        isNull,
      );
    });
    test('reads a bare edit after a picture card, and only then', () {
      expect(
        readInWork('a bit brighter', last: imageCard(const ImageEdit(turns: 1)))?.command.action,
        const ImageAction(ImageEdit(turns: 1, brightness: 10)),
      );
      expect(readInWork('black and white photos'), isNull);
    });
    test('adds up turns and cancels double flips', () {
      expect(mergeEdits(const ImageEdit(turns: 3), const ImageEdit(turns: 1)), const ImageEdit());
      expect(
        mergeEdits(const ImageEdit(flipH: true), const ImageEdit(flipH: true, grayscale: true)),
        const ImageEdit(grayscale: true),
      );
    });
  });

  group('Work: replies and messages about what is on screen', () {
    test('reads rollback, revert and undo as Undo', () {
      for (final t in [
        'rollback it',
        'roll back',
        'revert that',
        'undo the last change',
        'go back',
        'put it back',
        'geri al',
        'eski haline getir',
      ]) {
        expect(readReply(t), CardOp.undo, reason: t);
      }
      expect(readReply('rollback footage'), isNull);
    });
    test('knows a short message that points at something', () {
      for (final t in ['make that one nicer', 'fix it', 'bunu düzelt', 'do the same to these']) {
        expect(refersToContext(t), isTrue, reason: t);
      }
      for (final t in [
        'drone shots at sunset',
        'find it in the archive',
        'interviews that mention city hall',
        "this week's uploads",
        'interviews with the mayor about the new stadium and the budget plan',
      ]) {
        expect(refersToContext(t), isFalse, reason: t);
      }
      expect(refersToContext('undo that'), isTrue);
    });
  });

  test('topics round-trip through JSON', () {
    final turn = imageCard(const ImageEdit(turns: 1)).copyWith(
      corrections: const [Correction(from: 'vidoes', to: 'videos')],
      scope: const TurnScope(selected: ['1'], open: (id: '1', time: 2.5)),
      outcome: const TurnOutcome(
        status: OutcomeStatus.partial,
        text: 'Done',
        links: [ClipLink(name: 'a', status: ClipLinkStatus.ready, url: 'u', assetId: 3)],
        at: 5,
      ),
    );
    final state = AskTopicsState(
      topics: [
        AskTopic(id: 'x', project: 2, mode: AskMode.work, turns: [turn]),
      ],
    );
    final back = AskTopicsState.fromJson(state.toJson());
    expect(back.toJson(), state.toJson());
    expect(back.topics.first.turns.first, turn);
  });
}
