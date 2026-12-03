// What the on-device models produced, kept so a second look is instant (the web's
// lib/ai/cache.ts): in memory (bounded, least recently used out first) and, when the app sets
// [aiCacheStorage], in its storage too (the web keeps them in sessionStorage for the tab). Keys
// include the operation, the languages and a hash of the input.

import 'dart:async';

import 'text.dart';

const _max = 2000;
final _memory = <String, String>{};

/// Prefix of every key written to [aiCacheStorage].
const aiCachePrefix = 'mam.ai.';

/// Where answers are kept beyond memory (the web's sessionStorage). Keys arrive with
/// [aiCachePrefix]; [clear] removes every key that starts with the prefix it is given.
class AiCacheStorage {
  const AiCacheStorage({required this.read, required this.write, required this.clear});

  final String? Function(String key) read;
  final void Function(String key, String value) write;
  final void Function(String prefix) clear;
}

/// Set by the app to keep answers in its storage; null keeps them in memory only.
AiCacheStorage? aiCacheStorage;

/// `op:part:part:hash` of the input.
String cacheKey(String op, String text, [List<String?> parts = const []]) =>
    [op, for (final p in parts) p ?? '', hashText(text)].join(':');

String? cached(String key) {
  final hit = _memory.remove(key);
  if (hit != null) {
    _memory[key] = hit;
    return hit;
  }
  try {
    final stored = aiCacheStorage?.read(aiCachePrefix + key);
    if (stored != null) {
      remember(key, stored, persist: false);
      return stored;
    }
  } catch (_) {
    // Storage unavailable.
  }
  return null;
}

void remember(String key, String value, {bool persist = true}) {
  _memory[key] = value;
  if (_memory.length > _max) _memory.remove(_memory.keys.first);
  if (!persist) return;
  try {
    aiCacheStorage?.write(aiCachePrefix + key, value);
  } catch (_) {
    // Full or unavailable: memory only.
  }
}

final _pending = <String, Future<String>>{};

/// Runs [make] once per key; concurrent callers share the same future.
Future<String> memo(String key, Future<String> Function() make) {
  final hit = cached(key);
  if (hit != null) return Future.value(hit);
  final running = _pending[key];
  if (running != null) return running;
  final future = make()
      .then((value) {
        remember(key, value);
        return value;
      })
      .whenComplete(() {
        _pending.remove(key);
      });
  _pending[key] = future;
  return future;
}

void clearAiCache() {
  _memory.clear();
  try {
    aiCacheStorage?.clear(aiCachePrefix);
  } catch (_) {
    // Ignore.
  }
}
