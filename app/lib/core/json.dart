/// Loosely typed JSON access helpers (config files are edited by hand).
library;

typedef JsonMap = Map<String, dynamic>;

JsonMap asJsonMap(Object? v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};
List<Object?> asJsonList(Object? v) => v is List ? v.cast<Object?>() : const [];
String? asStringOrNull(Object? v) => v is String ? v : null;
double asDoubleOr(Object? v, double fallback) => v is num ? v.toDouble() : fallback;
int asIntOr(Object? v, int fallback) => v is num ? v.toInt() : fallback;
bool asBoolOr(Object? v, bool fallback) => v is bool ? v : fallback;

/// Recursive merge: values in [patch] override [base]; nested maps are merged,
/// `null` removes a key (JSON merge-patch semantics).
JsonMap deepMerge(JsonMap base, JsonMap patch) {
  final out = <String, dynamic>{...base};
  patch.forEach((key, value) {
    if (value == null) {
      out.remove(key);
    } else if (value is Map && out[key] is Map) {
      out[key] = deepMerge(asJsonMap(out[key]), asJsonMap(value));
    } else {
      out[key] = value;
    }
  });
  return out;
}

/// Read a nested value by dotted path ("smoothing.window_sec").
Object? jsonPath(JsonMap map, String path) {
  Object? cur = map;
  for (final part in path.split('.')) {
    if (cur is! Map) return null;
    cur = cur[part];
  }
  return cur;
}

/// Return a copy of [map] with the dotted [path] set to [value] (creating maps as needed).
JsonMap withJsonPath(JsonMap map, String path, Object? value) {
  final parts = path.split('.');
  JsonMap setIn(JsonMap m, int i) {
    final out = <String, dynamic>{...m};
    if (i == parts.length - 1) {
      out[parts[i]] = value;
    } else {
      out[parts[i]] = setIn(asJsonMap(m[parts[i]]), i + 1);
    }
    return out;
  }

  return setIn(map, 0);
}
