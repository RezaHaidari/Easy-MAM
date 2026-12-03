// JSON helpers for the Ask types: value equality by their JSON (the web compares plain objects),
// and strict reads of decoded JSON.

import 'dart:convert';

/// Value equality and a readable [toString] from [toJson], as plain objects compare on the web.
mixin JsonValue {
  Map<String, Object?> toJson();

  @override
  bool operator ==(Object other) =>
      other is JsonValue && other.runtimeType == runtimeType && jsonEquals(other.toJson(), toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;

  @override
  String toString() => '$runtimeType${jsonEncode(toJson())}';
}

/// Deep equality of decoded JSON (numbers by value: 80 equals 80.0).
bool jsonEquals(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !jsonEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// A JSON object without its null values (the web leaves undefined properties out).
Map<String, Object?> compact(Map<String, Object?> json) => {
  for (final MapEntry(:key, :value) in json.entries) key: ?value,
};

typedef AskJson = Map<String, Object?>;

AskJson asJson(Object? value) => value is Map ? value.cast<String, Object?>() : const {};

List<Object?> asList(Object? value) => value is List ? value : const [];

String? asString(Object? value) => value is String ? value : null;

double? asDouble(Object? value) => value is num ? value.toDouble() : null;

int? asInt(Object? value) => value is num ? value.toInt() : null;

bool? asBool(Object? value) => value is bool ? value : null;

List<String> asStrings(Object? value) => [
  for (final x in asList(value))
    if (x is String) x,
];
