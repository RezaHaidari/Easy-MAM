import 'package:easy_mam/features/ask/logic/json.dart';
import 'package:flutter_test/flutter_test.dart';

/// Vitest's `toMatchObject`: every key of [expected] matches (recursively), other keys are free;
/// a null expected value means the key is missing or null.
Matcher matchesObject(Object? expected) => _MatchesObject(expected);

Object? _plain(Object? value) => switch (value) {
  JsonValue() => value.toJson(),
  List() => [for (final x in value) _plain(x)],
  Map() => {for (final e in value.entries) e.key: _plain(e.value)},
  _ => value,
};

bool _matches(Object? actual, Object? expected) {
  final a = _plain(actual);
  if (expected is Map) {
    if (a is! Map) return false;
    for (final MapEntry(:key, :value) in expected.entries) {
      if (value == null) {
        if (a[key] != null) return false;
      } else if (!a.containsKey(key) || !_matches(a[key], value)) {
        return false;
      }
    }
    return true;
  }
  if (expected is List) {
    if (a is! List || a.length != expected.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_matches(a[i], expected[i])) return false;
    }
    return true;
  }
  return a == expected;
}

class _MatchesObject extends Matcher {
  const _MatchesObject(this.expected);

  final Object? expected;

  @override
  bool matches(Object? item, Map<dynamic, dynamic> matchState) => _matches(item, expected);

  @override
  Description describe(Description description) => description.add('matches object ').addDescriptionOf(expected);

  @override
  Description describeMismatch(Object? item, Description mismatch, Map<dynamic, dynamic> state, bool verbose) =>
      mismatch.add('was ').addDescriptionOf(_plain(item));
}
