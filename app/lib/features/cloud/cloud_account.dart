import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/json.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../data/cloud/shared_session.dart';
import '../../data/cloud/store_links.dart';
import '../settings/settings_controller.dart';
import 'cloud_sign_in.dart';

/// Whether the app shows only its login page until the person is signed in (always in
/// the app; tests of the library alone turn it off).
final signInRequiredProvider = Provider<bool>((ref) => true);

enum CloudPhase {
  /// Reading the saved session.
  starting,
  signedOut,

  /// The sign-in sheet is open, or its code is being exchanged.
  signingIn,

  /// The account belongs to several projects: one is chosen.
  chooseProject,

  /// A new account: its workspace is created (or the invitation accepted).
  createWorkspace,

  /// The account is signed in elsewhere: continuing here signs that session out.
  confirmTakeOver,

  /// The project's license is not active: a plan is chosen in the Store, then signing in
  /// again opens it.
  licenseInactive,
  signedIn,
}

class CloudAccountState {
  const CloudAccountState({
    this.phase = CloudPhase.starting,
    this.session,
    this.error,
    this.pending,
    this.quota,
    this.plan,
    this.busy = false,
  });

  final CloudPhase phase;
  final CloudSession? session;

  /// What went wrong last, fit to show.
  final String? error;

  /// The sign-in step waiting for the person (projects to choose from, registration).
  final IdentityResult? pending;
  final ProjectQuota? quota;
  final CloudPlan? plan;

  /// A step is in progress (buttons wait).
  final bool busy;

  bool get signedIn => phase == CloudPhase.signedIn && session != null;
  CloudUser? get user => session?.token.user;
  CloudProject? get project => session?.token.project;

  CloudAccountState copyWith({
    CloudPhase? phase,
    CloudSession? Function()? session,
    String? Function()? error,
    IdentityResult? Function()? pending,
    ProjectQuota? Function()? quota,
    CloudPlan? Function()? plan,
    bool? busy,
  }) => CloudAccountState(
    phase: phase ?? this.phase,
    session: session != null ? session() : this.session,
    error: error != null ? error() : this.error,
    pending: pending != null ? pending() : this.pending,
    quota: quota != null ? quota() : this.quota,
    plan: plan != null ? plan() : this.plan,
    busy: busy ?? this.busy,
  );
}

/// The cloud client for the server in settings (a new one when the address changes).
final cloudClientProvider = Provider<CloudClient>((ref) {
  final client = CloudClient(ref.watch(settingsProvider.select((s) => s.cloudServer)));
  ref.onDispose(client.close);
  return client;
});

final cloudApiProvider = Provider<CloudApi>((ref) => CloudApi(ref.watch(cloudClientProvider)));

final cloudAccountProvider = NotifierProvider<CloudAccount, CloudAccountState>(CloudAccount.new);

/// The Easy MAM Cloud account: signing in and out, the saved session (shared with the
/// Finder / Files extension on macOS and iOS; a private store elsewhere), the
/// project's storage and the person's plan.
class CloudAccount extends Notifier<CloudAccountState> {
  static const _secretKey = 'cloud.session';

  CloudClient get _client => ref.read(cloudClientProvider);
  CloudApi get _api => ref.read(cloudApiProvider);

  CloudCapabilities? _capabilities;

  @override
  CloudAccountState build() {
    final client = ref.watch(cloudClientProvider);
    client.onSession = _onSession;
    Future.microtask(_restore);
    return const CloudAccountState();
  }

  /// The tokens changed (refresh) or the server ended the session.
  void _onSession(CloudSession? session) {
    unawaited(_save(session));
    if (!ref.mounted) return;
    if (session == null) {
      if (state.phase == CloudPhase.signedIn) {
        state = const CloudAccountState(
          phase: CloudPhase.signedOut,
          error: 'Your cloud session ended. Please sign in again.',
        );
      }
    } else if (state.phase == CloudPhase.signedIn) {
      state = state.copyWith(session: () => session);
    }
  }

