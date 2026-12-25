import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app/boot_screen.dart';
import 'app/router.dart';
import 'audio/sound_service.dart';
import 'domain/timer_engine.dart';
import 'features/timer/timer_controller.dart';
import 'notifications/notification_service.dart';
import 'notifications/reminder_sync.dart';
import 'data/backup.dart';
import 'data/db/database.dart';
import 'data/google_drive_sync.dart';
import 'data/providers.dart';
import 'data/storage_optimizer.dart';
import 'app/settings.dart';
import 'effects/crt_overlay.dart';
import 'effects/frame_monitor.dart';
import 'features/desktop_widget/desktop_widget.dart';
import 'features/report/report_view.dart' show recapsEnabledProvider;
import 'l10n/strings.dart';
import 'theme/chamfer.dart';
import 'theme/crt_settings.dart';
import 'widgets/glass_backdrop.dart';
import 'theme/tokens.dart';
import 'theme/typography.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final data = await DataLayer.open(AppDatabase.open());
  final settings = AppSettings();
  await settings.attach(data.settings);
  final sound = AudioSoundService(
    enabled: () => settings.soundOn,
    volume: () => settings.volume,
  );
  sound.preload(); // in the background; effects play once loaded
  final notifications = LocalNotificationService();
  await notifications.init();
  final timer = TimerState.decode(await data.settings.get(kTimerStateKey));
  final backup = BackupService(data.db, data.clock);
  final optimizer = StorageOptimizer(data.db, data.clock, data.settings);
  final sync = GoogleDriveSyncService(
    backup: backup,
    settings: data.settings,
    optimizer: optimizer,
    clock: data.clock,
  );
  await sync.init();
  runApp(
    ProviderScope(
      overrides: [
        ...data.overrides,
        soundServiceProvider.overrideWithValue(sound),
        notificationServiceProvider.overrideWithValue(notifications),
        initialTimerStateProvider.overrideWithValue(timer),
        syncServiceProvider.overrideWithValue(sync),
        recapsEnabledProvider.overrideWithValue(true),
        if (NativeWidgetWindow.supported)
          widgetWindowProvider.overrideWithValue(
            NativeWidgetWindow(data.settings),
          ),
      ],
      child: RedlineApp(settings: settings, showBoot: !kIsWeb),
    ),
  );
}

class RedlineApp extends StatefulWidget {
  RedlineApp({super.key, AppSettings? settings, this.showBoot = false})
    : settings = settings ?? AppSettings();

  final AppSettings settings;

  /// Play the boot splash (off in tests).
  final bool showBoot;

  @override
  State<RedlineApp> createState() => _RedlineAppState();
}

class _RedlineAppState extends State<RedlineApp> {
  late bool _booting = widget.showBoot;

  late final GoRouter _router = buildRouter();
  late final FrameMonitor _monitor = FrameMonitor(
    onSlow: (stats) {
      final s = widget.settings;
      if (s.degradeOneStep(
        S.degraded(
          _levelName(CrtIntensity.values[(s.crt.index - 1).clamp(0, 3)]),
        ),
      )) {
        debugPrint('[frame] slow ($stats): CRT -> ${s.crt.name}');
      }
    },
    onStats: kProfileMode ? (s) => debugPrint('[frame] $s') : null,
  );

  static String _levelName(CrtIntensity c) => switch (c) {
    CrtIntensity.off => S.crtOff,
    CrtIntensity.low => S.crtLow,
    CrtIntensity.medium => S.crtMed,
    CrtIntensity.full => S.crtFull,
  };

  @override
  void initState() {
    super.initState();
    _monitor.start();
  }

  @override
  void dispose() {
    _monitor.stop();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [appSettingsProvider.overrideWithValue(widget.settings)],
      child: AppSettingsScope(
        settings: widget.settings,
        child: ListenableBuilder(
          listenable: widget.settings,
          builder: (context, _) {
            final s = widget.settings;
            return WidgetsApp.router(
              title: S.appName,
              color: HudColors.dark.primary,
              debugShowCheckedModeBanner: false,
              routerConfig: _router,
              builder: (context, child) => SoundScope(
                service: ProviderScope.containerOf(
                  context,
                ).read(soundServiceProvider),
                child: ReminderHost(
                  child: _Chrome(
                    settings: s,
                    // Same tree shape before and after boot, so the router
                    // underneath is never remounted.
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        child!,
                        if (_booting)
                          BootScreen(
                            onDone: () => setState(() => _booting = false),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Resolves theme, text scale and effects, then wraps everything in the CRT
/// overlay.
class _Chrome extends StatelessWidget {
  const _Chrome({required this.settings, required this.child});
  final AppSettings settings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final colors = switch (settings.theme) {
      ThemePref.dark => HudColors.dark,
      ThemePref.light => HudColors.light,
      ThemePref.glass => HudColors.glassSky,
      ThemePref.slate => HudColors.slate,
      ThemePref.system =>
        mq.platformBrightness == Brightness.dark
            ? HudColors.dark
            : HudColors.light,
    };
    ShapeMode.glass = colors.glass;
    ShapeMode.soft = colors.soft;
    return MediaQuery(
      data: mq.copyWith(
        textScaler: mq.textScaler.clamp(
          minScaleFactor: 1,
          maxScaleFactor: kMaxTextScale,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) => HudTheme(
          colors: colors,
          compact: box.maxWidth < kWideBreakpoint,
          cleanFont: settings.cleanFont || colors.soft,
          child: HudEffects(
            // Glass and Slate have no CRT layer (and so no glow): cleaner & faster.
            crt: (colors.glass || colors.soft)
                ? CrtIntensity.off
                : settings.crt,
            reducedMotion: settings.reducedMotion || mq.disableAnimations,
            child: DefaultTextStyle(
              style: TextStyle(fontFamily: kFontFamily, color: colors.text),
              child: colors.glass
                  ? GlassBackdrop(child: child)
                  : ColoredBox(
                      color: colors.bg,
                      child: CrtOverlay(child: child),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
