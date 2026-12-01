import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api_people.dart';
import 'cloud_account.dart';
import 'search/media_search.dart' show cloudCapabilitiesProvider;

export 'search/media_search.dart' show cloudCapabilitiesProvider;

/// Connect AI and Manage → AI & API: only where the server offers personal API tokens
/// (the web's `apiTokensAvailable`).
final apiTokensAvailableProvider = Provider<bool>(
  (ref) => ref.watch(cloudCapabilitiesProvider).value?.apiTokens ?? false,
);

/// Face recognition for this project (People in the rail, face boxes, the People tab): the
/// module is on and `Face/capabilities` answers, asked once per project (the web's
/// `useFaceAvailable`).
final faceAvailableProvider = FutureProvider<bool>((ref) async {
  final caps = await ref.watch(cloudCapabilitiesProvider.future);
  final project = ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  if (caps == null || project == null || !caps.faceModule) return false;
  return ref.read(cloudApiProvider).faceAvailable();
});
