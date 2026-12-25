import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../domain/dates.dart';
import 'backup.dart';
import 'google_auth.dart';
import 'repositories.dart';
import 'storage_optimizer.dart';
import 'sync.dart';

/// Device-local keys for Gmail sync (never exported in backups).
const _kSyncEmail = 'local.sync.email';
const _kSyncName = 'local.sync.name';
const _kSyncRefresh = 'local.sync.refresh_token';
const _kSyncLastUtc = 'local.sync.last_utc';
const _kSyncAuto = 'local.sync.auto';
const _kSyncClientId = 'local.sync.client_id';
const _kSyncClientSecret = 'local.sync.client_secret';
const _kSyncRemoteFileId = 'local.sync.drive_file_id';

const kDriveSyncFileName = 'redline_daily_sync.json';

/// Cross-device sync using the user's private Google Drive `appDataFolder`.
///
/// Offline-first: until the user signs in with Gmail, [state] stays
/// [SyncState.localOnly] and zero network requests are made.
class GoogleDriveSyncService implements SyncService {
  GoogleDriveSyncService({
    required this.backup,
    required this.settings,
    required this.optimizer,
    required this.clock,
    GoogleAuthClient? auth,
    http.Client? httpClient,
  }) : _auth = auth ?? createGoogleAuthClient(),
       _http = httpClient ?? http.Client();

  final BackupService backup;
  final SettingsRepository settings;
  final StorageOptimizer optimizer;
  final Clock clock;
  final GoogleAuthClient _auth;
  final http.Client _http;

  final _statusCtrl = StreamController<SyncStatus>.broadcast();
  SyncStatus _status = const SyncStatus();
  String? _accessToken;
  int _expiresAtUtcMs = 0;
  String? _refreshToken;
  String? _remoteFileId;
  Timer? _periodic;
  bool _busy = false;

  @override
  SyncState get state => _status.state;

  @override
  SyncStatus get status => _status;

  @override
  Stream<SyncState> watchState() async* {
    yield _status.state;
    yield* _statusCtrl.stream.map((s) => s.state).distinct();
  }

  @override
  Stream<SyncStatus> watchStatus() async* {
    yield _status;
    yield* _statusCtrl.stream;
  }

  void _emit(SyncStatus next) {
    _status = next;
    if (!_statusCtrl.isClosed) _statusCtrl.add(next);
  }

  /// Restores saved Gmail session & starts periodic background maintenance.
  Future<void> init() async {
    final email = await settings.get(_kSyncEmail);
    final name = await settings.get(_kSyncName);
    final last = int.tryParse(await settings.get(_kSyncLastUtc) ?? '');
    final auto = (await settings.get(_kSyncAuto)) != 'false';
    final savedClientId = await settings.get(_kSyncClientId);
    final savedSecret = await settings.get(_kSyncClientSecret);
    _refreshToken = await settings.get(_kSyncRefresh);
    _remoteFileId = await settings.get(_kSyncRemoteFileId);

    final clientId = (savedClientId != null && savedClientId.trim().isNotEmpty)
        ? savedClientId.trim()
        : defaultGoogleClientIdForPlatform();
    final clientSecret = (savedSecret != null && savedSecret.trim().isNotEmpty)
        ? savedSecret.trim()
        : defaultGoogleClientSecretForPlatform();

    final signedIn = email != null && email.isNotEmpty;
    _emit(
      SyncStatus(
        state: signedIn ? SyncState.idle : SyncState.localOnly,
        email: signedIn ? email : null,
        displayName: signedIn ? name : null,
        lastSyncUtc: last,
        autoSync: auto,
        clientId: clientId,
        clientSecret: clientSecret,
      ),
    );

    // Compact offline storage quietly once a week.
    optimizer.autoMaintainIfDue(offlineOnly: !signedIn).ignore();

    if (signedIn && auto) {
      _startAutoTimer();
      // Quietly try syncing on launch if we have a native refresh token.
      if (_refreshToken != null && _refreshToken!.isNotEmpty) {
        syncNow().ignore();
      }
    }
  }

