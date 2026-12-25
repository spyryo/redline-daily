import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'google_auth.dart';

const _browserChannel = MethodChannel('com.redline.redline_daily/browser');

GoogleAuthClient createPlatformGoogleAuth() => _NativeGoogleAuth();

/// RFC 8252 OAuth 2.0 loopback redirect + PKCE (S256) for Windows, Android,
/// macOS and Linux. Uses zero backend servers.
class _NativeGoogleAuth implements GoogleAuthClient {
  static String _randomUrlSafe(int length) {
    final rng = Random.secure();
    final bytes = List<int>.generate(length, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String _pkceChallenge(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  Future<void> _openBrowser(String url) async {
    if (Platform.isAndroid) {
      await _browserChannel.invokeMethod<bool>('openUrl', {'url': url});
      return;
    }
    if (Platform.isWindows) {
      final safe = url.replaceAll("'", "''");
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        "Start-Process '$safe'",
      ]);
      if (res.exitCode != 0) {
        throw GoogleAuthException('COULD NOT OPEN BROWSER: ${res.stderr}');
      }
      return;
    }
    if (Platform.isMacOS) {
      await Process.run('open', [url]);
      return;
    }
    if (Platform.isLinux) {
      await Process.run('xdg-open', [url]);
      return;
    }
    throw const GoogleAuthException('UNSUPPORTED PLATFORM FOR OAUTH');
  }

  @override
  Future<GoogleAuthResult> signIn({
    required String clientId,
    String clientSecret = '',
    bool silent = false,
  }) async {
    final cid = clientId.trim();
    if (cid.isEmpty) {
      throw const GoogleAuthException('SET GOOGLE OAUTH CLIENT ID FIRST');
    }
    if (silent) {
      throw const GoogleAuthException('NO ACTIVE TOKEN');
    }

    final verifier = _randomUrlSafe(48);
    final challenge = _pkceChallenge(verifier);
    final state = _randomUrlSafe(24);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}/callback';

    try {
      final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': cid,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': kGoogleSyncScopes,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'access_type': 'offline',
        'prompt': 'consent select_account',
      });

      await _openBrowser(authUri.toString());

      final code = await _awaitCallbackCode(server, state);

      final body = <String, String>{
        'code': code,
        'client_id': cid,
        'redirect_uri': redirectUri,
        'grant_type': 'authorization_code',
        'code_verifier': verifier,
      };
      if (clientSecret.trim().isNotEmpty) {
        body['client_secret'] = clientSecret.trim();
      }

      final tokenResp = await http
          .post(
            Uri.https('oauth2.googleapis.com', '/token'),
            headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
            body: body,
          )
          .timeout(const Duration(seconds: 20));

      if (tokenResp.statusCode != 200) {
        String detail = 'HTTP ${tokenResp.statusCode}';
        try {
          final errMap = jsonDecode(tokenResp.body) as Map<String, dynamic>;
          final desc =
              (errMap['error_description'] ?? errMap['error']) as String?;
          if (desc != null && desc.trim().isNotEmpty) {
            detail = desc.trim().toUpperCase();
          }
        } catch (_) {}
        throw GoogleAuthException('SIGN-IN FAILED: $detail');
      }
      final tokenMap = jsonDecode(tokenResp.body) as Map<String, dynamic>;
      final accessToken = tokenMap['access_token'] as String?;
      if (accessToken == null || accessToken.isEmpty) {
        throw const GoogleAuthException('MISSING ACCESS TOKEN');
      }
      final expiresIn = (tokenMap['expires_in'] as num?)?.toInt() ?? 3500;
      final refreshToken = tokenMap['refresh_token'] as String?;

