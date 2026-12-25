import 'dart:convert';
import 'dart:js_interop';

import 'package:http/http.dart' as http;

import 'google_auth.dart';

@JS('redlineRequestGoogleToken')
external JSPromise<JSString> _requestGoogleToken(
  JSString clientId,
  JSString scopes,
  JSString prompt,
);

@JS('redlineRevokeGoogleToken')
external void _revokeGoogleToken(JSString token);

GoogleAuthClient createPlatformGoogleAuth() => _WebGoogleAuth();

/// Browser Gmail login via Google Identity Services (GIS) popup token flow.
class _WebGoogleAuth implements GoogleAuthClient {
  @override
  Future<GoogleAuthResult> signIn({
    required String clientId,
    String clientSecret = '',
    bool silent = false,
  }) async {
    final cid = clientId.trim();
    if (cid.isEmpty) {
      throw const GoogleAuthException('SET GOOGLE WEB CLIENT ID FIRST');
    }
    try {
      final raw = await _requestGoogleToken(
        cid.toJS,
        kGoogleSyncScopes.toJS,
        (silent ? 'none' : 'select_account').toJS,
      ).toDart;
      final map = jsonDecode(raw.toDart) as Map<String, dynamic>;
      final token = map['access_token'] as String?;
      if (token == null || token.isEmpty) {
        throw const GoogleAuthException('NO ACCESS TOKEN RETURNED');
      }
      final expiresIn = (map['expires_in'] as num?)?.toInt() ?? 3500;
      final profile = await _fetchProfile(token);
      return GoogleAuthResult(
        accessToken: token,
        expiresAtUtcMs:
            DateTime.now().toUtc().millisecondsSinceEpoch +
            (expiresIn - 60) * 1000,
        email: profile.email,
        displayName: profile.name,
      );
    } catch (e) {
      if (e is GoogleAuthException) rethrow;
      throw GoogleAuthException(e.toString());
    }
  }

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
  }) async => null;

  @override
  Future<void> revoke(String accessToken) async {
    if (accessToken.isEmpty) return;
    try {
      _revokeGoogleToken(accessToken.toJS);
    } catch (_) {}
  }
}
