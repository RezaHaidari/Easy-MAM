// Small helpers for reading loosely typed JSON maps from the native core.

typedef JsonMap = Map<String, dynamic>;

double asDouble(Object? v, [double fallback = 0]) => v is num ? v.toDouble() : fallback;
int asInt(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;
bool asBool(Object? v, [bool fallback = false]) => v is bool ? v : fallback;
String asString(Object? v, [String fallback = '']) => v is String ? v : fallback;
JsonMap asMap(Object? v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};
List<Object?> asList(Object? v) => v is List ? v.cast<Object?>() : const [];
List<double> asDoubles(Object? v) => asList(v).map((e) => asDouble(e)).toList(growable: false);
List<String> asStrings(Object? v) => asList(v).whereType<String>().toList(growable: false);