      final profile = await _fetchProfile(accessToken);
      return GoogleAuthResult(
        accessToken: accessToken,
        expiresAtUtcMs:
            DateTime.now().toUtc().millisecondsSinceEpoch +
            (expiresIn - 60) * 1000,
        email: profile.email,
        displayName: profile.name,
        refreshToken: refreshToken,
      );
    } finally {
      await server.close(force: true);
    }
  }

  Future<String> _awaitCallbackCode(HttpServer server, String state) async {
    final completer = Completer<String>();
    final sub = server.listen((req) async {
      final params = req.uri.queryParameters;
      final err = params['error'];
      final gotState = params['state'];
      final code = params['code'];

      req.response.headers.contentType = ContentType.html;
      if (err != null) {
        req.response.write(_htmlPage('SIGN-IN CANCELLED', err));
        await req.response.close();
        if (!completer.isCompleted) {
          completer.completeError(GoogleAuthException('GOOGLE ERROR: $err'));
        }
        return;
      }
      if (code == null || gotState != state) {
        req.response.write(_htmlPage('INVALID RESPONSE', 'TRY AGAIN IN APP.'));
        await req.response.close();
        if (!completer.isCompleted) {
          completer.completeError(
            const GoogleAuthException('OAUTH STATE MISMATCH'),
          );
        }
        return;
      }

      req.response.write(
        _htmlPage('GMAIL CONNECTED', 'RETURN TO REDLINE DAILY. YOU CAN CLOSE THIS TAB.'),
      );
      await req.response.close();
      if (!completer.isCompleted) completer.complete(code);
    });

    try {
      return await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => throw const GoogleAuthException('SIGN-IN TIMED OUT'),
      );
    } finally {
      await sub.cancel();
    }
  }

  static String _htmlPage(String title, String body) =>
      '<!doctype html><html><body style="background:#0D1117;color:#E6EDF3;'
      'font-family:monospace;display:flex;align-items:center;justify-content:center;'
      'height:100vh;margin:0"><div style="border:2px solid #58A6FF;padding:28px;'
      'border-radius:10px;max-width:440px;text-align:center">'
      '<h2 style="color:#4ADE80;margin-top:0">REDLINE DAILY // $title</h2>'
      '<p>$body</p></div></body></html>';

  Future<({String email, String? name})> _fetchProfile(String token) async {
    final resp = await http
        .get(
          Uri.https('www.googleapis.com', '/oauth2/v3/userinfo'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) {
      throw GoogleAuthException('PROFILE FETCH FAILED (${resp.statusCode})');
    }
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    final email = map['email'] as String?;
    if (email == null || email.isEmpty) {
      throw const GoogleAuthException('GMAIL ADDRESS NOT RETURNED');
    }
    return (email: email, name: map['name'] as String?);
  }

  @override
  Future<({String accessToken, int expiresAtUtcMs})?> refresh({
    required String clientId,
    required String clientSecret,
    required String refreshToken,
  }) async {
    if (clientId.trim().isEmpty || refreshToken.trim().isEmpty) return null;
    final body = <String, String>{
      'client_id': clientId.trim(),
      'refresh_token': refreshToken.trim(),
      'grant_type': 'refresh_token',
    };
    if (clientSecret.trim().isNotEmpty) {
      body['client_secret'] = clientSecret.trim();
    }
    final resp = await http
        .post(
          Uri.https('oauth2.googleapis.com', '/token'),
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: body,
        )
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) return null;
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    final token = map['access_token'] as String?;
    if (token == null || token.isEmpty) return null;
    final expiresIn = (map['expires_in'] as num?)?.toInt() ?? 3500;
    return (
      accessToken: token,
      expiresAtUtcMs:
          DateTime.now().toUtc().millisecondsSinceEpoch +
          (expiresIn - 60) * 1000,
    );
  }

  @override
  Future<void> revoke(String accessToken) async {
    if (accessToken.isEmpty) return;
    try {
      await http
          .post(
            Uri.https('oauth2.googleapis.com', '/revoke', {
              'token': accessToken,
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Best-effort revocation.
    }
  }
}
