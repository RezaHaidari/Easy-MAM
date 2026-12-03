// What the Find page holds while it is open (the web's lib/ask/session.ts, without the store): the
// result open in the details panel, the picked results, and replies to an action card ("yes",
// "no", "undo") typed in the box.

import '../../ai/logic/unicode.dart';
import 'query.dart';
import 'run.dart';

/// The result open in the details panel.
class OpenResult {
  const OpenResult({required this.key, required this.hit, required this.query, this.time = 0});

  /// `turnId:assetId`
  final String key;
  final AskHit hit;
  final AskQuery query;

  /// The details player's position (seconds).
  final double time;

  OpenResult copyWith({double? time}) => OpenResult(key: key, hit: hit, query: query, time: time ?? this.time);
}

/// The picked results, one per asset (the same clip picked in two answers counts once).
List<AskHit> pickedHits(Map<String, AskHit> picked) {
  final byAsset = <int, AskHit>{};
  for (final hit in picked.values) {
    byAsset.putIfAbsent(hit.asset.id, () => hit);
  }
  return byAsset.values.toList();
}

enum CardOp { run, cancel, undo }

final _end = RegExp(r'[.!?]+$');
final _run = RegExp(
  r'^(?:yes|yeah|yep|y|ok|okay|sure|go|go ahead|do it|run|run it|confirm|apply|evet|tamam|olur|yap|uygula|onayla|çalıştır|calistir|devam)$',
);
final _cancel = RegExp(
  r'^(?:no|nope|n|cancel|stop|never ?mind|forget it|hayır|hayir|iptal|vazgeç|vazgec|dur|boşver|bosver)$',
);
final _undo = RegExp(
  r'^(?:undo|undo (?:it|that|this|the last (?:one|change|edit|step))|revert(?: it| that| this| the last (?:one|change|edit))?|roll ?back(?: it| that| this| the last (?:one|change|edit))?|take (?:it|that) back|put it back|go back|restore it|undo the (?:change|edit)|geri al|geri alın|geri al lütfen|iptal et ve geri al|eski haline (?:getir|döndür|dondur)|geri döndür|geri dondur)$',
);

/// Short replies that answer the action card above instead of searching.
CardOp? readReply(String text) {
  final s = lowerTr(text.trim()).replaceFirst(_end, '');
  if (_run.hasMatch(s)) return CardOp.run;
  if (_cancel.hasMatch(s)) return CardOp.cancel;
  if (_undo.hasMatch(s)) return CardOp.undo;
  return null;
}
