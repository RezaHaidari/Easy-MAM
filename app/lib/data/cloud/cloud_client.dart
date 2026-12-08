import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/json.dart';
import 'cloud_models.dart';
import 'shared_session.dart';

/// A failed cloud request, with a message fit to show.
/// A request body sent as it is, with its own content type (multipart forms).
class RawBody {
  const RawBody(this.bytes, this.contentType);
  final Uint8List bytes;
  final String contentType;
}

class CloudException implements Exception {
  const CloudException(
    this.message, {
    this.status = 0,
    this.code = 'unknown_error',
    this.retryAfter = Duration.zero,
    this.request,
    this.scope,
  });

  final String message;
  final int status;
  final String code;
  final Duration retryAfter;

  /// The call that failed, e.g. `GET Bin/getSubBinList` (shown as details).
  final String? request;

  /// The operation an approval is asked for (428 `mfa_required`).
  final String? scope;

  /// The server asks for an authenticator code (or to set one up) before going on.
  bool get mfaRequired => status == 428 && (code == 'mfa_required' || code == 'mfa_setup_required');

  bool get unauthorized => status == 401;
  bool get offline => status == 0;

  /// The server or the network may answer again soon (worth trying again by itself).
  bool get temporary => status == 0 || status == 408 || status == 502 || status == 503 || status == 504;

  /// What failed, for the details line: `GET Bin/getSubBinList · HTTP 503`.
  String? get details => request == null ? null : (status == 0 ? request : '$request · HTTP $status');

  CloudException withRequest(String request) => this.request != null
      ? this
      : CloudException(message, status: status, code: code, retryAfter: retryAfter, request: request, scope: scope);

  @override
  String toString() => message;
}

/// Signed in to a project: its tokens, the Store credential and the refresh cookie.
class CloudSession {
  const CloudSession({required this.token, this.storeAuth, this.profile, this.cookies = const {}});

  factory CloudSession.fromJson(JsonMap j) => CloudSession(
    token: CloudToken.fromJson(asJsonMap(j['token'])),
    storeAuth: StoreAuth.fromJson(j['storeAuth']),
    profile: CloudProfile.fromJson(j['profile']),
    cookies: {for (final e in asJsonMap(j['cookies']).entries) e.key: '${e.value}'},
  );

  final CloudToken token;
  final StoreAuth? storeAuth;
  final CloudProfile? profile;

  /// The server's /api/Login cookies (its HttpOnly refresh cookie), sent back on refresh.
  final Map<String, String> cookies;

  CloudSession copyWith({CloudToken? token, StoreAuth? storeAuth, Map<String, String>? cookies}) => CloudSession(
    token: token ?? this.token,
    storeAuth: storeAuth ?? this.storeAuth,
    profile: profile,
    cookies: cookies ?? this.cookies,
  );

  JsonMap toJson() => {
    'token': token.toJson(),
    'storeAuth': storeAuth?.toJson(),
    'profile': profile?.toJson(),
    'cookies': cookies,
  };
}

