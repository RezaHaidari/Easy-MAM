import 'dart:async';
import 'dart:math' as math;

import '../../data/cloud/cloud_client.dart';

/// The web's `lib/bulk/runner.ts`: runs one piece of work per item (asset, tag, folder) a few
/// at a time. The API has no bulk endpoints, so every batch feature (tag rename, batch edit,
/// ratings, CSV columns) goes through this: progress, Cancel, a result per item, Retry of the
/// failed ones, and an undo log that the work fills with the inverse of what it changed.

enum BulkOutcome { done, skipped, failed }

class BulkResult<T> {
  const BulkResult(this.item, this.outcome, [this.reason]);

  final T item;
  final BulkOutcome outcome;

  /// Why it was skipped or failed, in words for the summary.
  final String? reason;
}

/// Dart's stand-in for the web's `AbortSignal`: Cancel sets it, the work checks it between
/// requests (a request already sent is let finish).
class BulkSignal {
  bool _aborted = false;
  final _listeners = <void Function()>[];

  bool get aborted => _aborted;

  void abort() {
    if (_aborted) return;
    _aborted = true;
    for (final l in List.of(_listeners)) {
      l();
    }
    _listeners.clear();
  }

  void onAbort(void Function() listener) => _aborted ? listener() : _listeners.add(listener);

  /// Throws [BulkCancelled] once aborted (between steps of a piece of work).
  void check() {
    if (_aborted) throw const BulkCancelled();
  }
}

/// A failure of a piece of work, in words for the summary.
class BulkError implements Exception {
  const BulkError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Work cut short by Cancel.
class BulkCancelled implements Exception {
  const BulkCancelled();
}

class BulkContext {
  BulkContext(this.signal, this._undo);

  final BulkSignal signal;
  final void Function(Future<void> Function() op) _undo;

  /// Registers how to reverse a change that was just made (replayed newest first by Undo).
  void undo(Future<void> Function() op) => _undo(op);
}

/// What the work returns: null (done), or [BulkSkip] with its reason.
class BulkSkip {
  const BulkSkip([this.reason]);
  final String? reason;
}

class BulkRun<T> {
  const BulkRun({required this.results, required this.cancelled, required this.undo});

  final List<BulkResult<T>> results;
  final bool cancelled;

  /// Inverse operations, newest first.
  final List<Future<void> Function()> undo;

  List<T> get done => [
    for (final r in results)
      if (r.outcome == BulkOutcome.done) r.item,
  ];
  List<BulkResult<T>> get skipped => results.where((r) => r.outcome == BulkOutcome.skipped).toList();
  List<BulkResult<T>> get failed => results.where((r) => r.outcome == BulkOutcome.failed).toList();
}

/// An error in words: the server's message for a [CloudException].
String bulkErrorMessage(Object error) => switch (error) {
  CloudException(:final message) => message,
  BulkError(:final message) => message,
  Exception() when '$error'.startsWith('Exception: ') => '$error'.substring('Exception: '.length),
  _ => '$error',
};

/// Runs [work] for each of [items], [concurrency] at a time (default 4).
Future<BulkRun<T>> runBulk<T>(
  List<T> items,
  Future<BulkSkip?> Function(T item, BulkContext ctx) work, {
  int concurrency = 4,
  BulkSignal? signal,
  void Function(int finished, int total)? onProgress,
  String Function(Object error) describe = bulkErrorMessage,
}) async {
  final limit = math.max(1, concurrency);
  final sig = signal ?? BulkSignal();
  final results = List<BulkResult<T>?>.filled(items.length, null);
  final undo = <Future<void> Function()>[];
  var next = 0;
  var finished = 0;

  Future<void> worker() async {
    while (!sig.aborted) {
      final i = next++;
      if (i >= items.length) return;
      final item = items[i];
      try {
        final out = await work(item, BulkContext(sig, (op) => undo.insert(0, op)));
        results[i] = out == null
            ? BulkResult(item, BulkOutcome.done)
            : BulkResult(item, BulkOutcome.skipped, out.reason);
      } catch (error) {
        // Work cut short by Cancel is not a failure: it simply did not run.
        if (sig.aborted) return;
        results[i] = BulkResult(item, BulkOutcome.failed, describe(error));
      }
      finished++;
      onProgress?.call(finished, items.length);
    }
  }

  await Future.wait([for (var i = 0; i < math.min(limit, items.length); i++) worker()]);
  final list = results.whereType<BulkResult<T>>().toList();
  return BulkRun(results: list, cancelled: sig.aborted && list.length < items.length, undo: undo);
}

/// Replays an undo log (newest change first); the number of steps that could not be undone.
Future<int> replayUndo(List<Future<void> Function()> ops) async {
  var failed = 0;
  for (final op in ops) {
    try {
      await op();
    } catch (_) {
      failed++;
    }
  }
  return failed;
}
