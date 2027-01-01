import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/l10n/app_l10n.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'features/android_auto/providers/open_headunit_provider.dart';
import 'features/app_update/providers/app_update_provider.dart';
import 'features/auth_profile/models/pilot_profile.dart';
import 'features/auth_profile/providers/auth_profile_providers.dart';
import 'features/auth_profile/screens/email_verification_screen.dart';
import 'features/cloud_sync_fcm/fcm_notification_service.dart';
import 'features/cloud_sync_fcm/hud_notification_wrapper.dart';
import 'features/cockpit_dashboard/cockpit_dashboard_screen.dart';
import 'features/cockpit_dashboard/widgets/launcher_dock_widget.dart';
import 'features/map_track/map_providers.dart';
import 'features/onboarding/onboarding_provider.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/rs_monitor/providers/rs_trip_session_provider.dart';
import 'features/rs_monitor/services/tactile_sound_service.dart';
import 'features/splash/rs_splash_screen.dart';
import 'features/telemetry/providers/telemetry_providers.dart';
import 'firebase_options.dart';

/// Binding personalizado que intercepta `SystemSound.play(click)` a través de
/// [TactileClickBinaryMessenger] para unificar el clic táctil en toda la app.
class RsCockpitWidgetsFlutterBinding extends WidgetsFlutterBinding {
  static WidgetsBinding ensureInitialized() {
    try {
      return WidgetsBinding.instance;
    } catch (_) {
      return RsCockpitWidgetsFlutterBinding();
    }
  }

  @override
  BinaryMessenger createBinaryMessenger() =>
      TactileClickBinaryMessenger(super.createBinaryMessenger());
}

/// Punto de entrada principal de **RS Digital Cockpit** (`com.rs.digital.cockpit`).
Future<void> main() async {
  RsCockpitWidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 28 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 120;

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (_) {}

  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Color(0xFF0F1115),
    ),
  );

  runApp(
    const ProviderScope(
      child: RsDigitalCockpitApp(),
    ),
  );
}

class RsDigitalCockpitApp extends ConsumerStatefulWidget {
  const RsDigitalCockpitApp({super.key});

  @override
  ConsumerState<RsDigitalCockpitApp> createState() =>
      _RsDigitalCockpitAppState();
}

class _RsDigitalCockpitAppState extends ConsumerState<RsDigitalCockpitApp>
    with WidgetsBindingObserver {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        ref.read(tripSessionProvider.notifier).onAppResumed();
        ref.read(obdConnectionModeProvider.notifier).onAppResumed();
        ref.read(appUpdateProvider.notifier).refreshInstallPermissionOnResume();
        ref
            .read(openHeadunitProvider.notifier)
            .refreshStatus(queryLiveState: true);
      },
      onPause: () {
        ref.read(tripSessionProvider.notifier).onAppPaused();
        ref.read(fcmTopicsProvider.notifier).flushOdometerPersistence();
        PaintingBinding.instance.imageCache.clear();
      },
      onInactive: () {
        ref.read(fcmTopicsProvider.notifier).flushOdometerPersistence();
      },
    );
    Future<void>.microtask(
      () => ref.read(appUpdateProvider.notifier).checkForUpdatesSilentlyOnce(),
    );
  }

  @override
  void didHaveMemoryPressure() {
    super.didHaveMemoryPressure();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final uiStyle = ref.watch(cockpitUiStyleProvider);
    final rsColors = ref.watch(rsMonitorColorsProvider);
    ref.watch(
      rsMonitorSyncedPresetProvider.select((s) => s.preset?.updatedAtMs),
    );
    final splashBoot = ref.watch(splashBootProvider);
    final onboarding = ref.watch(onboardingProvider);
    final pilotProfile = ref.watch(pilotAuthProvider);
    ref.watch(tactileSoundProvider);
    ref.watch(screenWakeLockProvider);
    ref.watch(fcmTopicsProvider);
    ref.watch(obdConnectionModeProvider.select((s) => s.ecuEnabled));
    if (onboarding.isCompleted) {
      // Mantiene activo el flujo GPS aunque el conductor no abra TRACK ni Mini-Mapa
      ref.watch(trackMapTelemetryProvider.select((s) => s.hasRealGpsFix));
    }

    AppTheme.activeUiStyle = uiStyle;

    final ThemeMode effectiveThemeMode;
    final ThemeData effectiveLightTheme;
    final ThemeData effectiveDarkTheme;
    switch (uiStyle) {
      case CockpitUiStyle.modern:
        effectiveThemeMode = themeMode;
        effectiveLightTheme = AppTheme.daylightCupTheme;
        effectiveDarkTheme = AppTheme.nightStageTheme;
      case CockpitUiStyle.rsMonitor:
        effectiveThemeMode = themeMode;
        effectiveLightTheme = AppTheme.buildRsMonitorTheme(
          rsColors.toLightPalette(),
          Brightness.light,
        );
        effectiveDarkTheme = AppTheme.buildRsMonitorTheme(
          rsColors.toDarkPalette(),
          Brightness.dark,
        );
    }

    return MaterialApp(
      title: 'RS Digital Cockpit',
      debugShowCheckedModeBanner: false,
      supportedLocales: AppL10n.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppL10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeResolutionCallback: (deviceLocale, _) =>
          AppL10n.resolveLocale(deviceLocale),
      themeMode: effectiveThemeMode,
      theme: effectiveLightTheme,
      darkTheme: effectiveDarkTheme,
      builder: (context, child) {
        return HudNotificationWrapper(
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: _resolveActiveScreen(
        splashReady: splashBoot.isReady,
        onboardingCompleted: onboarding.isCompleted,
        pilotProfile: pilotProfile,
      ),
    );
  }

  Widget _resolveActiveScreen({
    required bool splashReady,
    required bool onboardingCompleted,
    required PilotProfile? pilotProfile,
  }) {
    if (!splashReady) {
      return const RsSplashScreen();
    }
    if (!onboardingCompleted) {
      return const OnboardingScreen();
    }
    if (pilotProfile != null && pilotProfile.requiresEmailVerificationGate) {
      return const EmailVerificationScreen();
    }
    return const CockpitDashboardScreen();
  }
}
