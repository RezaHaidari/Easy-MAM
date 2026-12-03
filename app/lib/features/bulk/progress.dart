import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../shared/ui/feedback.dart';
import '../../shared/ui/lucide_icons.dart';
import '../../shared/ui/strings.dart';
import 'runner.dart';

/// The web's `lib/bulk/progress.ts`: a batch with its progress in a toast ("Renaming tag…
/// 12 of 40" with Cancel), then a summary that offers Undo (when the work recorded how) and
/// Retry for the items that failed. The app's toasts are the window's snack bars.
class BulkJob<T> {
  const BulkJob({
    required this.title,
    required this.items,
    required this.work,
    required this.label,
    required this.success,
    this.concurrency = 4,
    this.undoable = false,
    this.onSettled,
  });

  /// "Renaming tag" — shown while running, with the count.
  final String title;
  final List<T> items;
  final Future<BulkSkip?> Function(T item, BulkContext ctx) work;

  /// Name of an item for the failure list.
  final String Function(T item) label;

  /// Summary when everything went through: "Tag renamed on 40 assets".
  final String Function(int done) success;
  final int concurrency;

  /// Offer Undo afterwards (the work must register inverse operations).
  final bool undoable;

  /// After the run, after an Undo and after a Retry: refresh lists.
  final Future<void> Function()? onSettled;

  BulkJob<T> withItems(List<T> items) => BulkJob(
    title: title,
    items: items,
    work: work,
    label: label,
    success: success,
    concurrency: concurrency,
    undoable: undoable,
    onSettled: onSettled,
  );
}

enum _Tone { loading, success, warning, error }

ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _toast(
  ScaffoldMessengerState messenger, {
  required _Tone tone,
  required Widget title,
  Widget? description,
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 12),
}) {
  final c = messenger.context.mam;
  final icon = switch (tone) {
    _Tone.loading => const MamSpinner(size: 16),
    _Tone.success => Icon(LucideIcons.checkCircle, size: 16, color: c.ready),
    _Tone.warning => Icon(LucideIcons.alertTriangle, size: 16, color: c.warn),
    _Tone.error => Icon(LucideIcons.alertCircle, size: 16, color: c.danger),
  };
  return messenger.showSnackBar(
    SnackBar(
      duration: duration,
      // Toasts with a button go away too, as on the web.
      persist: false,
      action: action,
      content: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: icon),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle.merge(style: const TextStyle(fontWeight: FontWeight.w600), child: title),
                if (description != null) ...[
                  const SizedBox(height: 2),
                  DefaultTextStyle.merge(style: const TextStyle(fontSize: 12), child: description),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Runs [job] with its progress and summary in toasts on [messenger].
Future<BulkRun<T>> runBulkWithProgress<T>(ScaffoldMessengerState messenger, BulkJob<T> job) async {
  final signal = BulkSignal();
  final total = job.items.length;
  final finished = ValueNotifier(0);
  // The progress is the toast on screen (earlier ones make way), so it can be taken down.
  messenger.clearSnackBars();
  _toast(
    messenger,
    tone: _Tone.loading,
    title: Text(job.title),
    description: ValueListenableBuilder(
      valueListenable: finished,
      builder: (_, i, _) => Text(tr.bulkProgress(i, total)),
    ),
    duration: const Duration(days: 1),
    action: SnackBarAction(label: tr.cancel, onPressed: signal.abort),
  );
  final run = await runBulk(
    job.items,
    job.work,
    concurrency: job.concurrency,
    signal: signal,
    onProgress: (i, _) => finished.value = i,
  );
  await job.onSettled?.call();
  messenger.removeCurrentSnackBar();
  _summarize(messenger, job, run);
  return run;
}

void _summarize<T>(ScaffoldMessengerState messenger, BulkJob<T> job, BulkRun<T> run) {
  final undo = job.undoable && run.undo.isNotEmpty
      ? SnackBarAction(label: tr.bulkUndo, onPressed: () => unawaited(_undoRun(messenger, job, run)))
      : null;
  final failed = run.failed;
  final problems = [
    for (final r in failed.take(3)) '${job.label(r.item)}: ${r.reason ?? tr.bulkFailed}',
    if (failed.length > 3) tr.bulkAndNMore(failed.length - 3),
  ];
  final skipped = run.skipped.isEmpty
      ? ''
      : tr.bulkSkipped(
          run.skipped.length,
          {for (final r in run.skipped) r.reason ?? tr.bulkNothingToChange}.take(2).join('; '),
        );
  // Long enough to notice a mistake and undo it.
  final duration = Duration(seconds: undo != null ? 30 : 12);
  if (failed.isNotEmpty) {
    final description = [problems.join('\n'), skipped].where((s) => s.isNotEmpty).join('\n');
    _toast(
      messenger,
      tone: _Tone.error,
      title: Text(tr.bulkDoneFailed(run.done.length, job.items.length, failed.length)),
      description: description.isEmpty ? null : Text(description),
      duration: const Duration(seconds: 30),
      action: SnackBarAction(
        label: tr.bulkRetryFailed,
        onPressed: () => unawaited(runBulkWithProgress(messenger, job.withItems([for (final r in failed) r.item]))),
      ),
    );
  } else if (run.cancelled) {
    _toast(
      messenger,
      tone: _Tone.warning,
      title: Text(tr.bulkStoppedAfter(run.done.length, job.items.length)),
      description: skipped.isEmpty ? null : Text(skipped),
      duration: duration,
      action: undo,
    );
  } else {
    _toast(
      messenger,
      tone: _Tone.success,
      title: Text(job.success(run.done.length)),
      description: skipped.isEmpty ? null : Text(skipped),
      duration: duration,
      action: undo,
    );
  }
}

Future<void> _undoRun<T>(ScaffoldMessengerState messenger, BulkJob<T> job, BulkRun<T> run) async {
  messenger.clearSnackBars();
  _toast(messenger, tone: _Tone.loading, title: Text(tr.bulkUndoing), duration: const Duration(days: 1));
  final failed = await replayUndo(run.undo);
  await job.onSettled?.call();
  messenger.removeCurrentSnackBar();
  if (failed > 0) {
    _toast(messenger, tone: _Tone.error, title: Text(tr.bulkCouldNotUndo(failed)));
  } else {
    _toast(messenger, tone: _Tone.success, title: Text(tr.bulkUndone));
  }
}