  Future<void> _save(CloudSession? session) async {
    final platform = ref.read(platformServicesProvider);
    try {
      // Shared with the Finder / Files extension (macOS, iOS).
      if (_client.shared case final shared?) return await shared.write(_client.server, session);
      if (session == null) {
        await platform.secureDelete(_secretKey);
      } else {
        await platform.secureWrite(_secretKey, jsonEncode({'server': _client.server, 'session': session.toJson()}));
      }
    } on Object {
      // the account still works this run; it is asked for again next time
    }
  }

  Future<void> _restore() async {
    if (!ref.mounted) return;
    CloudSession? saved;
    final platform = ref.read(platformServicesProvider);
    try {
      // Where the Finder / Files extension can read (and renew) it too; an older session
      // moves there by itself.
      final dir = await platform.cloudSessionDirectory();
      if (dir != null) {
        final shared = SharedSessionFile(Directory(dir));
        _client.shared = shared;
        saved = await shared.read(_client.server);
      } else {
        final raw = await platform.secureRead(_secretKey);
        if (raw != null) {
          final j = asJsonMap(jsonDecode(raw));
          if (j['server'] == _client.server) saved = CloudSession.fromJson(asJsonMap(j['session']));
        }
      }
    } on Object {
      saved = null;
    }
    if (!ref.mounted) return;
    if (saved == null || saved.token.refreshExpires.isBefore(DateTime.now().toUtc())) {
      state = const CloudAccountState(phase: CloudPhase.signedOut);
      return;
    }
    _client.session = saved;
    state = CloudAccountState(phase: CloudPhase.signedIn, session: saved);
    unawaited(refreshDetails());
  }

  Future<CloudCapabilities> _caps() async => _capabilities ??= await _api.capabilities();

  /// The server's Store product (null before its capabilities are read, or when it has none).
  String? get storeProductId => _capabilities?.storeProductId;

  /// Opens the sign-in sheet ([register]: account creation; [force]: continue although
  /// signed in elsewhere) and finishes signing in, or moves to the step that needs the
  /// person (project choice, workspace creation, take-over).
  Future<void> signIn({bool register = false, bool force = false}) async {
    if (state.busy) return;
    final invitation = state.pending?.invitationToken;
    state = state.copyWith(phase: CloudPhase.signingIn, busy: true, error: () => null);
    try {
      final caps = await _caps();
      if (!caps.browserSignIn) {
        throw const CloudException('This server signs in with a password. Use its web page for now.');
      }
      final endpoint = force
          ? caps.forceLoginEndpoint ?? caps.loginEndpoint!
          : register
          ? caps.registerEndpoint ?? caps.loginEndpoint!
          : caps.loginEndpoint!;
      final code = await CloudSignIn(
        _client,
        ref.read(platformServicesProvider),
      ).code(endpoint, invitationToken: invitation);
      if (!ref.mounted) return;
      if (code == null) {
        state = state.copyWith(phase: CloudPhase.signedOut, busy: false, pending: () => null);
        return;
      }
      await _accept(await _api.exchangeCode(caps.exchangeCodeEndpoint ?? '/api/Login/ExchangeCode', code));
    } on CloudException catch (e) {
      _fail(e.message);
    }
  }

  /// One of the account's projects.
  Future<void> chooseProject(int projectId) async {
    final token = state.pending?.projectSelectionToken;
    if (token == null || state.busy) return;
    state = state.copyWith(busy: true, error: () => null);
    try {
      await _accept(await _api.selectProject(token, projectId));
    } on CloudException catch (e) {
      _fail(e.message, keep: CloudPhase.chooseProject);
    }
  }

  /// A new account's own workspace (or the project it was invited to).
  Future<void> createWorkspace() async {
    final pending = state.pending;
    final token = pending?.registrationToken;
    if (token == null || state.busy) return;
    state = state.copyWith(busy: true, error: () => null);
    try {
      await _accept(await _api.completeRegistration(token, invitationToken: pending?.invitationToken));
    } on CloudException catch (e) {
      _fail(e.message, keep: CloudPhase.createWorkspace);
    }
  }

