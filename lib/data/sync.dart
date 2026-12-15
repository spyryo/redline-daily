/// Sync seam (spec 9): offline-first by default ([SyncState.localOnly]),
/// with optional Gmail OAuth + Google Drive `appDataFolder` sync across
/// Windows desktop, Android phone, and Web.
library;

enum SyncState { localOnly, idle, syncing, error }

/// Live sync snapshot rendered by the rail, header, and Settings -> SYNC.
class SyncStatus {
  const SyncStatus({
    this.state = SyncState.localOnly,
    this.email,
    this.displayName,
    this.lastSyncUtc,
    this.error,
    this.autoSync = true,
    this.clientId = '',
    this.clientSecret = '',
    this.remoteBytes,
  });

  final SyncState state;
  final String? email;
  final String? displayName;
  final int? lastSyncUtc;
  final String? error;
  final bool autoSync;
  final String clientId;
  final String clientSecret;
  final int? remoteBytes;

  bool get signedIn => email != null && email!.isNotEmpty;
  bool get hasClientId => clientId.trim().isNotEmpty;

  SyncStatus copyWith({
    SyncState? state,
    String? email,
    bool clearEmail = false,
    String? displayName,
    bool clearDisplayName = false,
    int? lastSyncUtc,
    String? error,
    bool clearError = false,
    bool? autoSync,
    String? clientId,
    String? clientSecret,
    int? remoteBytes,
  }) => SyncStatus(
    state: state ?? this.state,
    email: clearEmail ? null : (email ?? this.email),
    displayName: clearDisplayName ? null : (displayName ?? this.displayName),
    lastSyncUtc: lastSyncUtc ?? this.lastSyncUtc,
    error: clearError ? null : (error ?? this.error),
    autoSync: autoSync ?? this.autoSync,
    clientId: clientId ?? this.clientId,
    clientSecret: clientSecret ?? this.clientSecret,
    remoteBytes: remoteBytes ?? this.remoteBytes,
  );
}

abstract interface class SyncService {
  SyncState get state;
  SyncStatus get status;
  Stream<SyncState> watchState();
  Stream<SyncStatus> watchStatus();

  /// Signs into Gmail via Google OAuth 2.0 and runs an initial sync.
  Future<void> signInWithGoogle();

  /// Signs out and returns to compact offline-only mode.
  Future<void> signOut();

  /// Pushes local changes and pulls remote ones (LWW + tombstones).
  Future<void> syncNow();

  /// Toggles automatic background sync while signed in.
  Future<void> setAutoSync(bool enabled);

  /// Updates the Google Cloud OAuth Client ID (and optional Desktop secret).
  Future<void> configureClient({
    required String clientId,
    String clientSecret = '',
  });
}

class NoopSyncService implements SyncService {
  const NoopSyncService();

  @override
  SyncState get state => SyncState.localOnly;

  @override
  SyncStatus get status => const SyncStatus();

  @override
  Stream<SyncState> watchState() => Stream.value(SyncState.localOnly);

  @override
  Stream<SyncStatus> watchStatus() => Stream.value(const SyncStatus());

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<void> syncNow() async {}

  @override
  Future<void> setAutoSync(bool enabled) async {}

  @override
  Future<void> configureClient({
    required String clientId,
    String clientSecret = '',
  }) async {}
}

/// The version of a record that matters for conflict resolution.
class RecordVersion {
  const RecordVersion({required this.updatedAt, this.deletedAt});
  final int updatedAt;
  final int? deletedAt;
}

/// Conflict policy (spec 9): last write wins per record by `updatedAt`, and
/// a tombstone wins over any update that is not newer than the deletion.
/// Returns true when [incoming] should replace [local].
bool incomingWins(RecordVersion? local, RecordVersion incoming) {
  if (local == null) return true;
  final inDel = incoming.deletedAt;
  final locDel = local.deletedAt;
  if (inDel != null && locDel == null) return inDel >= local.updatedAt;
  if (locDel != null && inDel == null) return incoming.updatedAt > locDel;
  return incoming.updatedAt > local.updatedAt;
}
