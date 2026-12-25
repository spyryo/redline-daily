import 'package:flutter/foundation.dart';

import 'google_auth_native.dart'
    if (dart.library.js_interop) 'google_auth_web.dart'
    as impl;

/// Optional compile-time OAuth Client IDs (pass via `--dart-define=...` or
/// GitHub Actions secrets; users can also paste them in CONFIG -> SYNC).
const kDefaultWebGoogleClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
);
const kDefaultDesktopGoogleClientId = String.fromEnvironment(
  'GOOGLE_DESKTOP_CLIENT_ID',
);
const kDefaultDesktopGoogleClientSecret = String.fromEnvironment(
  'GOOGLE_DESKTOP_CLIENT_SECRET',
);

/// Minimal scopes: Gmail address + private hidden app-data folder in Drive.
const kGoogleSyncScopes =
    'openid email profile https://www.googleapis.com/auth/drive.appdata';

String defaultGoogleClientIdForPlatform() =>
    kIsWeb ? kDefaultWebGoogleClientId : kDefaultDesktopGoogleClientId;

String defaultGoogleClientSecretForPlatform() =>
    kIsWeb ? '' : kDefaultDesktopGoogleClientSecret;

class GoogleAuthResult {
  const GoogleAuthResult({
    required this.accessToken,
    required this.expiresAtUtcMs,
    required this.email,
    this.displayName,
    this.refreshToken,
  });

  final String accessToken;
  final int expiresAtUtcMs;
  final String email;
  final String? displayName;
  final String? refreshToken;
}

class GoogleAuthException implements Exception {
  const GoogleAuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class GoogleAuthClient {
  /// Interactive Gmail sign-in returning an access token + Gmail profile.
  Future<GoogleAuthResult> signIn({
    required String clientId,
    String clientSecret = '',
    bool silent = false,
  });

  /// Refreshes an expired access token using a saved native refresh token.
  Future<({String accessToken, int expiresAtUtcMs})?> refresh({
    required String clientId,
    required String clientSecret,
    required String refreshToken,
  });

  /// Best-effort token revocation on sign-out.
  Future<void> revoke(String accessToken);
}

GoogleAuthClient createGoogleAuthClient() => impl.createPlatformGoogleAuth();
