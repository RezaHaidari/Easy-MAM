import 'package:emai_engine/emai_engine.dart';

/// A group of keywords shown together (Objects, People, Actions ...).
enum KeywordGroup { objects, people, animals, actions, things, text, tags, safety }

/// The image's keywords by group, from the description and the located objects.
/// Object labels come first; duplicates (case-insensitive) are dropped.
Map<KeywordGroup, List<String>> imageKeywords(List<Annotation> annotations) {
  final scene = annotations.where((a) => a.kind == 'scene').firstOrNull?.scene;
  final seen = <String>{};
  List<String> unique(Iterable<String> items) => [
    for (final i in items)
      if (i.trim().isNotEmpty && seen.add(i.trim().toLowerCase())) i.trim(),
  ];
  final groups = <KeywordGroup, List<String>>{
    KeywordGroup.objects: unique(annotations.where((a) => a.kind == 'object').map((a) => a.label)),
    KeywordGroup.people: unique(scene?.people ?? const []),
    KeywordGroup.animals: unique(scene?.animals ?? const []),
    KeywordGroup.actions: unique(scene?.actions ?? const []),
    KeywordGroup.things: unique([...?scene?.objects, if (scene != null && scene.setting.isNotEmpty) scene.setting]),
    KeywordGroup.text: unique(scene?.text ?? const []),
    KeywordGroup.tags: unique([
      ...?scene?.tags,
      for (final a in annotations.where((a) => a.kind == 'tag')) a.text,
      if (scene != null && scene.sport.isNotEmpty) scene.sport,
      ...?scene?.teams,
    ]),
    KeywordGroup.safety: unique([
      ...?scene?.safety.map((s) => s.replaceAll('_', ' ')),
      for (final a in annotations.where((a) => a.kind == 'safety')) a.text,
    ]),
  };
  groups.removeWhere((_, v) => v.isEmpty);
  return groups;
}

const _stopWords = {'a', 'an', 'the', 'of', 'in', 'on', 'with', 'and', 'at', 'to', 'is', 'are', 'his', 'her', 'its'};

Set<String> _words(String text) => {
  for (final w in text.toLowerCase().split(RegExp(r"[^a-z0-9']+")))
    if (w.length > 1 && !_stopWords.contains(w)) w.endsWith('s') && w.length > 3 ? w.substring(0, w.length - 1) : w,
};

/// Whether choosing [keyword] should light up [object]: the same label or keyword, or
/// clearly the same thing in other words ("man in a beige jacket" ~ "man in beige jacket").
bool keywordMatchesObject(String keyword, Annotation object) {
  final k = keyword.trim().toLowerCase();
  if (k.isEmpty) return false;
  if (object.label.toLowerCase() == k) return true;
  if (object.keywords.any((w) => w.toLowerCase() == k)) return true;
  final kw = _words(keyword);
  final ow = _words(object.label);
  if (kw.isEmpty || ow.isEmpty) return false;
  final shared = kw.intersection(ow).length;
  // Every word of the shorter phrase appears in the longer one, or most words are shared.
  final shorter = kw.length <= ow.length ? kw : ow;
  return shared == shorter.length || shared / kw.union(ow).length >= 0.6;
}