  Future<void> _accept(IdentityResult result) async {
    if (!ref.mounted) return;
    switch (result.status) {
      case 'login_ready':
        final token = result.token;
        if (token == null) throw const CloudException('Sign-in did not open a project. Please try again.');
        _client.begin(token, storeAuth: result.storeAuth, profile: result.profile);
        state = CloudAccountState(phase: CloudPhase.signedIn, session: _client.session);
        unawaited(refreshDetails());
      case 'requires_project_selection':
        state = state.copyWith(phase: CloudPhase.chooseProject, pending: () => result, busy: false);
      case 'requires_registration' || 'incomplete_registration':
        state = state.copyWith(phase: CloudPhase.createWorkspace, pending: () => result, busy: false);
      case 'force_login_required':
        state = state.copyWith(phase: CloudPhase.confirmTakeOver, pending: () => result, busy: false);
      case 'no_project_membership':
        _fail(result.message ?? 'Your account is not part of a project yet. Ask a project owner to invite you.');
      case 'blocked':
        _fail(result.message ?? 'This account is blocked. Contact your administrator.');
      case 'license_inactive':
        // A sign-in that cannot open the project is not tried again by itself.
        _client.forget();
        await _save(null);
        if (ref.mounted) state = const CloudAccountState(phase: CloudPhase.licenseInactive);
      default:
        _fail(result.message ?? 'Sign-in could not be completed. Please try again.');
    }
  }

  void _fail(String message, {CloudPhase keep = CloudPhase.signedOut}) {
    if (!ref.mounted) return;
    state = state.copyWith(phase: keep, busy: false, error: () => message);
  }

  /// Back to the start of signing in (from a step the person does not want to finish).
  void cancelStep() {
    if (state.phase == CloudPhase.signingIn) unawaited(ref.read(platformServicesProvider).cancelAuthentication());
    state = const CloudAccountState(phase: CloudPhase.signedOut);
  }

  /// Signs out here and on the server (other devices stay signed in). [store]: also out of
  /// the identity provider and the EMS Store in the browser that signs in, so another account
  /// can sign in next.
  Future<void> signOut({bool store = false}) async {
    const back = '${CloudSignIn.scheme}://auth/signed-out';
    final platform = ref.read(platformServicesProvider);
    String? endSession;
    try {
      endSession = await _api.logout(back).timeout(const Duration(seconds: 10));
    } on Object {
      // signed out here all the same
    }
    _client.forget();
    await _save(null);
    if (store) {
      for (final url in [?endSession, storeLogoutUrl(back).toString()]) {
        try {
          await platform.authenticate(Uri.parse(url), callbackScheme: CloudSignIn.scheme);
        } on Object {
          // the next page is opened all the same
        } finally {
          await platform.cancelAuthentication();
        }
      }
    }
    if (ref.mounted) state = const CloudAccountState(phase: CloudPhase.signedOut);
  }

  /// The project's storage use and the person's plan.
  Future<void> refreshDetails() async {
    if (!state.signedIn) return;
    try {
      final quota = await _api.quota();
      if (ref.mounted && state.signedIn) state = state.copyWith(quota: () => quota);
    } on CloudException {
      // shown as unavailable
    }
    if (!ref.mounted) return;
    try {
      final caps = await _caps();
      if (!ref.mounted) return;
      final plan = await _api.plan(productId: caps.storeProductId);
      if (ref.mounted && state.signedIn) state = state.copyWith(plan: () => plan);
    } on CloudException {
      // shown as unavailable
    }
  }

  /// Signs in to another server (the current session ends).
  Future<void> setServer(String address) async {
    final server = CloudClient.normalizeServer(address);
    if (server == _client.server) return;
    if (state.signedIn) await signOut();
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(cloudServer: server));
  }
}