  void _startAutoTimer() {
    _periodic?.cancel();
    if (!_status.signedIn || !_status.autoSync) return;
    _periodic = Timer.periodic(const Duration(minutes: 5), (_) {
      if (_status.signedIn && _status.autoSync && !_busy) {
        syncNow().ignore();
      }
    });
  }

  void dispose() {
    _periodic?.cancel();
    _statusCtrl.close();
    _http.close();
  }

  @override
  Future<void> configureClient({
    required String clientId,
    String clientSecret = '',
  }) async {
    final cid = clientId.trim();
    final sec = clientSecret.trim();
    await settings.set(_kSyncClientId, cid);
    await settings.set(_kSyncClientSecret, sec);
    _emit(
      _status.copyWith(clientId: cid, clientSecret: sec, clearError: true),
    );
  }

  @override
  Future<void> setAutoSync(bool enabled) async {
    await settings.set(_kSyncAuto, '$enabled');
    _emit(_status.copyWith(autoSync: enabled));
    if (enabled) {
      _startAutoTimer();
    } else {
      _periodic?.cancel();
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    if (_busy) return;
    if (!_status.hasClientId) {
      _emit(
        _status.copyWith(
          state: SyncState.error,
          error: 'SET GOOGLE OAUTH CLIENT ID IN CONFIG -> SYNC',
        ),
      );
      return;
    }
    _busy = true;
    _emit(_status.copyWith(state: SyncState.syncing, clearError: true));
    try {
      final res = await _auth.signIn(
        clientId: _status.clientId,
        clientSecret: _status.clientSecret,
      );
      _accessToken = res.accessToken;
      _expiresAtUtcMs = res.expiresAtUtcMs;
      if (res.refreshToken != null && res.refreshToken!.isNotEmpty) {
        _refreshToken = res.refreshToken;
        await settings.set(_kSyncRefresh, res.refreshToken!);
      }
      await settings.set(_kSyncEmail, res.email);
      if (res.displayName != null) {
        await settings.set(_kSyncName, res.displayName!);
      }
      _emit(
        _status.copyWith(
          state: SyncState.idle,
          email: res.email,
          displayName: res.displayName,
          clearError: true,
        ),
      );
      _busy = false;
      _startAutoTimer();
      await syncNow();
    } catch (e) {
      _busy = false;
      _emit(
        _status.copyWith(
          state: _status.signedIn ? SyncState.error : SyncState.localOnly,
          error: e.toString(),
        ),
      );
    }
  }

  @override
  Future<void> signOut() async {
    _periodic?.cancel();
    final token = _accessToken;
    _accessToken = null;
    _expiresAtUtcMs = 0;
    _refreshToken = null;
    _remoteFileId = null;
    if (token != null) _auth.revoke(token).ignore();
    await settings.set(_kSyncEmail, '');
    await settings.set(_kSyncName, '');
    await settings.set(_kSyncRefresh, '');
    await settings.set(_kSyncRemoteFileId, '');
    _emit(
      _status.copyWith(
        state: SyncState.localOnly,
        clearEmail: true,
        clearDisplayName: true,
        clearError: true,
      ),
    );
    // Returning to offline-only: compact away sync tombstones cleanly.
    optimizer.compact(offlineOnly: true).ignore();
  }

  Future<String> _validAccessToken() async {
    final now = clock.nowUtcMs();
    if (_accessToken != null && now < _expiresAtUtcMs) {
      return _accessToken!;
    }
    if (_refreshToken != null && _refreshToken!.isNotEmpty) {
      final refreshed = await _auth.refresh(
        clientId: _status.clientId,
        clientSecret: _status.clientSecret,
        refreshToken: _refreshToken!,
      );
      if (refreshed != null) {
        _accessToken = refreshed.accessToken;
        _expiresAtUtcMs = refreshed.expiresAtUtcMs;
        return _accessToken!;
      }
    }
    if (kIsWeb) {
      // On web, request a fresh short-lived token via Google Identity Services.
      final res = await _auth.signIn(
        clientId: _status.clientId,
        silent: false,
      );
      _accessToken = res.accessToken;
      _expiresAtUtcMs = res.expiresAtUtcMs;
      return _accessToken!;
    }
    throw const GoogleAuthException('SESSION EXPIRED — SIGN IN AGAIN');
  }

  @override
  Future<void> syncNow() async {
    if (!_status.signedIn || _busy) return;
    _busy = true;
    _emit(_status.copyWith(state: SyncState.syncing, clearError: true));
    try {
      final token = await _validAccessToken();

      // 1) Find existing Drive appDataFolder sync file.
      final fileId = await _findRemoteFileId(token);

      // 2) Pull & merge remote state using LWW + tombstones.
      if (fileId != null) {
        final remoteJson = await _downloadFile(token, fileId);
        if (remoteJson != null && remoteJson.trim().isNotEmpty) {
          await backup.importJson(remoteJson);
        }
      }

      // 3) Export compact merged state and upload back to Drive.
      final mergedJson = await backup.exportCompactJson();
      final mergedBytes = utf8.encode(mergedJson);
      final savedId = fileId == null
          ? await _createFile(token, mergedBytes)
          : await _updateFile(token, fileId, mergedBytes);
      if (savedId != _remoteFileId) {
        _remoteFileId = savedId;
        await settings.set(_kSyncRemoteFileId, savedId);
      }

      final now = clock.nowUtcMs();
      await settings.set(_kSyncLastUtc, '$now');
      _emit(
        _status.copyWith(
          state: SyncState.idle,
          lastSyncUtc: now,
          remoteBytes: mergedBytes.length,
          clearError: true,
        ),
      );
      optimizer.autoMaintainIfDue(offlineOnly: false).ignore();
    } catch (e) {
      debugPrint('[sync] failed: $e');
      _emit(
        _status.copyWith(state: SyncState.error, error: e.toString()),
      );
    } finally {
      _busy = false;
    }
  }

  Future<String?> _findRemoteFileId(String token) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'spaces': 'appDataFolder',
      'q': "name='$kDriveSyncFileName' and trashed=false",
      'fields': 'files(id,modifiedTime,size)',
      'pageSize': '1',
    });
    final resp = await _http
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw GoogleAuthException('DRIVE LIST FAILED (${resp.statusCode})');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final files = data['files'] as List<dynamic>? ?? const [];
    if (files.isEmpty) return null;
    return (files.first as Map<String, dynamic>)['id'] as String?;
  }

  Future<String?> _downloadFile(String token, String fileId) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$fileId', {
      'alt': 'media',
    });
    final resp = await _http
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 25));
    if (resp.statusCode == 404) return null;
    if (resp.statusCode != 200) {
      throw GoogleAuthException('DRIVE DOWNLOAD FAILED (${resp.statusCode})');
    }
    return utf8.decode(resp.bodyBytes);
  }

  Future<String> _createFile(String token, List<int> payload) async {
    const boundary = 'redline_daily_sync_boundary';
    final meta = jsonEncode({
      'name': kDriveSyncFileName,
      'parents': ['appDataFolder'],
    });
    final bodyBytes = <int>[
      ...utf8.encode(
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$meta\r\n'
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n',
      ),
      ...payload,
      ...utf8.encode('\r\n--$boundary--\r\n'),
    ];
    final uri = Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
      'uploadType': 'multipart',
      'fields': 'id',
    });
    final resp = await _http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'multipart/related; boundary=$boundary',
          },
          body: bodyBytes,
        )
        .timeout(const Duration(seconds: 25));
    if (resp.statusCode != 200 && resp.statusCode != 201) {
      throw GoogleAuthException('DRIVE UPLOAD FAILED (${resp.statusCode})');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    return data['id'] as String;
  }

  Future<String> _updateFile(
    String token,
    String fileId,
    List<int> payload,
  ) async {
    final uri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files/$fileId',
      {'uploadType': 'media', 'fields': 'id'},
    );
    final resp = await _http
        .patch(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: payload,
        )
        .timeout(const Duration(seconds: 25));
    if (resp.statusCode != 200) {
      throw GoogleAuthException('DRIVE UPDATE FAILED (${resp.statusCode})');
    }
    return fileId;
  }
}
