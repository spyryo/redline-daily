import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings.dart';
import '../../data/backup.dart';
import '../../data/providers.dart';
import '../../data/storage_optimizer.dart';
import '../../data/sync.dart';
import '../../l10n/strings.dart';
import '../../platform/native_bridge.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_controls.dart';
import '../../widgets/hud_dialog.dart';
import '../../widgets/hud_panel.dart';
import 'plans_panel.dart';

const _jsonGroup = XTypeGroup(
  label: S.jsonFiles,
  extensions: ['json'],
  mimeTypes: ['application/json'],
  uniformTypeIdentifiers: ['public.json'],
);

/// DATA category: JSON export/import and offline storage optimization.
class DataPanel extends ConsumerStatefulWidget {
  const DataPanel({super.key, this.staggerIndex = 0});
  final int staggerIndex;

  @override
  ConsumerState<DataPanel> createState() => _DataPanelState();
}

class _DataPanelState extends ConsumerState<DataPanel> {
  StorageStats? _stats;
  bool _compacting = false;

  @override
  void initState() {
    super.initState();
    _refreshStats();
  }

  Future<void> _refreshStats() async {
    try {
      final s = await ref.read(storageOptimizerProvider).inspect();
      if (mounted) setState(() => _stats = s);
    } catch (_) {}
  }

  Future<void> _export(BuildContext context) async {
    final backup = ref.read(backupServiceProvider);
    final clock = ref.read(clockProvider);
    try {
      final json = await backup.exportJson();
      final name = 'redline_daily_${clock.today().key}.json';
      final bytes = Uint8List.fromList(utf8.encode(json));
      final saved = await NativeBridge.saveDocument(
        bytes,
        name: name,
        mime: 'application/json',
        type: _jsonGroup,
      );
      if (!saved) return; // cancelled
      if (context.mounted) showHudToast(context, S.exportDone);
    } catch (_) {
      if (context.mounted) showHudToast(context, S.exportFailed, error: true);
    }
  }

  Future<void> _import(BuildContext context) async {
    final backup = ref.read(backupServiceProvider);
    try {
      final file = await openFile(acceptedTypeGroups: const [_jsonGroup]);
      if (file == null) return;
      final r = await backup.importJson(
        await file.readAsString(),
        byUser: true,
      );
      await _refreshStats();
      if (context.mounted) {
        showHudToast(context, S.importDone(r.inserted, r.updated, r.skipped));
        if (r.inserted + r.updated > 0) await offerPlanEnd(context, ref);
      }
    } on BackupFormatException catch (e) {
      if (context.mounted) {
        showHudToast(context, '${S.importFailed}: ${e.message}', error: true);
      }
    } catch (_) {
      if (context.mounted) showHudToast(context, S.importFailed, error: true);
    }
  }

  Future<void> _compact(BuildContext context) async {
    if (_compacting) return;
    setState(() => _compacting = true);
    try {
      final offlineOnly = !ref.read(syncServiceProvider).status.signedIn;
      final res = await ref
          .read(storageOptimizerProvider)
          .compact(offlineOnly: offlineOnly);
      await _refreshStats();
      if (context.mounted) {
        showHudToast(
          context,
          S.storageCompactDone(
            res.tombstonesRemoved + res.oldSnapshotsRemoved,
            formatBytes(res.bytesFreed),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _compacting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    final c = HudColors.of(context);
    final st = _stats;
    return HudPanel(
      title: S.data,
      staggerIndex: widget.staggerIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HudText(S.dataHint, style: t.caption),
          if (st != null) ...[
            const SizedBox(height: Sp.s2),
            HudText(
              S.storageSummary(
                st.formattedSize,
                st.activeRecords,
                st.tombstoneRecords,
              ),
              style: t.label,
              color: c.info,
            ),
          ],
          const SizedBox(height: Sp.s3),
          Wrap(
            spacing: Sp.s3,
            runSpacing: Sp.s3,
            children: [
              HudButton.secondary(
                label: S.exportData,
                onPressed: () => _export(context),
              ),
              HudButton.secondary(
                label: S.importData,
                onPressed: () => _import(context),
              ),
              HudButton.secondary(
                label: S.optimizeStorage,
                onPressed: _compacting ? null : () => _compact(context),
              ),
            ],
          ),
          const PlansSection(),
        ],
      ),
    );
  }
}

/// SYNC category: Gmail OAuth 2.0 login + Google Drive AppData sync across
/// Desktop, Android, and Web, or compact offline-only storage when signed out.
class SyncPanel extends ConsumerStatefulWidget {
  const SyncPanel({super.key, this.staggerIndex = 0});
  final int staggerIndex;

  @override
  ConsumerState<SyncPanel> createState() => _SyncPanelState();
}

class _SyncPanelState extends ConsumerState<SyncPanel> {
  final _clientId = TextEditingController();
  final _clientSecret = TextEditingController();
  bool _showSetup = false;
  bool _loadedFields = false;

  @override
  void dispose() {
    _clientId.dispose();
    _clientSecret.dispose();
    super.dispose();
  }

  /// Accepts either a plain Client ID or a pasted Google Cloud OAuth JSON file
  /// (`{"installed": {"client_id": ..., "client_secret": ...}}` or `web`).
  ({String clientId, String clientSecret}) _parseCredentials() {
    final raw = _clientId.text.trim();
    var cid = raw;
    var sec = _clientSecret.text.trim();
    if (raw.startsWith('{')) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final inner =
            (map['installed'] ?? map['web'] ?? map) as Map<String, dynamic>;
        final parsedId = (inner['client_id'] as String?)?.trim() ?? '';
        final parsedSec = (inner['client_secret'] as String?)?.trim() ?? '';
        if (parsedId.isNotEmpty) {
          cid = parsedId;
          _clientId.text = parsedId;
        }
        if (parsedSec.isNotEmpty && !kIsWeb) {
          sec = parsedSec;
          _clientSecret.text = parsedSec;
        }
      } catch (_) {}
    }
    return (clientId: cid, clientSecret: sec);
  }

