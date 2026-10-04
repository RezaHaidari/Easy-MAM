import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../data/cloud/cloud_client.dart';
import '../../platform/platform_services.dart';

/// The browser part of signing in: the server's sign-in page opens in the system's secure
/// sheet and returns a one-time code to the app.
///
/// The code comes back by the app's own address, `easymam://auth/callback`, which the
/// sheet hands to the app. A server that does not allow that address yet (its allowed
/// frontend origins) is asked to return to a local address instead
/// (`http://localhost:<port>/auth/callback`, RFC 8252), which the app answers itself for
/// the moment of the sign-in; the sheet is then closed.
class CloudSignIn {
  CloudSignIn(this.client, this.platform, {this.loopbackPorts = const [5173, 4173, 8080, 3000]});

  final CloudClient client;
  final PlatformServices platform;

  /// Local ports tried when the app's own address is not allowed (the server must allow
  /// `http://localhost:<port>`).
  final List<int> loopbackPorts;

  static const scheme = 'easymam';
  static const appCallback = '$scheme://auth/callback';

  /// Where each server returns sign-ins to (found once per run).
  static final _callbacks = <String, String>{};

  /// Opens [endpoint] (Login, Register or ForceLogin) and waits for its code; null when the
  /// person closed the sheet.
  Future<String?> code(String endpoint, {String? invitationToken}) async {
    // A local port another app (a web server) is using is passed over.
    final busy = <String>{};
    late String callback;
    _Loopback? local;
    while (true) {
      callback = await _callbackFor(endpoint, skip: busy);
      if (callback == appCallback) break;
      local = await _Loopback.start(Uri.parse(callback));
      if (local != null) break;
      busy.add(callback);
      _callbacks.remove(client.server);
    }
    final url = client.api(endpoint, {'returnUrl': '/', 'callbackUrl': callback, 'invitationToken': ?invitationToken});
    try {
      final sheet = platform.authenticate(url, callbackScheme: scheme).then(_codeOf);
      final result = await Future.any([sheet, if (local != null) local.code]);
      return result;
    } finally {
      await platform.cancelAuthentication();
      await local?.close();
    }
  }

  static String? _codeOf(String? returned) {
    if (returned == null) return null;
    final uri = Uri.tryParse(returned);
    final error = uri?.queryParameters['error'];
    if (error != null) throw CloudException(uri?.queryParameters['error_description'] ?? 'Sign-in was not completed.');
    return uri?.queryParameters['code'];
  }

  /// The return address this server accepts: the app's own, else the first local one it
  /// allows (asked without following the redirect to the sign-in page).
  Future<String> _callbackFor(String endpoint, {Set<String> skip = const {}}) async {
    final known = _callbacks[client.server];
    if (known != null && !skip.contains(known)) return known;
    for (final candidate in [appCallback, for (final port in loopbackPorts) 'http://localhost:$port/auth/callback']) {
      if (skip.contains(candidate)) continue;
      if (await _accepted(endpoint, candidate)) return _callbacks[client.server] = candidate;
    }
    if (skip.isNotEmpty) {
      throw const CloudException('Signing in needs a free local port. Close other apps using it and try again.');
    }
    throw const CloudException(
      'This Easy MAM server does not accept sign-ins from the app yet. Ask your administrator to allow '
      '"$appCallback" as a frontend callback.',
    );
  }

  Future<bool> _accepted(String endpoint, String callback) => CloudClient.io(() => _ask(endpoint, callback));

  Future<bool> _ask(String endpoint, String callback) async {
    final http = CloudClient.newHttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await http.getUrl(client.api(endpoint, {'returnUrl': '/', 'callbackUrl': callback}));
      request.followRedirects = false;
      final response = await request.close().timeout(const Duration(seconds: 15));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode >= 300 && response.statusCode < 400) return true;
      if (response.statusCode == 400 && body.contains('invalid_frontend_callback')) return false;
      if (response.statusCode >= 500) throw const CloudException('Easy MAM Cloud is not available right now.');
      return response.statusCode < 300;
    } on IOException {
      throw const CloudException('Cannot reach Easy MAM Cloud. Check your connection and the server address.');
    } on TimeoutException {
      throw const CloudException('Easy MAM Cloud did not answer. Check your connection and try again.');
    } finally {
      http.close(force: true);
    }
  }
}

/// Answers `http://localhost:<port>/auth/callback` for one sign-in (IPv4 and IPv6 loopback).
class _Loopback {
  _Loopback(this._servers);

  final List<HttpServer> _servers;
  final _code = Completer<String?>();

  Future<String?> get code => _code.future;

  static Future<_Loopback?> start(Uri callback) async {
    final servers = <HttpServer>[];
    for (final address in [InternetAddress.loopbackIPv4, InternetAddress.loopbackIPv6]) {
      try {
        servers.add(await HttpServer.bind(address, callback.port));
      } on SocketException {
        // that family is unavailable or the port taken there
      }
    }
    if (servers.isEmpty) return null;
    final loopback = _Loopback(servers);
    for (final s in servers) {
      s.listen(loopback._serve);
    }
    return loopback;
  }

  Future<void> _serve(HttpRequest request) async {
    final query = request.uri.queryParameters;
    final ok = request.uri.path == '/auth/callback' && query['code'] != null;
    request.response
      ..statusCode = request.uri.path == '/auth/callback' ? 200 : 404
      ..headers.contentType = ContentType.html
      ..headers.set('Cache-Control', 'no-store')
      ..write(_page(ok ? 'You are signed in' : 'Sign-in was not completed', 'You can return to Easy MAM AI.'));
    await request.response.close();
    if (request.uri.path != '/auth/callback' || _code.isCompleted) return;
    if (ok) {
      _code.complete(query['code']);
    } else {
      _code.completeError(CloudException(query['error_description'] ?? 'Sign-in was not completed.'));
    }
  }

  static String _page(String title, String text) =>
      '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
      '<title>Easy MAM AI</title><body style="font:16px -apple-system,system-ui,sans-serif;display:grid;'
      'place-items:center;min-height:90vh;margin:0;background:#0f1115;color:#e8eaed"><div style="text-align:center">'
      '<h2 style="margin:0 0 8px">$title</h2><p style="opacity:.7;margin:0">$text</p></div>';

  Future<void> close() async {
    if (!_code.isCompleted) _code.complete(null);
    for (final s in _servers) {
      await s.close(force: true);
    }
  }
}