/// The Easy MAM public API (`<server>/api/…`) over dart:io: the project's bearer token and
/// `id_project` on every call, the session refreshed shortly before it expires (and once
/// more on a 401), one refresh at a time; uploads report their progress.
class CloudClient {
  CloudClient(String server, {HttpClient? http}) : server = normalizeServer(server), _http = http ?? newHttpClient() {
    _http
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 30);
  }

  /// Where network calls run: the current zone, unless a test sets another (widget tests
  /// run on a simulated clock that real sockets cannot wait for).
  static Zone? ioZone;

  static Future<T> io<T>(Future<T> Function() call) => ioZone == null ? call() : ioZone!.run(call);

  /// An HTTP client made in [ioZone] (widget tests replace the clients made in theirs).
  static HttpClient newHttpClient() => ioZone == null ? HttpClient() : ioZone!.run(HttpClient.new);

  /// The public origin, e.g. `https://mam.example.com` (a trailing `/api` is dropped).
  final String server;
  final HttpClient _http;

  CloudSession? session;

  /// Where the session is shared with another process (the Finder / Files extension), when
  /// it is: its renewals are picked up, and this client renews only under its lock.
  SharedSessionFile? shared;

  /// Called whenever the session's tokens change (to keep them), and with null when the
  /// server ended it.
  void Function(CloudSession? session)? onSession;

  Future<void>? _refreshing;
  DateTime _coolDownUntil = DateTime.fromMillisecondsSinceEpoch(0);

  static String normalizeServer(String raw) {
    var value = raw.trim();
    if (value.isEmpty) throw const CloudException('Enter the address of your Easy MAM server.');
    if (!value.contains('://')) value = 'https://$value';
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !(uri.isScheme('https') || uri.isScheme('http')) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const CloudException('Enter a server address like https://mam.example.com.');
    }
    final path = uri.path.replaceAll(RegExp(r'/+$'), '').replaceAll(RegExp(r'/api$', caseSensitive: false), '');
    return '${uri.scheme}://${uri.authority}$path';
  }

  Uri api(String endpoint, [Map<String, Object?> query = const {}]) {
    final path = endpoint.startsWith('/api/') ? endpoint : '/api/${endpoint.replaceFirst(RegExp('^/'), '')}';
    final base = Uri.parse('$server$path');
    return base.replace(
      queryParameters: {
        ...base.queryParameters,
        for (final e in query.entries)
          if (e.value != null) e.key: '${e.value}',
      },
    );
  }

  /// Ends every call (a new server or account replaces this client); calls waiting to be
  /// tried again then fail instead.
  void close() {
    _closed = true;
    _http.close(force: true);
  }

  var _closed = false;

  // ---- requests ----------------------------------------------------------------------------

  Future<Object?> get(String endpoint, {Map<String, Object?> query = const {}, bool auth = true}) =>
      send('GET', endpoint, query: query, auth: auth);

  Future<Object?> post(
    String endpoint, {
    Object? body,
    Map<String, Object?> query = const {},
    bool auth = true,
    Map<String, String> headers = const {},
    bool signInStep = false,
  }) => send(
    'POST',
    endpoint,
    query: query,
    body: body ?? const <String, Object?>{},
    auth: auth,
    headers: headers,
    signInStep: signInStep,
  );

  Future<Object?> put(String endpoint, {Object? body, Map<String, Object?> query = const {}}) =>
      send('PUT', endpoint, query: query, body: body ?? const <String, Object?>{});

  Future<Object?> delete(String endpoint, {Map<String, Object?> query = const {}}) =>
      send('DELETE', endpoint, query: query);

  /// One API call. [body]: JSON, or bytes ([Uint8List], sent as they are, with
  /// [onProgress] reporting how many went out).
  Future<Object?> send(
    String method,
    String endpoint, {
    Map<String, Object?> query = const {},
    Object? body,
    bool auth = true,
    void Function(int sent)? onProgress,
    Duration timeout = const Duration(seconds: 30),
    bool retried = false,
    int? attempts,
    Map<String, String> headers = const {},
    bool signInStep = false,
  }) async {
    if (DateTime.now().isBefore(_coolDownUntil)) {
      throw CloudException(
        'Too many requests. Please wait a moment and try again.',
        status: 429,
        retryAfter: _coolDownUntil.difference(DateTime.now()),
      );
    }
    final login = endpoint.toLowerCase().replaceFirst('/api/', '').startsWith('login/');
    // The extension may have renewed the tokens (this copy's refresh token is used up then).
    if (auth && shared != null && session != null) {
      final renewed = await shared!.changed(server);
      if (renewed != null && renewed.token.project.id == session!.token.project.id) session = renewed;
    }
    var token = session?.token;
    if (auth) {
      if (token == null) throw const CloudException('Please sign in to Easy MAM Cloud.', status: 401);
      if (token.accessExpires.isBefore(DateTime.now().toUtc().add(const Duration(seconds: 30)))) {
        await refresh();
        token = session?.token;
        if (token == null) throw const CloudException('Please sign in again.', status: 401);
      }
    }
    final uri = api(endpoint, {...query, if (auth) 'id_project': token!.project.id});
    final name = '$method ${uri.path.replaceFirst('/api/', '')}';
    // Reads (and calls that never reached the server) are tried again when the network or
    // the server fails for a moment; anything that may have changed something is not.
    final safe =
        body is! Uint8List &&
        body is! RawBody &&
        (method == 'GET' || _safePosts.contains(uri.path.replaceFirst('/api/', '')));
    // [attempts]: tries in all (diagnostics ask for one, so a failure shows as it is).
    final retries = attempts == null ? _retryDelays.length : (attempts - 1).clamp(0, _retryDelays.length);
    HttpClientResponse response;
    String text;
    for (var attempt = 0; ; attempt++) {
      var reached = false;
      try {
        (response, text) = await _once(
          method,
          uri,
          token,
          auth,
          login,
          body,
          onProgress,
          timeout,
          () => reached = true,
          headers,
        );
      } on CloudException catch (e) {
        if (attempt < retries && (!reached || safe) && !_closed) {
          await Future<void>.delayed(_retryDelays[attempt]);
          continue;
        }
        throw e.withRequest(name);
      }
      final status = response.statusCode;
      if (safe && attempt < retries && const {502, 503, 504}.contains(status)) {
        final after = int.tryParse(response.headers.value('retry-after') ?? '');
        await Future<void>.delayed(after != null && after <= 10 ? Duration(seconds: after) : _retryDelays[attempt]);
        if (!_closed) continue;
      }
      break;
    }
    if (login) _keepCookies(response);
    final status = response.statusCode;
    Object? data;
    try {
      data = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      data = text;
    }
    if (status >= 200 && status < 300) return data;
    // [signInStep]: an inactive license is a sign-in outcome, even when it comes with a 4xx.
    if (signInStep && status >= 400 && status < 500 && data is Map && data['status'] == 'license_inactive') return data;
    final error = _error(status, data, response.headers.value('retry-after')).withRequest(name);
    if (status == 429 && !error.code.endsWith('_quota_exceeded')) {
      _coolDownUntil = DateTime.now().add(
        error.retryAfter > Duration.zero ? error.retryAfter : const Duration(seconds: 1),
      );
    }
    if (status == 401 && auth && !retried) {
      await refresh(rejected: token!.accessToken);
      return send(
        method,
        endpoint,
        query: query,
        body: body,
        onProgress: onProgress,
        timeout: timeout,
        retried: true,
        headers: headers,
      );
    }
    if (status == 401 && auth) _end();
    throw error;
  }

  /// Waits before trying a failed call again.
  static const _retryDelays = [Duration(milliseconds: 400), Duration(milliseconds: 1200), Duration(seconds: 3)];

  /// POSTs that only read (or, like createBinIfNotExist, give the same answer twice).
  static const _safePosts = {
    'Asset/getAssetList',
    'Asset/getAssetList3',
    'Asset/getAsset',
    'Asset/search',
    'Asset/Download',
    'Bin/createBinIfNotExist',
  };

  /// One try: the response and its text. [reached] is called once the connection is open.
  Future<(HttpClientResponse, String)> _once(
    String method,
    Uri uri,
    CloudToken? token,
    bool auth,
    bool login,
    Object? body,
    void Function(int sent)? onProgress,
    Duration timeout,
    void Function() reached, [
    Map<String, String> headers = const {},
  ]) => io(() async {
    try {
      final request = await _http.openUrl(method, uri).timeout(timeout);
      reached();
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (auth) request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${token!.accessToken}');
      headers.forEach(request.headers.set);
      if (login && (session?.cookies.isNotEmpty ?? false)) {
        request.headers.set(
          HttpHeaders.cookieHeader,
          session!.cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
        );
      }
      if (body is RawBody) {
        request.headers.set(HttpHeaders.contentTypeHeader, body.contentType);
        request.contentLength = body.bytes.length;
        await _write(request, body.bytes, onProgress);
      } else if (body is Uint8List) {
        request.headers.contentType = ContentType('application', 'octet-stream');
        request.contentLength = body.length;
        await _write(request, body, onProgress);
      } else if (body != null) {
        final bytes = utf8.encode(jsonEncode(body));
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(body is Uint8List ? const Duration(minutes: 10) : timeout);
      return (response, await response.transform(utf8.decoder).join().timeout(timeout));
    } on TimeoutException {
      throw const CloudException('The server took too long to answer. Check your connection and try again.');
    } on IOException {
      throw const CloudException('Cannot reach Easy MAM Cloud. Check your connection and try again.');
    } on StateError {
      // Closed meanwhile (signed out, or another server chosen).
      throw const CloudException('The request was cancelled.', code: 'cancelled');
    }
  });

  Future<void> _write(HttpClientRequest request, Uint8List bytes, void Function(int)? onProgress) async {
    const chunk = 64 * 1024;
    for (var offset = 0; offset < bytes.length; offset += chunk) {
      final end = offset + chunk < bytes.length ? offset + chunk : bytes.length;
      request.add(Uint8List.sublistView(bytes, offset, end));
      await request.flush();
      onProgress?.call(end);
    }
  }

  void _keepCookies(HttpClientResponse response) {
    if (response.cookies.isEmpty) return;
    final current = session;
    final cookies = {...?current?.cookies, ...pendingCookies};
    for (final c in response.cookies) {
      if (c.value.isEmpty || (c.expires?.isBefore(DateTime.now()) ?? false) || c.maxAge == 0) {
        cookies.remove(c.name);
      } else {
        cookies[c.name] = c.value;
      }
    }
    if (current == null) {
      pendingCookies
        ..clear()
        ..addAll(cookies);
    } else {
      _setSession(current.copyWith(cookies: cookies));
    }
  }

  /// Cookies of a sign-in response, before there is a session to keep them in.
  final pendingCookies = <String, String>{};

  void _setSession(CloudSession? next) {
    session = next;
    onSession?.call(next);
  }

  /// Starts a session from a sign-in's token (with the cookies that came with it).
  void begin(CloudToken token, {StoreAuth? storeAuth, CloudProfile? profile}) {
    final cookies = {...?session?.cookies, ...pendingCookies};
    pendingCookies.clear();
    _setSession(CloudSession(token: token, storeAuth: storeAuth, profile: profile, cookies: cookies));
  }

  void _end() {
    if (session != null) _setSession(null);
  }

  /// Forgets the session here (sign-out, or a session the server no longer accepts).
  void forget() => _end();

  static CloudException _error(int status, Object? body, String? retryAfter) {
    final map = body is Map ? asJsonMap(body) : const <String, dynamic>{};
    final raw = map['detail'] ?? map['message'] ?? map['error'] ?? map['title'] ?? (body is String ? body : null);
    const messages = {
      400: 'The request was not accepted.',
      401: 'Please sign in again.',
      402: 'Your plan does not allow this. Review your plan or ask the project owner.',
      403: 'You do not have permission to do this.',
      404: 'This item is no longer available.',
      409: 'This changed meanwhile. Refresh and try again.',
      413: 'This file is too large for your plan.',
      429: 'Too many requests. Please wait a moment and try again.',
      503: 'Easy MAM Cloud is temporarily unavailable. Please try again soon.',
    };
    final readable = raw is String && raw.isNotEmpty && status < 500 && !RegExp(r'[<>]|stack trace').hasMatch(raw);
    final seconds = int.tryParse(retryAfter ?? '');
    return CloudException(
      readable
          ? (raw.length > 300 ? raw.substring(0, 300) : raw)
          : messages[status] ??
                (status >= 500
                    ? 'Easy MAM Cloud had a problem. Please try again.'
                    : 'The request failed (HTTP $status).'),
      status: status,
      code: map['code'] is String ? map['code'] as String : 'unknown_error',
      retryAfter: seconds == null ? Duration.zero : Duration(seconds: seconds),
      scope: map['scope'] is String ? map['scope'] as String : null,
    );
  }

  // ---- the session -------------------------------------------------------------------------

  /// A new token pair (`Login/RefreshLogin`): one refresh at a time. [rejected]: the access
  /// token the server just refused (then a newer one is used without asking again). Only a
  /// definite refusal ends the session; a network failure keeps it for the next try.
  Future<void> refresh({String? rejected}) {
    final store = shared;
    return _refreshing ??= () async {
      try {
        if (store == null) return await _renew(rejected);
        await store.locked(() async {
          // Renewed by the other process meanwhile: those tokens, not a second renewal.
          final stored = await store.read(server);
          final mine = session;
          if (stored != null &&
              mine != null &&
              stored.token.project.id == mine.token.project.id &&
              stored.token.accessToken != mine.token.accessToken) {
            session = stored;
            if (stored.token.accessToken != rejected &&
                stored.token.accessExpires.isAfter(DateTime.now().toUtc().add(const Duration(seconds: 60)))) {
              return;
            }
          }
          await _renew(rejected);
          // Written before the lock is let go, so the other process sees the new pair.
          await store.write(server, session);
        });
      } finally {
        _refreshing = null;
      }
    }();
  }

  /// One `Login/RefreshLogin` (callers hold [_refreshing], and the shared lock when there is one).
  Future<void> _renew(String? rejected) async {
    final current = session;
    if (current == null) throw const CloudException('Please sign in again.', status: 401);
    if (rejected != null && current.token.accessToken != rejected) return;
    if (current.token.refreshExpires.isBefore(DateTime.now().toUtc())) {
      _end();
      throw const CloudException('Your session has expired. Please sign in again.', status: 401);
    }
    final Object? data;
    try {
      data = await send(
        'POST',
        'Login/RefreshLogin',
        query: {'id_project': current.token.project.id},
        body: {'refreshToken': ?current.token.refreshToken},
        auth: false,
      );
    } on CloudException catch (e) {
      if (const {400, 401, 403}.contains(e.status)) _end();
      rethrow;
    }
    final body = asJsonMap(data);
    final next = body['token'] is Map && body['accessToken'] == null ? asJsonMap(body['token']) : body;
    if (next['accessToken'] is! String) {
      _end();
      throw const CloudException('Please sign in again.', status: 401);
    }
    final latest = session ?? current;
    final token = CloudToken.fromJson({
      ...latest.token.toJson(),
      ...next,
      // The pair rotates: a missing refresh token now lives only in the cookie.
      'refreshToken': next['refreshToken'],
      'refreshTokenExpiration': next['refreshTokenExpiration'] ?? latest.token.toJson()['refreshTokenExpiration'],
      'user': next['user'] ?? latest.token.user.toJson(),
      'project': next['project'] ?? latest.token.project.toJson(),
    });
    _setSession(latest.copyWith(token: token, storeAuth: StoreAuth.fromJson(body['storeAuth'])));
  }

  // ---- outside the API ---------------------------------------------------------------------

  /// PUTs [bytes] to a storage URL the server signed (no Easy MAM credentials go there);
  /// returns the part's ETag.
  Future<String> putToStorage(Uri url, Uint8List bytes, {void Function(int sent)? onProgress}) =>
      io(() => _putToStorage(url, bytes, onProgress));

  Future<String> _putToStorage(Uri url, Uint8List bytes, void Function(int sent)? onProgress) async {
    try {
      final request = await _http.putUrl(url).timeout(const Duration(seconds: 30));
      request.contentLength = bytes.length;
      await _write(request, bytes, onProgress);
      final response = await request.close().timeout(const Duration(minutes: 10));
      await response.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw CloudException('Storage refused this part (HTTP ${response.statusCode}).', status: response.statusCode);
      }
      final eTag = response.headers.value('etag');
      if (eTag == null || eTag.isEmpty) throw const CloudException('Storage did not confirm this part.');
      return eTag;
    } on TimeoutException {
      throw const CloudException('The upload timed out. It will continue from this part.', status: 408);
    } on IOException {
      throw const CloudException('The connection dropped. It will continue from this part.');
    }
  }

  /// Headers that let media players and image loaders read the server's media URLs.
  Map<String, String> mediaHeaders(String url) {
    final token = session?.token;
    if (token == null || !url.startsWith(server)) return const {};
    return {HttpHeaders.authorizationHeader: 'Bearer ${token.accessToken}'};
  }

  /// An address the server gave (often `/api/...`), made absolute.
  String absolute(String url) => url.startsWith('/') ? '$server$url' : url;

  /// Reads [url] into memory (with this session's token when it is the server's own): a
  /// picture to decode.
  Future<Uint8List> bytes(String url) => io(() => _bytes(url));

  Future<Uint8List> _bytes(String url) async {
    final uri = Uri.parse(absolute(url));
    try {
      final request = await _http.getUrl(uri).timeout(const Duration(seconds: 30));
      mediaHeaders(uri.toString()).forEach(request.headers.set);
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw CloudException('The download failed (HTTP ${response.statusCode}).', status: response.statusCode);
      }
      final out = BytesBuilder(copy: false);
      await response.forEach(out.add);
      return out.takeBytes();
    } on IOException {
      throw const CloudException('The download was interrupted. Check your connection and try again.');
    }
  }

  /// Downloads [url] to [target] (with this session's token when it is the server's own),
  /// reporting the bytes received and the total when known.
  Future<void> download(String url, File target, {void Function(int received, int? total)? onProgress}) =>
      io(() => _download(url, target, onProgress));

  Future<void> _download(String url, File target, void Function(int received, int? total)? onProgress) async {
    final uri = Uri.parse(absolute(url));
    final part = File('${target.path}.part');
    try {
      final request = await _http.getUrl(uri).timeout(const Duration(seconds: 30));
      mediaHeaders(uri.toString()).forEach(request.headers.set);
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw CloudException('The download failed (HTTP ${response.statusCode}).', status: response.statusCode);
      }
      final total = response.contentLength > 0 ? response.contentLength : null;
      var received = 0;
      final sink = part.openWrite();
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
      } finally {
        await sink.close();
      }
      await part.rename(target.path);
    } on IOException {
      if (part.existsSync()) part.deleteSync();
      throw const CloudException('The download was interrupted. Check your connection and try again.');
    }
  }
}
