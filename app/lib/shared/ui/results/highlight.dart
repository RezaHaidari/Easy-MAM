import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Search text → words worth marking: no filter tokens, nothing shorter than two letters
/// (the web's `highlightWords`).
List<String> highlightWords(String? text) {
  final out = <String>{};
  for (final raw in (text ?? '').split(RegExp(r'\s+'))) {
    final w = raw.replaceAll(RegExp(r'''^["'#]+|["']+$'''), '');
    if (w.length >= 2 && !w.contains(':')) out.add(w);
  }
  return out.toList();
}

/// The words being searched for; names under it mark them (`HighlightProvider`).
class HighlightScope extends InheritedWidget {
  HighlightScope({super.key, String? text, required super.child}) : words = highlightWords(text);

  final List<String> words;

  static List<String> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HighlightScope>()?.words ?? const [];

  @override
  bool updateShouldNotify(HighlightScope old) => old.words.join('\u0000') != words.join('\u0000');
}

/// [text] split into plain and searched parts (odd indexes are hits), as `String.split` with a
/// capturing group gives them on the web.
List<String> highlightParts(String text, List<String> words) {
  if (words.isEmpty || text.isEmpty) return [text];
  final re = RegExp(words.map(RegExp.escape).join('|'), caseSensitive: false);
  final parts = <String>[];
  var at = 0;
  for (final m in re.allMatches(text)) {
    if (m.end == m.start) continue;
    parts
      ..add(text.substring(at, m.start))
      ..add(m.group(0)!);
    at = m.end;
  }
  parts.add(text.substring(at));
  return parts;
}

/// [text] with the searched words marked (`Highlight`: `mark[data-hit]`, the hit colours with
/// 2-pt corners).
class HighlightText extends StatelessWidget {
  const HighlightText(this.text, {super.key, this.style, this.maxLines = 1});

  final String text;
  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final parts = highlightParts(text, HighlightScope.of(context));
    if (parts.length == 1) {
      return Text(text, style: style, maxLines: maxLines, overflow: TextOverflow.ellipsis);
    }
    final c = context.mam;
    final hit = (style ?? const TextStyle()).copyWith(
      color: c.hitFg,
      background: Paint()..color = c.hit,
    );
    return Text.rich(
      TextSpan(
        children: [
          for (final (i, p) in parts.indexed)
            if (p.isNotEmpty) TextSpan(text: p, style: i.isOdd ? hit : null),
        ],
      ),
      style: style,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
