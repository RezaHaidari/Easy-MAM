import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api_people.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../cloud/cloud_account.dart';

/// Search the archive with a photo (the web's `lib/face/photo-search.ts`): upload it, wait while
/// its faces are found, then find every asset with the faces chosen. The photo is read once;
/// changing the faces, Any / All, the samples or the strictness only searches again (from the
/// first page), and an answer that arrives after a newer request is ignored. The page that shows
/// it is `/search?fq=1`.
const photoExtensions = ['jpg', 'jpeg', 'png', 'webp'];
const _maxBytes = 8 * 1024 * 1024;
const _page = 20;

enum PhotoStage { idle, uploading, reading, ready, failed, expired }

class PhotoSearchState {
  const PhotoSearchState({
    this.stage = PhotoStage.idle,
    this.bytes,
    this.fileName,
    this.query,
    this.chosen = const [],
    this.mode = 'any',
    this.samples = 3,
    this.strictness = FaceThreshold.balanced,
    this.items = const [],
    this.matches = const {},
    this.total = 0,
    this.pageIndex = 0,
    this.searching = false,
    this.error,
  });

  final PhotoStage stage;

  /// The photo, for showing it with its face boxes.
  final Uint8List? bytes;
  final String? fileName;
  final FaceQuery? query;

  /// Faces of the photo to look for (query indices).
  final List<int> chosen;

  /// any | all.
  final String mode;

  /// 3 | 5.
  final int samples;
  final FaceThreshold strictness;
  final List<CloudAsset> items;
  final Map<int, List<FaceMatch>> matches;
  final int total;
  final int pageIndex;
  final bool searching;
  final String? error;

  PhotoSearchState copyWith({
    PhotoStage? stage,
    FaceQuery? query,
    List<int>? chosen,
    String? mode,
    int? samples,
    FaceThreshold? strictness,
    List<CloudAsset>? items,
    Map<int, List<FaceMatch>>? matches,
    int? total,
    int? pageIndex,
    bool? searching,
    String? error,
    bool clearError = false,
  }) => PhotoSearchState(
    stage: stage ?? this.stage,
    bytes: bytes,
    fileName: fileName,
    query: query ?? this.query,
    chosen: chosen ?? this.chosen,
    mode: mode ?? this.mode,
    samples: samples ?? this.samples,
    strictness: strictness ?? this.strictness,
    items: items ?? this.items,
    matches: matches ?? this.matches,
    total: total ?? this.total,
    pageIndex: pageIndex ?? this.pageIndex,
    searching: searching ?? this.searching,
    error: clearError ? null : error ?? this.error,
  );
}

/// Why a photo cannot be searched with, before uploading it (null: it can).
String? photoProblem(String name, int size) {
  final ext = name.contains('.') ? name.substring(name.lastIndexOf('.') + 1).toLowerCase() : '';
  if (!photoExtensions.contains(ext)) return 'Use a JPEG, PNG or WebP photo.';
  if (size > _maxBytes) return 'The photo is larger than 8 MB.';
  return null;
}

String _contentType(String name) {
  final ext = name.substring(name.lastIndexOf('.') + 1).toLowerCase();
  return ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
}

final photoSearchProvider = NotifierProvider<PhotoSearch, PhotoSearchState>(PhotoSearch.new);

class PhotoSearch extends Notifier<PhotoSearchState> {
  var _seq = 0;
  var _run = 0;

  @override
  PhotoSearchState build() => const PhotoSearchState();

  /// Asks for a photo (JPEG, PNG or WebP) and starts searching with it; false when none was
  /// chosen.
  Future<bool> pick() async {
    final file = await openFile(
      acceptedTypeGroups: const [XTypeGroup(label: 'Photos', extensions: photoExtensions)],
    );
    if (file == null) return false;
    unawaited(startFile(file.path));
    return true;
  }

  Future<void> startFile(String path) async {
    final f = File(path);
    await start(await f.readAsBytes(), f.uri.pathSegments.last);
  }

  Future<void> start(Uint8List bytes, String fileName) async {
    final run = ++_run;
    _seq++;
    final problem = photoProblem(fileName, bytes.length);
    state = PhotoSearchState(
      stage: problem != null ? PhotoStage.failed : PhotoStage.uploading,
      bytes: bytes,
      fileName: fileName,
      error: problem,
    );
    if (problem != null) return;
    final api = ref.read(cloudApiProvider);
    try {
      var query = await api.uploadFaceQuery(bytes, fileName, _contentType(fileName));
      if (run != _run) return;
      state = state.copyWith(stage: PhotoStage.reading, query: query);
      // The photo is read in the background: usually a second or two.
      for (var i = 0; query.status == 'Pending' && i < 90; i++) {
        await Future<void>.delayed(Duration(milliseconds: i < 5 ? 600 : 1500));
        if (run != _run) return;
        query = await api.getFaceQuery(query.id);
      }
      if (run != _run) return;
      if (query.status != 'Completed') {
        state = state.copyWith(
          stage: PhotoStage.failed,
          query: query,
          error: query.error ?? 'The photo could not be read.',
        );
        return;
      }
      state = state.copyWith(stage: PhotoStage.ready, query: query, chosen: [for (final f in query.faces) f.index]);
      await _search(0);
    } on Object catch (e) {
      if (run != _run) return;
      state = faceQueryExpired(e)
          ? state.copyWith(stage: PhotoStage.expired)
          : state.copyWith(stage: PhotoStage.failed, error: e is CloudException ? e.message : '$e');
    }
  }

  Future<void> _search(int pageIndex) async {
    final s = state;
    final q = s.query;
    if (q == null || s.chosen.isEmpty) {
      state = s.copyWith(items: const [], matches: const {}, total: 0, pageIndex: 0, searching: false);
      return;
    }
    final mine = ++_seq;
    state = s.copyWith(
      searching: true,
      clearError: true,
      items: pageIndex == 0 ? const [] : null,
      matches: pageIndex == 0 ? const {} : null,
      total: pageIndex == 0 ? 0 : null,
    );
    try {
      final page = await ref.read(cloudApiProvider).faceSearch({
        'request_id': q.id,
        if (s.chosen.length != q.faces.length) 'face_indices': s.chosen,
        'match_mode': s.mode,
        'threshold': s.strictness.value,
        'index': pageIndex,
        'limit': _page,
        'facesPerAsset': s.samples,
      });
      if (mine != _seq) return;
      state = state.copyWith(
        items: pageIndex == 0 ? page.items : [...state.items, ...page.items],
        matches: pageIndex == 0 ? page.matches : {...state.matches, ...page.matches},
        total: page.total,
        pageIndex: pageIndex,
        searching: false,
      );
    } on Object catch (e) {
      if (mine != _seq) return;
      state = faceQueryExpired(e)
          ? state.copyWith(stage: PhotoStage.expired, searching: false)
          : state.copyWith(searching: false, error: e is CloudException ? e.message : '$e');
    }
  }

  void toggle(int index) {
    final chosen = state.chosen;
    state = state.copyWith(
      chosen: chosen.contains(index) ? chosen.where((x) => x != index).toList() : ([...chosen, index]..sort()),
    );
    unawaited(_search(0));
  }

  void set({String? mode, int? samples, FaceThreshold? strictness}) {
    state = state.copyWith(mode: mode, samples: samples, strictness: strictness);
    unawaited(_search(0));
  }

  void more() {
    final s = state;
    if (!s.searching && s.items.length < s.total) unawaited(_search(s.pageIndex + 1));
  }

  void reset() {
    _run++;
    _seq++;
    state = const PhotoSearchState();
  }
}