  String _formatLastSync(int utcMs) {
    final d = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final t = HudType.of(context);
    final c = HudColors.of(context);
    final svc = ref.watch(syncServiceProvider);
    final st = ref.watch(syncStatusProvider).value ?? svc.status;

    if (!_loadedFields) {
      _clientId.text = st.clientId;
      _clientSecret.text = st.clientSecret;
      _loadedFields = true;
    }

    final (statusLabel, statusCol, lamp) = switch (st.state) {
      SyncState.localOnly => (S.localOnly, c.info, LampState.idle),
      SyncState.idle => (S.syncSynced, c.live, LampState.live),
      SyncState.syncing => (S.syncSyncing, c.primaryHot, LampState.live),
      SyncState.error => (S.syncError, c.alarm, LampState.alarm),
    };

    return HudPanel(
      title: S.sync,
      lamp: lamp,
      staggerIndex: widget.staggerIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Sp.s3,
            runSpacing: Sp.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              HudText(
                statusLabel,
                style: t.h2,
                color: statusCol,
                glow: GlowLevel.g1,
              ),
              HudButton.secondary(
                label: _showSetup ? S.cancel : S.syncConfigToggle,
                onPressed: () => setState(() => _showSetup = !_showSetup),
              ),
            ],
          ),
          const SizedBox(height: Sp.s1),
          if (st.signedIn) ...[
            HudText(
              st.displayName != null && st.displayName!.isNotEmpty
                  ? '${st.displayName} (${st.email})'
                  : st.email!,
              style: t.body,
              upper: false,
            ),
            const SizedBox(height: Sp.s1),
            HudText(
              st.lastSyncUtc != null
                  ? 'LAST SYNC: ${_formatLastSync(st.lastSyncUtc!)}'
                  : S.syncConnectedHint,
              style: t.caption,
            ),
          ] else
            HudText(S.syncOfflineHint, style: t.caption),
          if (st.error != null && st.error!.isNotEmpty) ...[
            const SizedBox(height: Sp.s2),
            HudText('[!] ${st.error}', style: t.caption, color: c.alarm),
          ],
          const SizedBox(height: Sp.s3),
          Wrap(
            spacing: Sp.s3,
            runSpacing: Sp.s3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!st.signedIn)
                HudButton(
                  label: S.signInGmail,
                  onPressed: st.state == SyncState.syncing
                      ? null
                      : () async {
                          if (!st.hasClientId) {
                            setState(() => _showSetup = true);
                            return;
                          }
                          await svc.signInWithGoogle();
                        },
                )
              else ...[
                HudButton(
                  label: S.syncNow,
                  onPressed: st.state == SyncState.syncing
                      ? null
                      : () => svc.syncNow(),
                ),
                HudButton.secondary(
                  label: S.signOutSync,
                  onPressed: st.state == SyncState.syncing
                      ? null
                      : () => svc.signOut(),
                ),
              ],
            ],
          ),
          if (st.signedIn) ...[
            const SizedBox(height: Sp.s3),
            Wrap(
              spacing: Sp.s4,
              runSpacing: Sp.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 200,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HudText(S.syncAuto, style: t.label),
                      HudText(S.syncAutoHint, style: t.caption),
                    ],
                  ),
                ),
                HudToggle(
                  value: st.autoSync,
                  semanticLabel: S.syncAuto,
                  onChanged: (v) => svc.setAutoSync(v),
                ),
              ],
            ),
          ],
          if (_showSetup) ...[
            const SizedBox(height: Sp.s4),
            HudPanel.flat(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HudText(S.syncSetupGuide, style: t.caption),
                  const SizedBox(height: Sp.s3),
                  HudTextField(
                    label: S.syncClientId,
                    hint: S.syncClientIdHint,
                    controller: _clientId,
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(height: Sp.s3),
                    HudTextField(
                      label: S.syncClientSecret,
                      hint: S.syncClientSecretHint,
                      controller: _clientSecret,
                    ),
                  ],
                  const SizedBox(height: Sp.s3),
                  Wrap(
                    spacing: Sp.s3,
                    runSpacing: Sp.s2,
                    children: [
                      HudButton(
                        label: S.saveAndSignIn,
                        onPressed: st.state == SyncState.syncing
                            ? null
                            : () async {
                                final creds = _parseCredentials();
                                await svc.configureClient(
                                  clientId: creds.clientId,
                                  clientSecret: creds.clientSecret,
                                );
                                if (mounted) {
                                  setState(() => _showSetup = false);
                                }
                                if (creds.clientId.isNotEmpty) {
                                  await svc.signInWithGoogle();
                                }
                              },
                      ),
                      HudButton.secondary(
                        label: S.save,
                        onPressed: () async {
                          final creds = _parseCredentials();
                          await svc.configureClient(
                            clientId: creds.clientId,
                            clientSecret: creds.clientSecret,
                          );
                          if (context.mounted) {
                            showHudToast(context, S.syncConfigSaved);
                            setState(() => _showSetup = false);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// RESET category: settings back to defaults, or wipe all user data.
/// Both sit behind an alarm dialog with a hold-to-confirm button.
class ResetPanel extends ConsumerWidget {
  const ResetPanel({super.key, this.staggerIndex = 0});
  final int staggerIndex;

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
  }) async {
    final t = HudType.of(context);
    final ok = await showHudDialog<bool>(
      context: context,
      title: title,
      alarm: true,
      body: HudText(body, style: t.body),
      actions: [
        Builder(
          builder: (ctx) => HudButton.secondary(
            label: S.cancel,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ),
        Builder(
          builder: (ctx) => HoldToConfirmButton(
            label: action,
            onConfirmed: () => Navigator.of(ctx).pop(true),
          ),
        ),
      ],
    );
    return ok == true;
  }

  Future<void> _reset(BuildContext context) async {
    final settings = AppSettingsScope.read(context);
    final overlay = Overlay.of(context).context;
    if (!await _confirm(
      context,
      title: S.resetSettings,
      body: S.resetSettingsBody,
      action: S.reset,
    )) {
      return;
    }
    settings.resetToDefaults();
    if (overlay.mounted) showHudToast(overlay, S.resetDone);
  }

  Future<void> _wipe(BuildContext context, WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    final overlay = Overlay.of(context).context;
    if (!await _confirm(
      context,
      title: S.wipeData,
      body: S.wipeDataBody,
      action: S.wipeData,
    )) {
      return;
    }
    try {
      await db.wipeUserData();
      if (overlay.mounted) showHudToast(overlay, S.wipeDone);
    } catch (_) {
      if (overlay.mounted) showHudToast(overlay, S.wipeFailed, error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = HudType.of(context);
    Widget item(String hint, Widget button) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          button,
          const SizedBox(height: Sp.s1),
          HudText(hint, style: t.caption),
        ],
      ),
    );
    return HudPanel(
      title: S.reset,
      lamp: LampState.alarm,
      staggerIndex: staggerIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          item(
            S.resetSettingsHint,
            HudButton.secondary(
              label: S.resetSettings,
              onPressed: () => _reset(context),
            ),
          ),
          item(
            S.wipeDataHint,
            HudButton.danger(
              label: S.wipeData,
              onPressed: () => _wipe(context, ref),
            ),
          ),
        ],
      ),
    );
  }
}
