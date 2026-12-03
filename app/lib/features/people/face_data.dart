import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_people.dart';
import '../../data/cloud/cloud_client.dart';
import '../../l10n/app_localizations.dart';
import '../cloud/cloud_account.dart';

/// Bumped by every change to face data (a name, a merge, an analysis): every view of faces
/// loads again, so a name given once shows everywhere (the web's `invalidateQueries(face)`).
final faceRevisionProvider = NotifierProvider<FaceRevision, int>(FaceRevision.new);

class FaceRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// One server read that keeps its last answer while a newer one loads (the web's
/// `useQuery` with `keepPreviousData`); an answer that arrives after a newer request is dropped.
class Fetch<T> extends ChangeNotifier {
  Fetch(this._fetch);

  Future<T> Function() _fetch;
  T? data;
  Object? error;
  bool fetching = false;
  int _seq = 0;
  bool _disposed = false;

  /// Nothing has arrived yet (no data, no error).
  bool get pending => data == null && error == null;

  /// Loads (with [fetch] from now on, when given); [clear] forgets the last answer first.
  Future<void> run({Future<T> Function()? fetch, bool clear = false}) async {
    if (fetch != null) _fetch = fetch;
    final mine = ++_seq;
    if (clear) {
      data = null;
      error = null;
    }
    fetching = true;
    _notify();
    try {
      final d = await _fetch();
      if (mine != _seq || _disposed) return;
      data = d;
      error = null;
    } on Object catch (e) {
      if (mine != _seq || _disposed) return;
      error = e;
    }
    fetching = false;
    _notify();
  }

  /// Drops an answer still on its way.
  void cancel() {
    _seq++;
    fetching = false;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Changes to faces: each refreshes every face view once it settles.
class FaceActions {
  FaceActions(this.ref);
  final WidgetRef ref;

  CloudApi get _api => ref.read(cloudApiProvider);

  Future<T> _run<T>(Future<T> Function(CloudApi api) call) async {
    try {
      return await call(_api);
    } finally {
      ref.read(faceRevisionProvider.notifier).bump();
    }
  }

  Future<int> assign(List<int> faceIds, {int? personId, String? name}) =>
      _run((a) => a.assignFaces(faceIds, personId: personId, name: name));
  Future<void> rename(int id, String name) => _run((a) => a.renamePerson(id, name));
  Future<void> merge(int source, int target) => _run((a) => a.mergePerson(source, target));
  Future<void> review(List<int> ids, FaceReview action) =>
      _run((a) => Future.wait([for (final id in ids) a.reviewFace(id, action)]));
  Future<List<int>> start(List<int> fileIds) => _run((a) => a.startFaceJobs(fileIds));
  Future<void> retry(int jobId) => _run((a) => a.retryFaceJob(jobId));
}

/// Plain words for the server's face errors (`{ code, detail }`), else the server's message.
String faceError(Object? e, AppLocalizations l) => switch (faceErrorCode(e)) {
  'already_assigned' => l.pplErrAlreadyAssigned,
  'rejection_conflict' => l.pplErrRejectionConflict,
  'already_completed' => l.pplErrAlreadyCompleted,
  'job_exists' => l.pplErrJobExists,
  'retry_existing' || 'not_failed' => l.pplErrNotFailed,
  'queue_unavailable' => l.pplErrQueueUnavailable,
  'query_expired' => l.pplErrQueryExpired,
  'query_not_ready' => l.pplErrQueryNotReady,
  'face_disabled' => l.pplErrFaceDisabled,
  _ => e is CloudException ? e.message : '$e',
};

enum ToastVariant { normal, success, destructive, warning }

/// A short message at the bottom of the window (the web's `toast`): a title and a line.
void showToast(BuildContext context, String title, {String? description, ToastVariant variant = ToastVariant.normal}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 4),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (description != null && description.isNotEmpty) Text(description),
        ],
      ),
      backgroundColor: switch (variant) {
        ToastVariant.destructive => const Color(0xFFB3261E),
        _ => null,
      },
    ),
  );
}

/// A value that follows another after [delay] without changes (the web's `useDebounced`).
class Debounced {
  Debounced(this.onChanged, {this.delay = const Duration(milliseconds: 250)});
  final void Function(String value) onChanged;
  final Duration delay;
  Timer? _timer;

  void call(String value) {
    _timer?.cancel();
    _timer = Timer(delay, () => onChanged(value));
  }

  void dispose() => _timer?.cancel();
}

/// "1 person" / "{n} people" and the other counts (a short-hand for the face views).
extension FaceL10n on BuildContext {
  AppLocalizations get fl => l10n;
}
